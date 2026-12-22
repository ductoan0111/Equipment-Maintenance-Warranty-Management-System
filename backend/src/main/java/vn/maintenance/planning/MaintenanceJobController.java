package vn.maintenance.planning;
import java.time.LocalDate;
import java.util.Map;
import org.springframework.security.access.prepost.PreAuthorize;
import org.springframework.web.bind.annotation.*;

@RestController
@RequestMapping("/api/maintenance-plans/jobs")
public class MaintenanceJobController {
    private final MaintenanceJobService service;
    public MaintenanceJobController(MaintenanceJobService service){this.service=service;}
    public record Run(LocalDate asOf) {}
    @PostMapping("/run") @PreAuthorize("hasRole('ADMIN')")
    public Map<String,Object> run(@RequestBody(required=false) Run input){return service.run(input==null?null:input.asOf());}
}
