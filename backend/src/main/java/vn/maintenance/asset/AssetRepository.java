package vn.maintenance.asset;

import org.springframework.data.jpa.repository.JpaRepository;
import org.springframework.data.jpa.repository.Query;
import java.util.UUID;
import java.util.Optional;
import org.springframework.data.domain.Page;
import org.springframework.data.domain.Pageable;

public interface AssetRepository extends JpaRepository<AssetEntity, UUID> {
    // Fetch the room in the page query; count uses the same filters without a fetch join.
    @Query(value = """
        select a from AssetEntity a join fetch a.room r left join fetch a.warranty
        where a.deletedAt is null
          and lower(a.code) like :codePattern escape '!'
          and (:room = '' or r.code = :room)
          and (:status = '' or a.status = :status)
        """, countQuery = """
        select count(a) from AssetEntity a join a.room r
        where a.deletedAt is null
          and lower(a.code) like :codePattern escape '!'
          and (:room = '' or r.code = :room)
          and (:status = '' or a.status = :status)
        """)
    Page<AssetEntity> search(String codePattern, String room, String status, Pageable pageable);
    Optional<AssetEntity> findByIdAndDeletedAtIsNull(UUID id);
    boolean existsByCode(String code);
    boolean existsByCodeAndIdNot(String code, UUID id);
}
