package vn.maintenance.notification;

import java.util.*;
import java.time.LocalDate;
import org.springframework.jdbc.core.JdbcTemplate;
import org.springframework.security.access.prepost.PreAuthorize;
import org.springframework.security.core.context.SecurityContextHolder;
import org.springframework.http.HttpStatus;
import org.springframework.web.bind.annotation.*;
import org.springframework.web.server.ResponseStatusException;

@RestController
@RequestMapping("/api/notifications")
@PreAuthorize("isAuthenticated()")
public class NotificationController {
    private final JdbcTemplate db;private final NotificationWorker worker;private final NotificationReminderService reminders;
    public NotificationController(JdbcTemplate db,NotificationWorker worker,NotificationReminderService reminders){this.db=db;this.worker=worker;this.reminders=reminders;}
    private UUID actor(){return UUID.fromString(SecurityContextHolder.getContext().getAuthentication().getName());}
    @GetMapping
    public Map<String,Object> inbox(@RequestParam(defaultValue="0") int page,@RequestParam(defaultValue="10") int size,@RequestParam(defaultValue="false") boolean unreadOnly){
        if(page<0||size<1||size>50||(long)page*size>Integer.MAX_VALUE)throw new ResponseStatusException(HttpStatus.BAD_REQUEST);
        String where=" WHERE recipient_id=?"+(unreadOnly?" AND read_at IS NULL":"");
        long count=db.queryForObject("SELECT count(*) FROM maintenance.notifications"+where,Long.class,actor());
        long unread=db.queryForObject("SELECT count(*) FROM maintenance.notifications WHERE recipient_id=? AND read_at IS NULL",Long.class,actor());
        var items=db.queryForList("SELECT id,kind,title,message,target_path,created_at,read_at FROM maintenance.notifications"+where+" ORDER BY created_at DESC,id DESC LIMIT ? OFFSET ?",actor(),size,page*size);
        return Map.of("items",items,"totalElements",count,"unreadCount",unread,"totalPages",(count+size-1)/size,"page",page);
    }
    @PatchMapping("/{id}/read") @ResponseStatus(HttpStatus.NO_CONTENT)
    public void read(@PathVariable UUID id){
        if(db.update("UPDATE maintenance.notifications SET read_at=coalesce(read_at,now()) WHERE id=? AND recipient_id=?",id,actor())==0)throw new ResponseStatusException(HttpStatus.NOT_FOUND);
    }
    public record Reminder(LocalDate asOf) {}
    @PostMapping("/jobs/reminders") @PreAuthorize("hasRole('ADMIN')")
    public Map<String,Object> reminders(@RequestBody(required=false) Reminder input){return reminders.run(input==null?null:input.asOf());}
    @PostMapping("/jobs/run") @PreAuthorize("hasRole('ADMIN')")
    public Map<String,Integer> run(){return worker.run();}
    @GetMapping("/jobs") @PreAuthorize("hasRole('ADMIN')")
    public Map<String,Object> jobs(){
        return Map.of("counts",db.queryForList("SELECT status,count(*) AS count FROM maintenance.notification_jobs GROUP BY status"),
            "failed",db.queryForList("SELECT id,kind,attempts,last_error,created_at FROM maintenance.notification_jobs WHERE status='FAILED' ORDER BY created_at DESC,id LIMIT 50"));
    }
    @PostMapping("/jobs/{id}/retry") @PreAuthorize("hasRole('ADMIN')") @ResponseStatus(HttpStatus.NO_CONTENT)
    public void retry(@PathVariable UUID id){
        if(db.update("UPDATE maintenance.notification_jobs SET status='PENDING',attempts=0,available_at=now(),last_error=NULL WHERE id=? AND status='FAILED'",id)==0)throw new ResponseStatusException(HttpStatus.CONFLICT,"Chỉ thử lại job đã thất bại sau 8 lần.");
    }
}
