package vn.maintenance.notification;

import java.time.*;
import java.util.*;
import org.springframework.jdbc.core.JdbcTemplate;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Transactional;
import org.springframework.http.HttpStatus;
import org.springframework.web.server.ResponseStatusException;

@Service
public class NotificationReminderService {
    private final JdbcTemplate db;private final NotificationQueue queue;private final Clock clock;
    public NotificationReminderService(JdbcTemplate db,NotificationQueue queue,Clock clock){this.db=db;this.queue=queue;this.clock=clock;}
    @Transactional
    public Map<String,Object> run(LocalDate asOf){
        LocalDate day=asOf==null?LocalDate.now(clock.withZone(ZoneId.of("Asia/Ho_Chi_Minh"))):asOf;
        if(day.isBefore(LocalDate.of(2000,1,1))||day.isAfter(LocalDate.of(9990,12,28)))throw new ResponseStatusException(HttpStatus.BAD_REQUEST,"Ngày nhắc hạn không hợp lệ.");
        var rows=db.queryForList("""
            SELECT p.*,a.code FROM maintenance.maintenance_plans p
            JOIN maintenance.assets a ON a.id=p.asset_id
            JOIN maintenance.users u ON u.id=p.assignee_id
            WHERE p.active AND a.deleted_at IS NULL AND u.active AND u.role='TECH'
              AND p.next_due_date BETWEEN ? AND ? ORDER BY p.id FOR SHARE OF p
            """,day,day.plusDays(3));
        int created=0;
        for(var p:rows){
            String due=p.get("next_due_date").toString();
            created+=queue.enqueue("plan-due:"+p.get("id")+":"+due,(UUID)p.get("assignee_id"),"PLAN_DUE",
                "Kế hoạch bảo trì sắp đến hạn",p.get("code")+" — "+p.get("name")+". Ngày đến hạn: "+due+".","/maintenance");
        }
        return Map.of("asOf",day,"queuedCount",created);
    }
}
