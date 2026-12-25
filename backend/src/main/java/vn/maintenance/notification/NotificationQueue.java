package vn.maintenance.notification;

import java.util.*;
import org.springframework.jdbc.core.JdbcTemplate;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.*;

@Service
public class NotificationQueue {
    private final JdbcTemplate db;
    public NotificationQueue(JdbcTemplate db){this.db=db;}
    // Enqueue shares the business transaction: both changes commit or neither does.
    @Transactional(propagation=Propagation.MANDATORY)
    public int enqueue(String event,UUID recipient,String kind,String title,String message,String path){
        return db.update("INSERT INTO maintenance.notification_jobs(id,event_key,recipient_id,kind,title,message,target_path) VALUES(?,?,?,?,?,?,?) ON CONFLICT(event_key,recipient_id) DO NOTHING",
            UUID.randomUUID(),event,recipient,kind,title,message,path);
    }
}
