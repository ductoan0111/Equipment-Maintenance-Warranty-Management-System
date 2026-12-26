package vn.maintenance.asset;

import java.util.*;
import org.springframework.jdbc.core.JdbcTemplate;
import org.springframework.security.access.prepost.PreAuthorize;
import org.springframework.security.core.context.SecurityContextHolder;
import org.springframework.transaction.annotation.*;
import org.springframework.http.HttpStatus;
import org.springframework.web.bind.annotation.*;
import org.springframework.web.server.ResponseStatusException;

@RestController
@RequestMapping("/api/assets/{assetId}/work-history")
@PreAuthorize("hasAnyRole('ADMIN','TECH','USER')")
public class AssetWorkHistoryController {
    private final JdbcTemplate db;
    public AssetWorkHistoryController(JdbcTemplate db){this.db=db;}
    @GetMapping
    @Transactional(readOnly=true,isolation=Isolation.REPEATABLE_READ)
    public Map<String,Object> history(@PathVariable UUID assetId,@RequestParam(defaultValue="0") int page,@RequestParam(defaultValue="10") int size){
        if(page<0||size<1||size>50||(long)page*size>Integer.MAX_VALUE)throw new ResponseStatusException(HttpStatus.BAD_REQUEST);
        if(db.queryForObject("SELECT count(*) FROM maintenance.assets WHERE id=? AND deleted_at IS NULL",Long.class,assetId)==0)throw new ResponseStatusException(HttpStatus.NOT_FOUND);
        var auth=SecurityContextHolder.getContext().getAuthentication();
        UUID actor=UUID.fromString(auth.getName());
        boolean admin=auth.getAuthorities().stream().anyMatch(a->a.getAuthority().equals("ROLE_ADMIN"));
        boolean tech=auth.getAuthorities().stream().anyMatch(a->a.getAuthority().equals("ROLE_TECH"));
        // Apply access rules before union, counting and pagination; knowing an asset ID grants no extra access.
        String incident=admin?"":" AND (t.reporter_id=? OR t.assignee_id=?)";
        String planned=admin?"":tech?" AND w.assignee_id=?":" AND false";
        var args=new ArrayList<Object>();args.add(assetId);if(!admin){args.add(actor);args.add(actor);}args.add(assetId);if(!admin&&tech)args.add(actor);
        String sql="""
            SELECT 'INCIDENT' AS kind,t.id,t.description AS title,t.status,t.created_at AS occurred_at,
              NULL::date AS scheduled_for,t.closed_at AS completed_at,t.assignee_id,
              u.full_name AS assignee_name,r.full_name AS reporter_name,t.resolution,
              NULL::uuid AS plan_id,t.version
            FROM maintenance.tickets t LEFT JOIN maintenance.users u ON u.id=t.assignee_id
              JOIN maintenance.users r ON r.id=t.reporter_id
            WHERE t.asset_id=?
            """+incident+" UNION ALL "+"""
            SELECT 'PREVENTIVE' AS kind,w.id,p.name AS title,w.status,w.created_at AS occurred_at,
              w.scheduled_for,w.completed_at,w.assignee_id,u.full_name AS assignee_name,
              NULL::varchar AS reporter_name,NULL::text AS resolution,w.plan_id,w.version
            FROM maintenance.work_orders w JOIN maintenance.maintenance_plans p ON p.id=w.plan_id
              JOIN maintenance.users u ON u.id=w.assignee_id
            WHERE w.asset_id=?
            """+planned;
        long count=db.queryForObject("SELECT count(*) FROM ("+sql+") h",Long.class,args.toArray());
        args.add(size);args.add(page*size);
        var rows=db.queryForList("SELECT * FROM ("+sql+") h ORDER BY occurred_at DESC,kind,id DESC LIMIT ? OFFSET ?",args.toArray());
        for(var row:rows){
            if(row.get("scheduled_for") instanceof java.sql.Date date)row.put("scheduled_for",date.toLocalDate());
            if("PREVENTIVE".equals(row.get("kind"))){
                row.put("checklist",db.queryForList("SELECT position,description,required,completed,completed_at FROM maintenance.work_order_checklist_items WHERE work_order_id=? ORDER BY position",row.get("id")));
            }else{
                row.put("events",db.queryForList("SELECT sequence_no,event_type,from_status,to_status,occurred_at,note FROM maintenance.ticket_events WHERE ticket_id=? ORDER BY sequence_no",row.get("id")));
            }
        }
        return Map.of("items",rows,"totalElements",count,"page",page,"totalPages",(count+size-1)/size,"scope",admin?"ALL":"RELATED_ONLY");
    }
}
