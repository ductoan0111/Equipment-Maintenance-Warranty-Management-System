package vn.maintenance.ticket;

import java.time.Instant;
import java.util.List;
import java.util.UUID;
import jakarta.validation.Valid;
import jakarta.validation.constraints.*;
import org.springframework.http.ResponseEntity;
import org.springframework.web.bind.annotation.*;
import vn.maintenance.TicketStatus;

@RestController
@RequestMapping("/api/tickets")
public class TicketController {
    private final TicketService service;
    public TicketController(TicketService service) { this.service=service; }
    public record CreateTicket(@NotNull UUID assetId, @NotBlank @Size(max=4000) String description,
                               @NotNull TicketPriority priority) {
        public CreateTicket { description=description==null?null:description.strip(); }
    }
    public record TicketView(UUID id, UUID assetId, UUID reporterId, String description,
                             TicketPriority priority, TicketStatus status, Instant createdAt, Instant dueAt, long version) {
        static TicketView from(TicketEntity t) {
            return new TicketView(t.getId(),t.getAssetId(),t.getReporterId(),t.getDescription(),t.getPriority(),t.getStatus(),t.getCreatedAt(),t.getDueAt(),t.getVersion());
        }
    }
    public record TicketPage(List<TicketView> items,int page,int size,long totalElements,int totalPages) {}
    @PostMapping
    public ResponseEntity<TicketView> create(@Valid @RequestBody CreateTicket input) {
        return ResponseEntity.status(201).body(TicketView.from(service.create(input.assetId(),input.description(),input.priority())));
    }
    @GetMapping("/mine")
    public TicketPage mine(@RequestParam(defaultValue="0") int page,@RequestParam(defaultValue="10") int size) {
        return service.mine(page,size);
    }
}
