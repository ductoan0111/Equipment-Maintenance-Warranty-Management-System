package vn.maintenance.ticket;
import java.util.*;
import jakarta.validation.Valid;
import jakarta.validation.constraints.*;
import org.springframework.web.bind.annotation.*;
import org.springframework.http.HttpStatus;

@RestController
@RequestMapping("/api/tickets/{ticketId}/parts")
public class PartIssueController {
    private final PartIssueService service;
    public PartIssueController(PartIssueService service){this.service=service;}
    public record Issue(@NotNull UUID requestId,@NotNull UUID partId,@NotNull @Min(1) @Max(1000000) Integer quantity,@Size(max=1000) String note){}
    @PostMapping @ResponseStatus(HttpStatus.CREATED)
    public Map<String,Object> issue(@PathVariable UUID ticketId,@Valid @RequestBody Issue input){return service.issue(ticketId,input.partId(),input.quantity(),input.note(),input.requestId());}
    @GetMapping
    public List<Map<String,Object>> history(@PathVariable UUID ticketId){return service.history(ticketId);}
    @GetMapping("/asset-costs")
    public Map<String,Object> costs(@PathVariable UUID ticketId){return service.assetCosts(ticketId);}
}
