package vn.maintenance.asset;

import java.time.LocalDate;
import vn.maintenance.WarrantyStatus;

public final class WarrantyPolicy {
    private WarrantyPolicy() {}
    public static WarrantyStatus evaluate(LocalDate endDate, LocalDate today) {
        if (endDate == null) return WarrantyStatus.UNKNOWN;
        return today.isAfter(endDate) ? WarrantyStatus.EXPIRED : WarrantyStatus.ACTIVE;
    }
}
