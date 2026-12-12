package vn.maintenance.asset;

import jakarta.validation.constraints.NotBlank;
import jakarta.validation.constraints.Size;
import java.time.LocalDate;

public record WarrantyRequest(@NotBlank @Size(max = 150) String vendor,
                              @Size(max = 100) String referenceNumber, LocalDate endDate) {
    public WarrantyRequest {
        vendor = vendor == null ? null : vendor.strip();
        referenceNumber = referenceNumber == null ? null : referenceNumber.strip();
    }
}
