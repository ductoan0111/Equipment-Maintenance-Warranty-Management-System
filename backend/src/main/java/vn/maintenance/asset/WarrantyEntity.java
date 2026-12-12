package vn.maintenance.asset;

import jakarta.persistence.*;
import java.time.LocalDate;
import java.util.UUID;

@Entity
@Table(name = "warranties", schema = "maintenance")
public class WarrantyEntity {
    @Id private UUID id;
    @OneToOne(fetch = FetchType.LAZY, optional = false)
    @JoinColumn(name = "asset_id", nullable = false, unique = true) private AssetEntity asset;
    @Column(length = 150) private String vendor;
    @Column(name = "reference_number", length = 100) private String referenceNumber;
    @Column(name = "end_date") private LocalDate endDate;

    protected WarrantyEntity() {}
    WarrantyEntity(AssetEntity asset) { this.id = UUID.randomUUID(); this.asset = asset; }
    public String getVendor() { return vendor; }
    public String getReferenceNumber() { return referenceNumber; }
    public LocalDate getEndDate() { return endDate; }
    void setEndDate(LocalDate date) { this.endDate = date; }
    void update(WarrantyRequest request) {
        vendor = request.vendor(); referenceNumber = request.referenceNumber(); endDate = request.endDate();
    }
}
