package vn.maintenance.ticket;

import java.time.Clock;
import java.sql.Timestamp;
import java.util.*;
import org.springframework.http.HttpStatus;
import org.springframework.jdbc.core.JdbcTemplate;
import org.springframework.security.access.prepost.PreAuthorize;
import org.springframework.security.core.context.SecurityContextHolder;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Transactional;
import org.springframework.web.server.ResponseStatusException;

@Service
public class TicketWorkflowService {
    private final JdbcTemplate db;
    private final Clock clock;
    public TicketWorkflowService(JdbcTemplate db,Clock clock){this.db=db;this.clock=clock;}
    private UUID actor(){return UUID.fromString(SecurityContextHolder.getContext().getAuthentication().getName());}
    private boolean admin(){return SecurityContextHolder.getContext().getAuthentication().getAuthorities().stream().anyMatch(a->a.getAuthority().equals("ROLE_ADMIN"));}
    private Map<String,Object> ticket(UUID id,boolean lock){
        var rows=db.queryForList("SELECT * FROM maintenance.tickets WHERE id=?"+(lock?" FOR UPDATE":""),id);
        if(rows.isEmpty())throw new ResponseStatusException(HttpStatus.NOT_FOUND,"Không tìm thấy phiếu.");
        return rows.getFirst();
    }
    private void visible(Map<String,Object> t){
        if(!admin() && !actor().equals(t.get("reporter_id")) && !actor().equals(t.get("assignee_id")))
            throw new ResponseStatusException(HttpStatus.FORBIDDEN,"Bạn không có quyền truy cập phiếu này.");
    }
    @Transactional(readOnly=true)
    @PreAuthorize("hasAnyRole('ADMIN','TECH')")
    public Map<String,Object> queue(int page,int size){
        if(page<0||size<1||size>50||(long)page*size>Integer.MAX_VALUE)throw new ResponseStatusException(HttpStatus.BAD_REQUEST,"Trang từ 0, số dòng từ 1 đến 50.");
        String filter=admin()?"":" WHERE t.assignee_id=?";
        List<Object> args=new ArrayList<>();if(!admin())args.add(actor());
        Long count=db.queryForObject("SELECT count(*) FROM maintenance.tickets t"+filter,Long.class,args.toArray());
        args.add(size);args.add(page*size);
        var items=db.queryForList("""
            SELECT t.id,t.asset_id,t.description,t.status,t.priority,t.version,t.due_at,
                   t.assignee_id,t.resolution,t.restored_at,a.code AS asset_code,
                   u.full_name AS reporter_name,v.full_name AS assignee_name
            FROM maintenance.tickets t JOIN maintenance.assets a ON a.id=t.asset_id
            JOIN maintenance.users u ON u.id=t.reporter_id
            LEFT JOIN maintenance.users v ON v.id=t.assignee_id
            """+filter+" ORDER BY t.created_at DESC,t.id DESC LIMIT ? OFFSET ?",args.toArray());
        return Map.of("items",items,"page",page,"totalElements",count,"totalPages",(count+size-1)/size);
    }
    @Transactional(readOnly=true)
    @PreAuthorize("hasRole('ADMIN')")
    public List<Map<String,Object>> technicians(){
        return db.queryForList("SELECT id,full_name FROM maintenance.users WHERE role='TECH' AND active=true ORDER BY full_name,id");
    }
    @Transactional(readOnly=true)
    @PreAuthorize("hasAnyRole('USER','TECH','ADMIN')")
    public List<Map<String,Object>> history(UUID id){
        visible(ticket(id,false));
        return db.queryForList("""
            SELECT e.sequence_no,e.event_type,e.from_status,e.to_status,e.occurred_at,e.note,
                   e.actor_id,u.full_name AS actor_name,e.assignee_id,v.full_name AS assignee_name
            FROM maintenance.ticket_events e JOIN maintenance.users u ON u.id=e.actor_id
            LEFT JOIN maintenance.users v ON v.id=e.assignee_id
            WHERE e.ticket_id=? ORDER BY e.sequence_no
            """,id);
    }
    private void version(Map<String,Object> t,Long version){
        if(version==null || ((Number)t.get("version")).longValue()!=version)
            throw new ResponseStatusException(HttpStatus.CONFLICT,"Phiếu đã thay đổi. Hãy tải lại danh sách.");
    }
    private void event(UUID id,String kind,String from,String to,UUID assignee,String note,Timestamp now){
        db.update("""
            INSERT INTO maintenance.ticket_events(id,ticket_id,actor_id,event_type,from_status,to_status,occurred_at,assignee_id,note,sequence_no)
            VALUES (?,?,?,?,?,?,?,?,?,(SELECT coalesce(max(sequence_no),0)+1 FROM maintenance.ticket_events WHERE ticket_id=?))
            """,UUID.randomUUID(),id,actor(),kind,from,to,now,assignee,note,id);
    }
    @Transactional
    @PreAuthorize("hasRole('ADMIN')")
    public void assign(UUID id,UUID tech,Long version){
        var t=ticket(id,true);version(t,version);
        if(!"NEW".equals(t.get("status")))throw new ResponseStatusException(HttpStatus.CONFLICT,"Chỉ phân công phiếu chưa bắt đầu sửa.");
        if(tech==null)throw new ResponseStatusException(HttpStatus.BAD_REQUEST,"Chọn kỹ thuật viên.");
        var users=db.queryForList("SELECT id FROM maintenance.users WHERE id=? AND role='TECH' AND active=true FOR SHARE",UUID.class,tech);
        if(users.isEmpty())throw new ResponseStatusException(HttpStatus.BAD_REQUEST,"Kỹ thuật viên không hợp lệ hoặc đã bị khóa.");
        if(tech.equals(t.get("assignee_id")))throw new ResponseStatusException(HttpStatus.CONFLICT,"Phiếu đã được giao cho kỹ thuật viên này.");
        db.update("UPDATE maintenance.tickets SET assignee_id=?,version=version+1 WHERE id=?",tech,id);
        event(id,"ASSIGNED","NEW","NEW",tech,null,Timestamp.from(clock.instant()));
    }
    @Transactional
    @PreAuthorize("hasRole('TECH')")
    public void transition(UUID id,Long version,String resolution,boolean restore){
        // Lock asset before ticket: creation locks in the same order.
        var initial=ticket(id,false);
        if(!actor().equals(initial.get("assignee_id")))throw new ResponseStatusException(HttpStatus.FORBIDDEN,"Phiếu chưa được giao cho bạn.");
        var assets=db.queryForList("SELECT id,deleted_at FROM maintenance.assets WHERE id=? FOR UPDATE",initial.get("asset_id"));
        var t=ticket(id,true);
        if(!actor().equals(t.get("assignee_id")))throw new ResponseStatusException(HttpStatus.FORBIDDEN,"Phiếu đã được giao cho người khác.");
        version(t,version);
        String from=restore?"IN_PROGRESS":"NEW",to=restore?"PENDING_CONFIRMATION":"IN_PROGRESS";
        if(!from.equals(t.get("status")))throw new ResponseStatusException(HttpStatus.CONFLICT,"Không thể chuyển trạng thái ở bước hiện tại.");
        if(assets.isEmpty()||assets.getFirst().get("deleted_at")!=null)throw new ResponseStatusException(HttpStatus.CONFLICT,"Thiết bị đã bị xóa.");
        if(restore && (resolution==null||resolution.isBlank()||resolution.strip().length()>4000))throw new ResponseStatusException(HttpStatus.BAD_REQUEST,"Kết quả sửa bắt buộc, tối đa 4.000 ký tự.");
        Timestamp now=Timestamp.from(clock.instant());
        if(restore)db.update("UPDATE maintenance.tickets SET status=?,resolution=?,restored_at=?,version=version+1 WHERE id=?",to,resolution.strip(),now,id);
        else db.update("UPDATE maintenance.tickets SET status=?,version=version+1 WHERE id=?",to,id);
        String assetStatus=restore?"ACTIVE":"MAINTENANCE";
        if(restore && db.queryForObject("SELECT count(*) FROM maintenance.tickets WHERE asset_id=? AND id<>? AND status IN ('NEW','IN_PROGRESS','UNDER_WARRANTY')",Integer.class,t.get("asset_id"),id)>0)
            assetStatus="REPORTED";
        db.update("UPDATE maintenance.assets SET status=?,version=version+1,updated_at=? WHERE id=?",assetStatus,now,t.get("asset_id"));
        event(id,restore?"RESTORED":"STARTED",from,to,(UUID)t.get("assignee_id"),restore?resolution.strip():null,now);
    }
}
