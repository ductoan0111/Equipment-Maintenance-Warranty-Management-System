package vn.maintenance.ticket;
import java.util.*;
import jakarta.validation.Valid;
import jakarta.validation.constraints.*;
import org.springframework.web.bind.annotation.*;

@RestController
@RequestMapping("/api/tickets")
public class TicketWorkflowController {
    private final TicketWorkflowService service;
    public TicketWorkflowController(TicketWorkflowService service){this.service=service;}
    public record Assignment(@NotNull UUID assigneeId,@NotNull @PositiveOrZero Long version){}
    public record Change(@NotNull @PositiveOrZero Long version,@Size(max=4000) String resolution){}
    @GetMapping("/work") public Map<String,Object> work(@RequestParam(defaultValue="0") int page,@RequestParam(defaultValue="10") int size){return service.queue(page,size);}
    @GetMapping("/technicians") public List<Map<String,Object>> technicians(){return service.technicians();}
    @GetMapping("/{id}/events") public List<Map<String,Object>> history(@PathVariable UUID id){return service.history(id);}
    @PutMapping("/{id}/assignment") @ResponseStatus(org.springframework.http.HttpStatus.NO_CONTENT)
    public void assign(@PathVariable UUID id,@Valid @RequestBody Assignment input){service.assign(id,input.assigneeId(),input.version());}
    @PostMapping("/{id}/start") @ResponseStatus(org.springframework.http.HttpStatus.NO_CONTENT)
    public void start(@PathVariable UUID id,@Valid @RequestBody Change input){service.transition(id,input.version(),null,false);}
    @PostMapping("/{id}/restore") @ResponseStatus(org.springframework.http.HttpStatus.NO_CONTENT)
    public void restore(@PathVariable UUID id,@Valid @RequestBody Change input){service.transition(id,input.version(),input.resolution(),true);}
    @PostMapping("/{id}/warranty") @ResponseStatus(org.springframework.http.HttpStatus.NO_CONTENT)
    public void warranty(@PathVariable UUID id,@Valid @RequestBody Change input){service.warranty(id,input.version());}
    @PostMapping("/{id}/close") @ResponseStatus(org.springframework.http.HttpStatus.NO_CONTENT)
    public void close(@PathVariable UUID id,@Valid @RequestBody Change input){service.close(id,input.version());}
}
