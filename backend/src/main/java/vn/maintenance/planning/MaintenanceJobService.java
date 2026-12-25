package vn.maintenance.planning;

import java.time.*;
import java.sql.Timestamp;
import java.util.*;
import org.springframework.jdbc.core.JdbcTemplate;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Transactional;
import org.springframework.web.server.ResponseStatusException;
import org.springframework.http.HttpStatus;

@Service
public class MaintenanceJobService {
    private final JdbcTemplate db;
    private final Clock clock;
    private final vn.maintenance.notification.NotificationQueue notifications;
    public MaintenanceJobService(JdbcTemplate db,Clock clock,vn.maintenance.notification.NotificationQueue notifications){this.db=db;this.clock=clock;this.notifications=notifications;}
    public LocalDate today(){return LocalDate.now(clock.withZone(ZoneId.of("Asia/Ho_Chi_Minh")));}
    @Transactional
    public Map<String,Object> run(LocalDate asOf){
        LocalDate day=asOf==null?today():asOf;
        if(day.isBefore(LocalDate.of(2000,1,1))||day.isAfter(LocalDate.of(9990,12,31)))
            throw new ResponseStatusException(HttpStatus.BAD_REQUEST,"Ngày chạy từ 2000-01-01 đến 9990-12-31.");
        // All job instances/manual invocations share this transaction-scoped lock.
        db.queryForList("SELECT pg_advisory_xact_lock(32003100)");
        var plans=db.queryForList("SELECT * FROM maintenance.maintenance_plans WHERE active AND next_due_date<=? ORDER BY id FOR UPDATE",day);
        var created=new ArrayList<UUID>();var skipped=new ArrayList<Map<String,Object>>();int advanced=0;
        for(var p:plans){
            UUID plan=(UUID)p.get("id");
            var assets=db.queryForList("SELECT id FROM maintenance.assets WHERE id=? AND deleted_at IS NULL FOR SHARE",p.get("asset_id"));
            var techs=db.queryForList("SELECT id FROM maintenance.users WHERE id=? AND active AND role='TECH' FOR SHARE",p.get("assignee_id"));
            var checklist=db.queryForList("SELECT * FROM maintenance.checklist_items WHERE plan_id=? ORDER BY position FOR SHARE",plan);
            if(assets.isEmpty()||techs.isEmpty()||checklist.isEmpty()){
                skipped.add(Map.of("planId",plan,"reason","Thiết bị, TECH hoặc checklist không còn hợp lệ."));continue;
            }
            LocalDate due=((java.sql.Date)p.get("next_due_date")).toLocalDate();LocalDate next;
            try {next=MaintenanceSchedule.afterRun(due,((Number)p.get("interval_days")).intValue(),day);}
            catch(IllegalArgumentException e){skipped.add(Map.of("planId",plan,"reason",e.getMessage()));continue;}
            UUID id=UUID.randomUUID();
            int inserted=db.update("INSERT INTO maintenance.work_orders(id,plan_id,asset_id,assignee_id,scheduled_for,created_at) VALUES(?,?,?,?,?,?) ON CONFLICT(plan_id,scheduled_for) DO NOTHING",
                id,plan,p.get("asset_id"),p.get("assignee_id"),due,Timestamp.from(clock.instant()));
            if(inserted==1){
                for(var item:checklist)db.update("INSERT INTO maintenance.work_order_checklist_items(id,work_order_id,position,description,required) VALUES(?,?,?,?,?)",
                    UUID.randomUUID(),id,item.get("position"),item.get("description"),item.get("required"));
                notifications.enqueue("work-order-assigned:"+id,(UUID)p.get("assignee_id"),"WORK_ORDER_ASSIGNED","Bạn có phiếu bảo trì mới",p.get("name")+". Ngày thực hiện: "+due+".","/maintenance");
                created.add(id);
            }
            db.update("UPDATE maintenance.maintenance_plans SET next_due_date=?,version=version+1 WHERE id=?",next,plan);advanced++;
        }
        return Map.of("asOf",day,"createdCount",created.size(),"workOrderIds",created,"advancedCount",advanced,"skipped",skipped);
    }
}
