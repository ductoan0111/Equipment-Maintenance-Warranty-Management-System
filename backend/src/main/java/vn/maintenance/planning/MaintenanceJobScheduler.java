package vn.maintenance.planning;
import org.springframework.boot.autoconfigure.condition.ConditionalOnProperty;
import org.springframework.context.annotation.Configuration;
import org.springframework.scheduling.annotation.*;
import org.slf4j.Logger;
import org.slf4j.LoggerFactory;

@Configuration
@EnableScheduling
@ConditionalOnProperty(name="app.maintenance-job.enabled",havingValue="true")
public class MaintenanceJobScheduler {
    private static final Logger LOG=LoggerFactory.getLogger(MaintenanceJobScheduler.class);
    private final MaintenanceJobService service;
    public MaintenanceJobScheduler(MaintenanceJobService service){this.service=service;}
    @Scheduled(fixedDelayString="${app.maintenance-job.delay-ms:60000}",initialDelayString="${app.maintenance-job.initial-delay-ms:60000}")
    public void tick(){
        try {var result=service.run(null);if(!result.get("createdCount").equals(0)||!((java.util.List<?>)result.get("skipped")).isEmpty())LOG.info("Maintenance job: {}",result);}
        catch(RuntimeException e){LOG.error("Maintenance job rolled back; will retry next interval",e);}
    }
}
