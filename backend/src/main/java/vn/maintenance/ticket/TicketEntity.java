package vn.maintenance.ticket;

import jakarta.persistence.*;
import java.time.Instant;
import java.util.UUID;
import vn.maintenance.TicketStatus;

@Entity
@Table(name="tickets", schema="maintenance")
public class TicketEntity {
    @Id private UUID id;
    @Column(name="asset_id", nullable=false, updatable=false) private UUID assetId;
    @Column(name="reporter_id", nullable=false, updatable=false) private UUID reporterId;
    @Column(nullable=false, length=4000) private String description;
    @Enumerated(EnumType.STRING) @Column(nullable=false, length=10, updatable=false)
    private TicketPriority priority;
    @Enumerated(EnumType.STRING) @Column(nullable=false, length=30) private TicketStatus status;
    @Column(name="created_at", nullable=false, updatable=false) private Instant createdAt;
    @Column(name="due_at", nullable=false, updatable=false) private Instant dueAt;
    @Column(name="restored_at") private Instant restoredAt;
    @Version private Long version;
    protected TicketEntity() {}
    TicketEntity(UUID assetId, UUID reporterId, String description, TicketPriority priority, Instant createdAt, Instant dueAt) {
        id=UUID.randomUUID(); this.assetId=assetId; this.reporterId=reporterId;
        this.description=description; this.priority=priority; status=TicketStatus.NEW;
        this.createdAt=createdAt; this.dueAt=dueAt;
    }
    public UUID getId() { return id; }
    public UUID getAssetId() { return assetId; }
    public UUID getReporterId() { return reporterId; }
    public String getDescription() { return description; }
    public TicketPriority getPriority() { return priority; }
    public TicketStatus getStatus() { return status; }
    public Instant getCreatedAt() { return createdAt; }
    public Instant getDueAt() { return dueAt; }
    public Instant getRestoredAt() { return restoredAt; }
public Long getVersion(){return version;}
}
