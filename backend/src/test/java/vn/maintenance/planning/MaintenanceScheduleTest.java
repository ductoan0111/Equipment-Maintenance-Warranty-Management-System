package vn.maintenance.planning;
import java.time.LocalDate;
import org.junit.jupiter.api.Test;
import static org.junit.jupiter.api.Assertions.*;
class MaintenanceScheduleTest {
    @Test void dueTodayAdvancesOneCycle() { assertEquals(LocalDate.of(2027,1,17),MaintenanceSchedule.afterRun(LocalDate.of(2026,12,18),30,LocalDate.of(2026,12,18))); }
    @Test void overdueCoalescesToFirstFutureCycle() { assertEquals(LocalDate.of(2027,3,18),MaintenanceSchedule.afterRun(LocalDate.of(2026,12,18),30,LocalDate.of(2027,2,20))); }
    @Test void exactLaterCycleAdvancesBeyondRunDate() { assertEquals(LocalDate.of(2027,2,16),MaintenanceSchedule.afterRun(LocalDate.of(2026,12,18),30,LocalDate.of(2027,1,17))); }
    @Test void futurePlanCannotAdvance() { assertThrows(IllegalArgumentException.class,()->MaintenanceSchedule.afterRun(LocalDate.of(2027,1,1),30,LocalDate.of(2026,12,31))); }
    @Test void crossesYear() { assertEquals(LocalDate.of(2027,1,17),MaintenanceSchedule.next(LocalDate.of(2026,12,18),30)); }
    @Test void leapYearUsesCalendarDays() { assertEquals(LocalDate.of(2028,2,29),MaintenanceSchedule.next(LocalDate.of(2028,2,28),1)); }
    @Test void notCalendarMonths() { assertEquals(LocalDate.of(2027,3,2),MaintenanceSchedule.next(LocalDate.of(2027,1,31),30)); }
    @Test void rejectsInvalidIntervals() { for(int n:new int[]{0,-1,3651})assertThrows(IllegalArgumentException.class,()->MaintenanceSchedule.next(LocalDate.of(2026,1,1),n)); }
    @Test void rejectsUnboundedDates() { assertThrows(IllegalArgumentException.class,()->MaintenanceSchedule.next(LocalDate.MAX,1));assertThrows(IllegalArgumentException.class,()->MaintenanceSchedule.next(null,1)); }
}
