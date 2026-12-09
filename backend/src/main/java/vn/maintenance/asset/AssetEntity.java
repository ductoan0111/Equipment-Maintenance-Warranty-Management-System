package vn.maintenance.asset;

import jakarta.persistence.*;
import java.time.LocalDate;
import java.util.UUID;

@Entity
@Table(name = "assets", schema = "maintenance")
public class AssetEntity {
    @Id private UUID id;
    @Column(nullable = false, unique = true, length = 30) private String code;
    @Column(nullable = false, length = 150) private String name;
    @ManyToOne(fetch = FetchType.LAZY, optional = false)
    @JoinColumn(name = "room_id", nullable = false) private RoomEntity room;
    @Column(name = "serial_number", length = 100) private String serialNumber;
    @Column(name = "warranty_end_date") private LocalDate warrantyEndDate;
    @Column(nullable = false, length = 20) private String status;

    protected AssetEntity() {}
    public UUID getId() { return id; }
    public String getCode() { return code; }
    public String getName() { return name; }
    public RoomEntity getRoom() { return room; }
    public String getStatus() { return status; }
    public LocalDate getWarrantyEndDate() { return warrantyEndDate; }
}
