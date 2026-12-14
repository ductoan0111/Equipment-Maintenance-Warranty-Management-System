package vn.maintenance.ticket;

import jakarta.persistence.*;
import java.time.Instant;
import java.util.UUID;

@Entity
@Table(name="ticket_events", schema="maintenance")
public class TicketEventEntity {
    @Id private UUID id;
    @Column(name="ticket_id", nullable=false, updatable=false) private UUID ticketId;
    @Column(name="actor_id", nullable=false, updatable=false) private UUID actorId;
    @Column(name="event_type", nullable=false, length=30, updatable=false) private String eventType;
    @Column(name="from_status", length=30, updatable=false) private String fromStatus;
    @Column(name="to_status", nullable=false, length=30, updatable=false) private String toStatus;
    @Column(name="occurred_at", nullable=false, updatable=false) private Instant occurredAt;
    protected TicketEventEntity() {}
    TicketEventEntity(TicketEntity ticket) {
        id=UUID.randomUUID(); ticketId=ticket.getId(); actorId=ticket.getReporterId();
        eventType="CREATED"; toStatus="NEW"; occurredAt=ticket.getCreatedAt();
    }
}
