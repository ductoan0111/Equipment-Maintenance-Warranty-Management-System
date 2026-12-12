package vn.maintenance.asset;

import java.time.LocalDate;
import java.util.UUID;

public record AssetResponse(UUID id, String code, String name, String roomCode,
                            String roomName, String status, LocalDate warrantyEndDate,
                            String serialNumber, Long version) {}
