package vn.maintenance.ticket;

import java.time.*;
import org.junit.jupiter.api.Test;
import vn.maintenance.TicketStatus;
import static org.junit.jupiter.api.Assertions.*;

class SlaPolicyTest {
    final SlaPolicy policy=new SlaPolicy();
    final Instant created=Instant.parse("2026-12-14T16:00:00Z");
    final Instant due=created.plusSeconds(4*3600);
    Clock at(Instant time) { return Clock.fixed(time,ZoneOffset.UTC); }
    @Test void highUsesFourContinuousHoursAcrossMidnight() {
        assertEquals(Instant.parse("2026-12-14T20:00:00Z"),policy.dueAt(created,TicketPriority.HIGH));
    }
    @Test void normalUsesTwentyFourHoursAcrossWeekend() {
        var friday=Instant.parse("2026-12-18T16:00:00Z");
        assertEquals(friday.plusSeconds(86400),policy.dueAt(friday,TicketPriority.NORMAL));
    }
    @Test void justBeforeDeadlineIsNotOverdue() {
        assertEquals(SlaPolicy.State.WITHIN_DEADLINE,policy.evaluate(TicketStatus.NEW,due,null,at(due.minusNanos(1000))));
    }
    @Test void exactlyAtDeadlineIsNotOverdue() {
        assertEquals(SlaPolicy.State.WITHIN_DEADLINE,policy.evaluate(TicketStatus.IN_PROGRESS,due,null,at(due)));
    }
    @Test void justAfterDeadlineIsOverdue() {
        assertEquals(SlaPolicy.State.OVERDUE,policy.evaluate(TicketStatus.NEW,due,null,at(due.plusNanos(1000))));
    }
    @Test void warrantyDoesNotPauseClock() {
        assertEquals(SlaPolicy.State.OVERDUE,policy.evaluate(TicketStatus.UNDER_WARRANTY,due,null,at(due.plusSeconds(1))));
    }
    @Test void pendingConfirmationHasNoFinalSlaResult() {
        assertEquals(SlaPolicy.State.OVERDUE,policy.evaluate(TicketStatus.PENDING_CONFIRMATION,due,due.minusSeconds(1),at(due.plusSeconds(1))));
    }
    @Test void closedBeforeDeadlineIsOnTimeEvenIfConfirmedLater() {
        assertEquals(SlaPolicy.State.RESTORED_ON_TIME,policy.evaluate(TicketStatus.CLOSED,due,due.minusNanos(1000),at(due.plusSeconds(86400))));
    }
    @Test void closedExactlyAtDeadlineIsOnTime() {
        assertEquals(SlaPolicy.State.RESTORED_ON_TIME,policy.evaluate(TicketStatus.CLOSED,due,due,at(due.plusSeconds(86400))));
    }
    @Test void restoredAfterDeadlineRemainsLate() {
        assertEquals(SlaPolicy.State.RESTORED_LATE,policy.evaluate(TicketStatus.CLOSED,due,due.plusNanos(1000),at(due.plusSeconds(86400))));
    }
    @Test void missingPriorityRejected() { assertThrows(NullPointerException.class,()->policy.dueAt(created,null)); }
    @Test void closedWithoutRestorationRejected() {
        assertThrows(NullPointerException.class,()->policy.evaluate(TicketStatus.CLOSED,due,null,at(due)));
    }
}
