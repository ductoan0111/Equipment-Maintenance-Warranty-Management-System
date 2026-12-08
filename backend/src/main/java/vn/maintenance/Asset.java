package vn.maintenance;

import java.time.LocalDate;
import java.util.Objects;

/** Thiet bi va ngay ket thuc bao hanh, co the chua duoc cung cap. */
public final class Asset {
    private final String code;
    private final String name;
    private final LocalDate warrantyEndDate;

    public Asset(String code, String name, LocalDate warrantyEndDate) {
        this.code = Objects.requireNonNull(code, "Ma thiet bi la bat buoc");
        this.name = Objects.requireNonNull(name, "Ten thiet bi la bat buoc");
        this.warrantyEndDate = warrantyEndDate;
    }

    public String getCode() {
        return code;
    }

    public String getName() {
        return name;
    }

    public LocalDate getWarrantyEndDate() {
        return warrantyEndDate;
    }

    public WarrantyStatus checkWarranty(LocalDate receivedDate) {
        Objects.requireNonNull(receivedDate, "Ngay nhan phieu la bat buoc");
        if (warrantyEndDate == null) {
            return WarrantyStatus.UNKNOWN;
        }
        if (receivedDate.isAfter(warrantyEndDate)) {
            return WarrantyStatus.EXPIRED;
        }
        return WarrantyStatus.ACTIVE;
    }
}
