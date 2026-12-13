package vn.maintenance.asset;

import jakarta.persistence.*;
import java.util.UUID;

@Entity
@Table(name = "rooms", schema = "maintenance")
public class RoomEntity {
    @Id private UUID id;
    @Column(nullable = false, unique = true, length = 20) private String code;
    @Column(nullable = false, length = 100) private String name;
    @Column(name = "manager_id", nullable = false) private UUID managerId;

    protected RoomEntity() {}
    public String getCode() { return code; }
    public String getName() { return name; }
    public UUID getManagerId() { return managerId; }
}
