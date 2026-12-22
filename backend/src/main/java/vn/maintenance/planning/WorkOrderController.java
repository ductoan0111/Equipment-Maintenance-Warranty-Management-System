package vn.maintenance.planning;
import java.util.*;
import org.springframework.jdbc.core.JdbcTemplate;
import org.springframework.security.access.prepost.PreAuthorize;
import org.springframework.security.core.context.SecurityContextHolder;
import org.springframework.web.bind.annotation.*;
import org.springframework.http.HttpStatus;
import org.springframework.web.server.ResponseStatusException;

@RestController
@RequestMapping("/api/work-orders")
@PreAuthorize("hasAnyRole('ADMIN','TECH')")
public class WorkOrderController {
    private final JdbcTemplate db;
    public WorkOrderController(JdbcTemplate db){this.db=db;}
    private boolean admin(){return SecurityContextHolder.getContext().getAuthentication().getAuthorities().stream().anyMatch(a->a.getAuthority().equals("ROLE_ADMIN"));}
    private UUID actor(){return UUID.fromString(SecurityContextHolder.getContext().getAuthentication().getName());}
    @GetMapping
    public Map<String,Object> list(@RequestParam(required=false) UUID planId,@RequestParam(defaultValue="0") int page,@RequestParam(defaultValue="20") int size){
        if(page<0||size<1||size>50||(long)page*size>Integer.MAX_VALUE)throw new ResponseStatusException(HttpStatus.BAD_REQUEST);
        var args=new ArrayList<Object>();String where=" WHERE true";
        if(!admin()){where+=" AND assignee_id=?";args.add(actor());}
        if(planId!=null){where+=" AND plan_id=?";args.add(planId);}
        Long count=db.queryForObject("SELECT count(*) FROM maintenance.work_orders"+where,Long.class,args.toArray());
        args.add(size);args.add(page*size);
        var rows=db.queryForList("SELECT * FROM maintenance.work_orders"+where+" ORDER BY scheduled_for,id LIMIT ? OFFSET ?",args.toArray());
        rows.forEach(r->r.put("scheduled_for",((java.sql.Date)r.get("scheduled_for")).toLocalDate()));
        return Map.of("items",rows,"totalElements",count,"page",page,"totalPages",(count+size-1)/size);
    }
    @GetMapping("/{id}")
    public Map<String,Object> get(@PathVariable UUID id){
        var rows=db.queryForList("SELECT * FROM maintenance.work_orders WHERE id=?",id);
        if(rows.isEmpty())throw new ResponseStatusException(HttpStatus.NOT_FOUND);
        var row=rows.getFirst();if(!admin()&&!actor().equals(row.get("assignee_id")))throw new ResponseStatusException(HttpStatus.FORBIDDEN);
        row.put("scheduled_for",((java.sql.Date)row.get("scheduled_for")).toLocalDate());
        row.put("checklist",db.queryForList("SELECT * FROM maintenance.work_order_checklist_items WHERE work_order_id=? ORDER BY position",id));
        return row;
    }
}
