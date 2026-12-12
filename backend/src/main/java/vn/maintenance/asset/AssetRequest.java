package vn.maintenance.asset;

import jakarta.validation.constraints.NotBlank;
import jakarta.validation.constraints.Pattern;
import jakarta.validation.constraints.Size;
import java.time.LocalDate;

/** Input only: callers cannot set the ID or soft-delete timestamp. */
public record AssetRequest(
    @NotBlank @Size(max = 30) String code,
    @NotBlank @Size(max = 150) String name,
    @NotBlank @Size(max = 20) String roomCode,
    @Size(max = 100) String serialNumber,
    LocalDate warrantyEndDate,
    @NotBlank @Pattern(regexp = "ACTIVE|REPORTED|MAINTENANCE") String status,
    @jakarta.validation.constraints.Min(0) Long version
) {
    public AssetRequest {
        code = clean(code);
        name = clean(name);
        roomCode = clean(roomCode);
        serialNumber = clean(serialNumber);
        status = clean(status);
    }

    private static String clean(String value) { return value == null ? null : value.strip(); }
}
