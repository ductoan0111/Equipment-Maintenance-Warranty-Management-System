package vn.maintenance.asset;

import org.springframework.data.jpa.repository.JpaRepository;
import org.springframework.data.jpa.repository.Query;
import java.util.List;
import java.util.UUID;
import java.util.Optional;

public interface AssetRepository extends JpaRepository<AssetEntity, UUID> {
    // Load room in the same query, avoiding one extra query per device.
    @Query("select a from AssetEntity a join fetch a.room where a.deletedAt is null order by a.code")
    List<AssetEntity> findAllWithRoom();
    Optional<AssetEntity> findByIdAndDeletedAtIsNull(UUID id);
    boolean existsByCode(String code);
    boolean existsByCodeAndIdNot(String code, UUID id);
}
