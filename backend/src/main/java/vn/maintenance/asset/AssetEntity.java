package vn.maintenance.asset;

import jakarta.persistence.*;
import java.time.LocalDate;
import java.time.Instant;
import java.util.UUID;

@Entity
@Table(name = "assets", schema = "maintenance")
public class AssetEntity {
    @Id private UUID id;
    @Version @Column(nullable = false) private Long version;
    @Column(name = "updated_at", nullable = false) private Instant updatedAt = Instant.now();
    @Column(nullable = false, unique = true, length = 30) private String code;
    @Column(nullable = false, length = 150) private String name;
    @ManyToOne(fetch = FetchType.LAZY, optional = false)
    @JoinColumn(name = "room_id", nullable = false) private RoomEntity room;
    @Column(name = "serial_number", length = 100) private String serialNumber;
    @OneToOne(mappedBy = "asset", cascade = CascadeType.ALL, fetch = FetchType.LAZY)
    private WarrantyEntity warranty;
    @Column(nullable = false, length = 20) private String status;
    @Column(name = "deleted_at") private Instant deletedAt;

    protected AssetEntity() {}
    public AssetEntity(AssetRequest input, RoomEntity room) {
        this.id = UUID.randomUUID();
        update(input, room);
    }
    public void update(AssetRequest input, RoomEntity room) {
        this.code = input.code();
        this.name = input.name();
        this.room = room;
        this.serialNumber = input.serialNumber();
        if (warranty != null || input.warrantyEndDate() != null) {
            ensureWarranty().setEndDate(input.warrantyEndDate());
        }
        this.status = input.status();
        touch();
    }
    // Child warranty changes must also invalidate previously loaded asset edit forms.
    public void touch() { updatedAt = Instant.now(); }
    public Long getVersion() { return version; }
    public void softDelete() { this.deletedAt = Instant.now(); }
    public String getSerialNumber() { return serialNumber; }
    public UUID getId() { return id; }
    public String getCode() { return code; }
    public String getName() { return name; }
    public RoomEntity getRoom() { return room; }
    public String getStatus() { return status; }
    public LocalDate getWarrantyEndDate() { return warranty == null ? null : warranty.getEndDate(); }
    public WarrantyEntity getWarranty() { return warranty; }
    public WarrantyEntity ensureWarranty() {
        if (warranty == null) warranty = new WarrantyEntity(this);
        return warranty;
    }
}
