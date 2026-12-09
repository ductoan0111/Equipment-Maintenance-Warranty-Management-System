package vn.maintenance.asset;

import org.springframework.data.jpa.repository.JpaRepository;
import org.springframework.data.jpa.repository.Query;
import java.util.List;
import java.util.UUID;

public interface AssetRepository extends JpaRepository<AssetEntity, UUID> {
    // Load room in the same query, avoiding one extra query per device.
    @Query("select a from AssetEntity a join fetch a.room order by a.code")
    List<AssetEntity> findAllWithRoom();
}
