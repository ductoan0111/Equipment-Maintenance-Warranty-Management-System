package vn.maintenance.planning;

import java.time.LocalDate;
import java.util.*;
import jakarta.validation.Valid;
import jakarta.validation.constraints.*;
import org.springframework.http.HttpStatus;
import org.springframework.web.bind.annotation.*;

@RestController
@RequestMapping("/api/maintenance-plans")
public class MaintenancePlanController {
    private final MaintenancePlanService service;
    public MaintenancePlanController(MaintenancePlanService service) { this.service=service; }
    public record Item(@NotBlank @Size(max=500) String description, @NotNull Boolean required) {}
    public record Create(@NotNull UUID assetId, @NotBlank @Size(max=150) String name,
            @NotNull @Min(1) @Max(3650) Integer intervalDays, @NotNull LocalDate nextDueDate,
            @NotNull UUID assigneeId, @NotNull @Size(min=1,max=50) List<@NotNull @Valid Item> checklist) {}
    @PostMapping @ResponseStatus(HttpStatus.CREATED)
    public Map<String,Object> create(@Valid @RequestBody Create input) { return service.create(input); }
    @GetMapping("/{id}")
    public Map<String,Object> get(@PathVariable UUID id) { return service.get(id); }
    @GetMapping
    public Map<String,Object> list(@RequestParam(defaultValue="0") int page,
            @RequestParam(defaultValue="20") int size) { return service.list(page,size); }
}
