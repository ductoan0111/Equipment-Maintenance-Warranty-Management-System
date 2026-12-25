package vn.maintenance.notification;

import org.springframework.boot.autoconfigure.condition.ConditionalOnProperty;
import org.springframework.context.annotation.Configuration;
import org.springframework.scheduling.annotation.*;
import org.slf4j.LoggerFactory;

@Configuration
@EnableScheduling
@ConditionalOnProperty(name="app.notifications.enabled",havingValue="true")
public class NotificationScheduler {
    private final NotificationWorker worker;private final NotificationReminderService reminders;
    public NotificationScheduler(NotificationWorker worker,NotificationReminderService reminders){this.worker=worker;this.reminders=reminders;}
    @Scheduled(fixedDelayString="${app.notifications.delay-ms:5000}",initialDelayString="${app.notifications.initial-delay-ms:5000}")
    public void deliver(){try{worker.run();}catch(RuntimeException e){LoggerFactory.getLogger(getClass()).error("Notification worker will retry next interval",e);}}
    @Scheduled(fixedDelayString="${app.notifications.reminder-delay-ms:60000}",initialDelayString="${app.notifications.initial-delay-ms:5000}")
    public void remind(){try{reminders.run(null);}catch(RuntimeException e){LoggerFactory.getLogger(getClass()).error("Reminder job will retry next interval",e);}}
}
