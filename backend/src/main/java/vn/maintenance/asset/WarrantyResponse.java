package vn.maintenance.asset;

import java.time.LocalDate;
import java.util.UUID;
import vn.maintenance.WarrantyStatus;

public record WarrantyResponse(UUID assetId, String assetCode, boolean hasProfile,
    String vendor, String referenceNumber, LocalDate endDate,
    WarrantyStatus status, LocalDate evaluatedOn) {}
