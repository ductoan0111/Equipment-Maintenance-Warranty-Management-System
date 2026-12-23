package vn.maintenance.planning;
import java.util.*;
import java.time.LocalDate;
import jakarta.validation.Valid;
import jakarta.validation.constraints.*;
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
    private final WorkOrderExecutionService execution;
    public WorkOrderController(JdbcTemplate db,WorkOrderExecutionService execution){this.db=db;this.execution=execution;}
    private boolean admin(){return SecurityContextHolder.getContext().getAuthentication().getAuthorities().stream().anyMatch(a->a.getAuthority().equals("ROLE_ADMIN"));}
    private UUID actor(){return UUID.fromString(SecurityContextHolder.getContext().getAuthentication().getName());}
    @GetMapping
    public Map<String,Object> list(@RequestParam(required=false) UUID planId,@RequestParam(required=false) LocalDate weekStart,@RequestParam(required=false) UUID assigneeId,@RequestParam(defaultValue="0") int page,@RequestParam(defaultValue="20") int size){
        if(page<0||size<1||size>50||(long)page*size>Integer.MAX_VALUE)throw new ResponseStatusException(HttpStatus.BAD_REQUEST);
        var args=new ArrayList<Object>();String where=" WHERE true";
        if(!admin()){where+=" AND assignee_id=?";args.add(actor());}
        if(planId!=null){where+=" AND plan_id=?";args.add(planId);}
        if(assigneeId!=null){where+=" AND assignee_id=?";args.add(assigneeId);}
        if(weekStart!=null){
            if(weekStart.isBefore(LocalDate.of(2000,1,1))||weekStart.isAfter(LocalDate.of(9990,12,24)))throw new ResponseStatusException(HttpStatus.BAD_REQUEST);
            where+=" AND scheduled_for>=? AND scheduled_for<?";args.add(weekStart);args.add(weekStart.plusDays(7));
        }
        Long count=db.queryForObject("SELECT count(*) FROM maintenance.work_orders"+where,Long.class,args.toArray());
        args.add(size);args.add(page*size);
        var rows=db.queryForList("SELECT *, (SELECT code FROM maintenance.assets a WHERE a.id=asset_id) AS asset_code, (SELECT full_name FROM maintenance.users u WHERE u.id=assignee_id) AS assignee_name, (SELECT name FROM maintenance.maintenance_plans p WHERE p.id=plan_id) AS plan_name FROM maintenance.work_orders"+where+" ORDER BY scheduled_for,id LIMIT ? OFFSET ?",args.toArray());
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
    @GetMapping("/technicians")
    public List<Map<String,Object>> technicians(){
        return admin()?db.queryForList("SELECT id,full_name FROM maintenance.users WHERE role='TECH' ORDER BY full_name,id"):
            db.queryForList("SELECT id,full_name FROM maintenance.users WHERE id=?",actor());
    }
    public record Tick(@NotNull Boolean completed,@NotNull @Min(0) Long version) {}
    public record Complete(@NotNull @Min(0) Long version) {}
    @PatchMapping("/{id}/checklist/{itemId}") @ResponseStatus(HttpStatus.NO_CONTENT)
    public void tick(@PathVariable UUID id,@PathVariable UUID itemId,@Valid @RequestBody Tick input){execution.tick(id,itemId,input.completed(),input.version());}
    @PostMapping("/{id}/complete") @ResponseStatus(HttpStatus.NO_CONTENT)
    public void complete(@PathVariable UUID id,@Valid @RequestBody Complete input){execution.complete(id,input.version());}
}
