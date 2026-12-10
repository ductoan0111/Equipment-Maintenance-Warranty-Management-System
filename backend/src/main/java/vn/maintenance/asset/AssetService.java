package vn.maintenance.asset;

import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Transactional;
import org.springframework.http.HttpStatus;
import org.springframework.web.server.ResponseStatusException;
import java.util.UUID;

@Service
public class AssetService {
    private final AssetRepository repository;
    private final RoomRepository rooms;
    public AssetService(AssetRepository repository, RoomRepository rooms) {
        this.repository = repository;
        this.rooms = rooms;
    }

    @Transactional(readOnly = true)
    public AssetListResponse listAssets() {
        return new AssetListResponse(repository.findAllWithRoom().stream()
            .map(this::response)
            .toList());
    }

    @Transactional(readOnly = true)
    public AssetResponse get(UUID id) { return response(active(id)); }

    @Transactional
    public AssetResponse create(AssetRequest input) {
        if (repository.existsByCode(input.code())) throw duplicate();
        return response(repository.saveAndFlush(new AssetEntity(input, room(input.roomCode()))));
    }

    @Transactional
    public AssetResponse update(UUID id, AssetRequest input) {
        AssetEntity asset = active(id);
        if (repository.existsByCodeAndIdNot(input.code(), id)) throw duplicate();
        asset.update(input, room(input.roomCode()));
        repository.flush();
        return response(asset);
    }

    @Transactional
    public void delete(UUID id) {
        active(id).softDelete();
        repository.flush();
    }

    private AssetEntity active(UUID id) {
        return repository.findByIdAndDeletedAtIsNull(id)
            .orElseThrow(() -> new ResponseStatusException(HttpStatus.NOT_FOUND, "Không tìm thấy thiết bị đang sử dụng."));
    }

    private RoomEntity room(String code) {
        return rooms.findByCode(code)
            .orElseThrow(() -> new ResponseStatusException(HttpStatus.BAD_REQUEST, "Phòng không tồn tại."));
    }

    private ResponseStatusException duplicate() {
        return new ResponseStatusException(HttpStatus.CONFLICT, "Mã thiết bị đã tồn tại, kể cả thiết bị đã xóa mềm.");
    }

    private AssetResponse response(AssetEntity a) {
        return new AssetResponse(a.getId(), a.getCode(), a.getName(), a.getRoom().getCode(),
            a.getRoom().getName(), a.getStatus(), a.getWarrantyEndDate(), a.getSerialNumber());
    }
}
