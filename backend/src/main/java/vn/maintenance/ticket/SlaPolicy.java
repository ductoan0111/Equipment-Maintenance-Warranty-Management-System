package vn.maintenance.ticket;

import java.time.Clock;
import java.time.Duration;
import java.time.Instant;
import java.util.Objects;
import org.springframework.stereotype.Component;
import vn.maintenance.TicketStatus;

/** Sample continuous-hour policy from session 2/7; not a contractual SLA. */
@Component
public class SlaPolicy {
    public enum State { WITHIN_DEADLINE, OVERDUE, RESTORED_ON_TIME, RESTORED_LATE }
    public Instant dueAt(Instant createdAt, TicketPriority priority) {
        Objects.requireNonNull(priority, "priority");
        return createdAt.plus(Duration.ofHours(priority == TicketPriority.HIGH ? 4 : 24));
    }
    public State evaluate(TicketStatus status, Instant dueAt, Instant restoredAt, Clock clock) {
        Objects.requireNonNull(status, "status");
        Objects.requireNonNull(dueAt, "dueAt");
        if (status == TicketStatus.CLOSED) {
            Objects.requireNonNull(restoredAt, "Closed tickets require restoredAt");
            return restoredAt.isAfter(dueAt) ? State.RESTORED_LATE : State.RESTORED_ON_TIME;
        }
        return clock.instant().isAfter(dueAt) ? State.OVERDUE : State.WITHIN_DEADLINE;
    }
}
