package vn.maintenance.asset;

import java.time.LocalDate;
import org.junit.jupiter.api.Test;
import static org.junit.jupiter.api.Assertions.assertEquals;
import vn.maintenance.WarrantyStatus;

class WarrantyPolicyTest {
    private final LocalDate end = LocalDate.of(2026, 12, 12);
    @Test void activeThroughExpiryDay() {
        assertEquals(WarrantyStatus.ACTIVE, WarrantyPolicy.evaluate(end, end.minusDays(1)));
        assertEquals(WarrantyStatus.ACTIVE, WarrantyPolicy.evaluate(end, end));
    }
    @Test void expiredTheNextDay() {
        assertEquals(WarrantyStatus.EXPIRED, WarrantyPolicy.evaluate(end, end.plusDays(1)));
    }
    @Test void absentDateIsUnknown() {
        assertEquals(WarrantyStatus.UNKNOWN, WarrantyPolicy.evaluate(null, end));
    }
}
