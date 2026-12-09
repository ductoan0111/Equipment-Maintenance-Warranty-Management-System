package vn.maintenance.asset;

import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Transactional;

@Service
public class AssetService {
    private final AssetRepository repository;
    public AssetService(AssetRepository repository) { this.repository = repository; }

    @Transactional(readOnly = true)
    public AssetListResponse listAssets() {
        return new AssetListResponse(repository.findAllWithRoom().stream()
            .map(a -> new AssetResponse(a.getId(), a.getCode(), a.getName(),
                a.getRoom().getCode(), a.getRoom().getName(), a.getStatus(), a.getWarrantyEndDate()))
            .toList());
    }
}
