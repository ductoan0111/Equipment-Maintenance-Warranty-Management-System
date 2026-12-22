package vn.maintenance.planning;

import java.time.Clock;
import java.sql.Timestamp;
import java.util.*;
import org.springframework.jdbc.core.JdbcTemplate;
import org.springframework.security.access.prepost.PreAuthorize;
import org.springframework.security.core.context.SecurityContextHolder;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Transactional;
import org.springframework.http.HttpStatus;
import org.springframework.web.server.ResponseStatusException;

@Service
public class MaintenancePlanService {
    private final JdbcTemplate db;
    private final Clock clock;
    public MaintenancePlanService(JdbcTemplate db, Clock clock) { this.db=db;this.clock=clock; }
    private UUID actor() { return UUID.fromString(SecurityContextHolder.getContext().getAuthentication().getName()); }
    private boolean admin() { return SecurityContextHolder.getContext().getAuthentication().getAuthorities().stream().anyMatch(a->a.getAuthority().equals("ROLE_ADMIN")); }
    @Transactional
    @PreAuthorize("hasRole('ADMIN')")
    public Map<String,Object> create(MaintenancePlanController.Create input) {
        try { if(input.nextDueDate()!=null) MaintenanceSchedule.next(input.nextDueDate(),input.intervalDays()); }
        catch (IllegalArgumentException e) { throw new ResponseStatusException(HttpStatus.BAD_REQUEST,e.getMessage()); }
        if(db.queryForList("SELECT id FROM maintenance.assets WHERE id=? AND deleted_at IS NULL FOR SHARE",input.assetId()).isEmpty())
            throw new ResponseStatusException(HttpStatus.NOT_FOUND,"Không tìm thấy thiết bị.");
        if(db.queryForList("SELECT id FROM maintenance.users WHERE id=? AND role='TECH' AND active=true FOR SHARE",input.assigneeId()).isEmpty())
            throw new ResponseStatusException(HttpStatus.BAD_REQUEST,"Người phụ trách phải là TECH đang hoạt động.");
        UUID id=UUID.randomUUID();
        db.update("INSERT INTO maintenance.maintenance_plans(id,asset_id,name,interval_days,next_due_date,assignee_id,created_by,created_at) VALUES(?,?,?,?,?,?,?,?)",
            id,input.assetId(),input.name().strip(),input.intervalDays(),input.nextDueDate(),input.assigneeId(),actor(),Timestamp.from(clock.instant()));
        int position=0;
        for(var item:input.checklist()) db.update("INSERT INTO maintenance.checklist_items(id,plan_id,position,description,required) VALUES(?,?,?,?,?)",
            UUID.randomUUID(),id,++position,item.description().strip(),item.required());
        return detail(id);
    }
    private Map<String,Object> detail(UUID id) {
        var rows=db.queryForList("SELECT p.*,a.code AS asset_code,u.full_name AS assignee_name FROM maintenance.maintenance_plans p JOIN maintenance.assets a ON a.id=p.asset_id JOIN maintenance.users u ON u.id=p.assignee_id WHERE p.id=?",id);
        if(rows.isEmpty()) throw new ResponseStatusException(HttpStatus.NOT_FOUND,"Không tìm thấy kế hoạch.");
        var p=rows.getFirst();
        if(!admin()&&!actor().equals(p.get("assignee_id")))throw new ResponseStatusException(HttpStatus.FORBIDDEN);
        var date=(java.sql.Date)p.get("next_due_date");
        var due=date==null?null:date.toLocalDate();
        p.put("next_due_date",due);
        p.put("following_due_date",due==null?null:MaintenanceSchedule.next(due,((Number)p.get("interval_days")).intValue()));
        p.put("checklist",db.queryForList("SELECT id,position,description,required FROM maintenance.checklist_items WHERE plan_id=? ORDER BY position",id));
        return p;
    }
    @Transactional(readOnly=true)
    @PreAuthorize("hasAnyRole('ADMIN','TECH')")
    public Map<String,Object> get(UUID id) { return detail(id); }
    @Transactional(readOnly=true)
    @PreAuthorize("hasAnyRole('ADMIN','TECH')")
    public Map<String,Object> list(int page,int size) {
        if(page<0||size<1||size>50||(long)page*size>Integer.MAX_VALUE)throw new ResponseStatusException(HttpStatus.BAD_REQUEST,"Trang từ 0, kích thước 1–50.");
        String filter=admin()?"":" WHERE assignee_id=?";
        var args=new ArrayList<Object>();if(!admin())args.add(actor());
        Long count=db.queryForObject("SELECT count(*) FROM maintenance.maintenance_plans"+filter,Long.class,args.toArray());
        args.add(size);args.add(page*size);
        var ids=db.queryForList("SELECT id FROM maintenance.maintenance_plans"+filter+" ORDER BY next_due_date,id LIMIT ? OFFSET ?",UUID.class,args.toArray());
        return Map.of("items",ids.stream().map(this::detail).toList(),"page",page,"totalElements",count,"totalPages",(count+size-1)/size);
    }
}
