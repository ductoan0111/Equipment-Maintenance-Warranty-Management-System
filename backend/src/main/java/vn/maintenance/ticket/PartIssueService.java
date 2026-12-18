package vn.maintenance.ticket;

import java.util.*;
import java.math.BigDecimal;
import java.time.Clock;
import java.sql.Timestamp;
import org.springframework.jdbc.core.JdbcTemplate;
import org.springframework.security.access.prepost.PreAuthorize;
import org.springframework.security.core.context.SecurityContextHolder;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Transactional;
import org.springframework.http.HttpStatus;
import org.springframework.web.server.ResponseStatusException;

@Service
public class PartIssueService {
    private final JdbcTemplate db;
    private final Clock clock;
    public PartIssueService(JdbcTemplate db,Clock clock){this.db=db;this.clock=clock;}
    @Transactional
    @PreAuthorize("hasRole('TECH')")
    public Map<String,Object> issue(UUID ticketId,UUID partId,int quantity,String note,UUID requestId){
        UUID actor=UUID.fromString(SecurityContextHolder.getContext().getAuthentication().getName());
        if(requestId==null)throw new ResponseStatusException(HttpStatus.BAD_REQUEST,"Cần requestId.");
        // Transaction-scoped lock serializes retries across server instances, including different tickets.
        db.queryForList("SELECT pg_advisory_xact_lock(hashtextextended(?,0))",requestId.toString());
        var tickets=db.queryForList("SELECT assignee_id,status FROM maintenance.tickets WHERE id=? FOR UPDATE",ticketId);
        if(tickets.isEmpty())throw new ResponseStatusException(HttpStatus.NOT_FOUND,"Không tìm thấy phiếu.");
        var ticket=tickets.getFirst();
        if(!actor.equals(ticket.get("assignee_id")))throw new ResponseStatusException(HttpStatus.FORBIDDEN,"Phiếu chưa được giao cho bạn.");
        var previous=db.queryForList("SELECT * FROM maintenance.issue_requests WHERE request_id=?",requestId);
        if(!previous.isEmpty()){
            var p=previous.getFirst();
            if(!actor.equals(p.get("actor_id")) || !ticketId.equals(p.get("ticket_id")) || !partId.equals(p.get("part_id")) || quantity!=((Number)p.get("quantity")).intValue() || !Objects.equals(note,p.get("note")))
                throw new ResponseStatusException(HttpStatus.CONFLICT,"requestId đã dùng với nội dung khác.");
            return Map.of("id",p.get("replacement_id"),"movementId",p.get("movement_id"),"remainingStock",p.get("remaining_stock"),"unitPrice",p.get("unit_price"));
        }
        if(!"IN_PROGRESS".equals(ticket.get("status")))throw new ResponseStatusException(HttpStatus.CONFLICT,"Chỉ xuất linh kiện cho phiếu đang sửa nội bộ.");
        if(quantity<1||quantity>1000000)throw new ResponseStatusException(HttpStatus.BAD_REQUEST,"Số lượng không hợp lệ.");
        var parts=db.queryForList("SELECT stock FROM maintenance.parts WHERE id=? FOR UPDATE",partId);
        if(parts.isEmpty())throw new ResponseStatusException(HttpStatus.NOT_FOUND,"Không tìm thấy linh kiện.");
        int stock=((Number)parts.getFirst().get("stock")).intValue();
        if(stock<quantity)throw new ResponseStatusException(HttpStatus.CONFLICT,"Không đủ linh kiện trong kho.");
        // Snapshot the most recent received unit price, never accept a client supplied price.
        var prices=db.queryForList("SELECT unit_price FROM maintenance.stock_movements WHERE part_id=? AND movement_type='IN' ORDER BY occurred_at DESC,id DESC LIMIT 1",BigDecimal.class,partId);
        if(prices.isEmpty())throw new ResponseStatusException(HttpStatus.CONFLICT,"Linh kiện chưa có giá nhập.");
        UUID movement=UUID.randomUUID(),replacement=UUID.randomUUID();
        var now=Timestamp.from(clock.instant());
        db.update("UPDATE maintenance.parts SET stock=stock-? WHERE id=?",quantity,partId);
        db.update("INSERT INTO maintenance.stock_movements(id,part_id,movement_type,quantity,unit_price,actor_id,occurred_at,note) VALUES(?,?,'OUT',?,?,?,?,?)",movement,partId,quantity,prices.getFirst(),actor,now,note);
        db.update("INSERT INTO maintenance.part_replacements(id,ticket_id,movement_id) VALUES(?,?,?)",replacement,ticketId,movement);
        db.update("INSERT INTO maintenance.issue_requests(request_id,actor_id,ticket_id,part_id,quantity,note,replacement_id,movement_id,remaining_stock,unit_price) VALUES(?,?,?,?,?,?,?,?,?,?)",requestId,actor,ticketId,partId,quantity,note,replacement,movement,stock-quantity,prices.getFirst());
        return Map.of("id",replacement,"movementId",movement,"remainingStock",stock-quantity,"unitPrice",prices.getFirst());
    }
    @Transactional(readOnly=true)
    @PreAuthorize("hasAnyRole('TECH','ADMIN')")
    public Map<String,Object> assetCosts(UUID ticketId){
        var auth=SecurityContextHolder.getContext().getAuthentication();
        UUID actor=UUID.fromString(auth.getName());
        boolean admin=auth.getAuthorities().stream().anyMatch(a->a.getAuthority().equals("ROLE_ADMIN"));
        var tickets=db.queryForList("SELECT asset_id,assignee_id FROM maintenance.tickets WHERE id=?",ticketId);
        if(tickets.isEmpty())throw new ResponseStatusException(HttpStatus.NOT_FOUND);
        var ticket=tickets.getFirst();
        if(!admin&&!actor.equals(ticket.get("assignee_id")))throw new ResponseStatusException(HttpStatus.FORBIDDEN);
        var args=new ArrayList<Object>();args.add(ticket.get("asset_id"));if(!admin)args.add(actor);
        var rows=db.queryForList("""
            SELECT r.id,t.id AS ticket_id,p.code,p.name,m.quantity,m.unit_price,
                   m.quantity*m.unit_price AS line_total,m.occurred_at,m.note
            FROM maintenance.part_replacements r JOIN maintenance.tickets t ON t.id=r.ticket_id
            JOIN maintenance.stock_movements m ON m.id=r.movement_id
            JOIN maintenance.parts p ON p.id=m.part_id
            WHERE t.asset_id=?
            """+(admin?"":" AND t.assignee_id=?")+" ORDER BY m.occurred_at,r.id",args.toArray());
        BigDecimal total=rows.stream().map(r->(BigDecimal)r.get("line_total")).reduce(BigDecimal.ZERO,BigDecimal::add);
        return Map.of("assetId",ticket.get("asset_id"),"scope",admin?"ALL":"ASSIGNED","items",rows,"totalCost",total);
    }
    @Transactional(readOnly=true)
    @PreAuthorize("hasAnyRole('USER','TECH','ADMIN')")
    public List<Map<String,Object>> history(UUID ticketId){
        var auth=SecurityContextHolder.getContext().getAuthentication();
        UUID actor=UUID.fromString(auth.getName());
        var rows=db.queryForList("SELECT reporter_id,assignee_id FROM maintenance.tickets WHERE id=?",ticketId);
        if(rows.isEmpty())throw new ResponseStatusException(HttpStatus.NOT_FOUND);
        var t=rows.getFirst();
        boolean admin=auth.getAuthorities().stream().anyMatch(a->a.getAuthority().equals("ROLE_ADMIN"));
        if(!admin&&!actor.equals(t.get("reporter_id"))&&!actor.equals(t.get("assignee_id")))throw new ResponseStatusException(HttpStatus.FORBIDDEN);
        return db.queryForList("SELECT r.id,m.id AS movement_id,p.code,p.name,m.quantity,m.unit_price,m.actor_id,m.occurred_at,m.note FROM maintenance.part_replacements r JOIN maintenance.stock_movements m ON m.id=r.movement_id JOIN maintenance.parts p ON p.id=m.part_id WHERE r.ticket_id=? ORDER BY m.occurred_at,r.id",ticketId);
    }
}
