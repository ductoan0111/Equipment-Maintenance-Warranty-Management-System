package vn.maintenance.notification;

import java.util.*;
import org.springframework.jdbc.core.JdbcTemplate;
import org.springframework.stereotype.Service;
import org.springframework.transaction.PlatformTransactionManager;
import org.springframework.transaction.support.TransactionTemplate;

@Service
public class NotificationWorker {
    private final JdbcTemplate db;private final TransactionTemplate tx;
    public NotificationWorker(JdbcTemplate db,PlatformTransactionManager manager){this.db=db;this.tx=new TransactionTemplate(manager);}
    public Map<String,Integer> run(){
        int delivered=0,failed=0;
        for(int i=0;i<50;i++){
            UUID[] job={null};
            try {
                Boolean found=tx.execute(status->{
                    var rows=db.queryForList("SELECT * FROM maintenance.notification_jobs WHERE status='PENDING' AND available_at<=now() ORDER BY available_at,id LIMIT 1 FOR UPDATE SKIP LOCKED");
                    if(rows.isEmpty())return false;
                    var j=rows.getFirst();job[0]=(UUID)j.get("id");
                    db.update("INSERT INTO maintenance.notifications(id,job_id,recipient_id,kind,title,message,target_path) VALUES(?,?,?,?,?,?,?) ON CONFLICT(job_id) DO NOTHING",
                        UUID.randomUUID(),job[0],j.get("recipient_id"),j.get("kind"),j.get("title"),j.get("message"),j.get("target_path"));
                    db.update("UPDATE maintenance.notification_jobs SET status='DELIVERED',delivered_at=now(),attempts=attempts+1,last_error=NULL WHERE id=?",job[0]);
                    return true;
                });
                if(!Boolean.TRUE.equals(found))break;
                delivered++;
            } catch(RuntimeException e){
                if(job[0]==null)throw e;
                // The failed delivery transaction has rolled back; persist retry separately.
                tx.executeWithoutResult(status->db.update("""
                    UPDATE maintenance.notification_jobs SET attempts=attempts+1,
                      status=CASE WHEN attempts+1>=8 THEN 'FAILED' ELSE 'PENDING' END,
                      available_at=now()+make_interval(secs=>LEAST(3600,5*power(2,LEAST(attempts,10)))::double precision),
                      last_error='Không lưu được thông báo; cần thử lại.'
                    WHERE id=? AND status='PENDING'
                    """,job[0]));
                failed++;
            }
        }
        return Map.of("deliveredCount",delivered,"failedCount",failed);
    }
}
