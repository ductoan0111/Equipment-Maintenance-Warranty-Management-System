package vn.maintenance.asset;

import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Transactional;
import org.springframework.http.HttpStatus;
import org.springframework.web.server.ResponseStatusException;
import java.util.UUID;
import java.util.List;
import java.util.Locale;
import java.util.Map;
import java.time.LocalDate;
import java.time.ZoneId;
import org.springframework.data.domain.PageRequest;
import org.springframework.data.domain.Sort;
import org.springframework.security.access.prepost.PreAuthorize;

@Service
@PreAuthorize("hasAnyRole('ADMIN','TECH','USER')")
public class AssetService {
    private final AssetRepository repository;
    private final RoomRepository rooms;
    private final AssetAccess access;
    public AssetService(AssetRepository repository, RoomRepository rooms, AssetAccess access) {
        this.repository = repository;
        this.rooms = rooms;
        this.access = access;
    }

    @Transactional(readOnly = true)
    public AssetListResponse listAssets(String code, String room, String status, int page, int size, String sort) {
        if (page < 0 || size < 1 || size > 100 || (long) page * size > Integer.MAX_VALUE) {
            throw new ResponseStatusException(HttpStatus.BAD_REQUEST, "Trang phải từ 0; số dòng mỗi trang từ 1 đến 100.");
        }
        code = code.strip().toLowerCase(Locale.ROOT);
        room = room.strip();
        status = status.strip();
        if (code.length() > 30 || room.length() > 20 ||
            !List.of("", "ACTIVE", "REPORTED", "MAINTENANCE").contains(status)) {
            throw new ResponseStatusException(HttpStatus.BAD_REQUEST, "Bộ lọc không hợp lệ.");
        }
        Map<String, String> fields = Map.of("code", "code", "name", "name", "roomCode", "room.code", "status", "status");
        String[] ordering = sort.split(",", -1);
        if (ordering.length != 2 || !fields.containsKey(ordering[0]) ||
            !List.of("asc", "desc").contains(ordering[1])) {
            throw new ResponseStatusException(HttpStatus.BAD_REQUEST, "Sắp xếp theo code, name, roomCode hoặc status với asc/desc.");
        }
        // Stable tie-breaker prevents identical names/statuses from drifting between pages.
        Sort order = Sort.by(Sort.Direction.fromString(ordering[1]), fields.get(ordering[0])).and(Sort.by("id"));
        String pattern = "%" + code.replace("!", "!!").replace("%", "!%").replace("_", "!_") + "%";
        var result = repository.search(pattern, room, status, PageRequest.of(page, size, order));
        return new AssetListResponse(result.getContent().stream().map(this::response).toList(),
            page, size, result.getTotalElements(), result.getTotalPages());
    }

    @Transactional(readOnly = true)
    public List<RoomResponse> listRooms() {
        return rooms.findAll(Sort.by("code")).stream()
            .map(r -> new RoomResponse(r.getCode(), r.getName())).toList();
    }

    @Transactional(readOnly = true)
    public AssetResponse get(UUID id) { return response(active(id)); }

    @Transactional(readOnly = true)
    public WarrantyResponse warranty(UUID id) { return warrantyResponse(active(id)); }

    @Transactional
    @PreAuthorize("hasAnyRole('ADMIN','TECH')")
    public WarrantyResponse saveWarranty(UUID id, WarrantyRequest input) {
        AssetEntity asset = active(id);
        access.requireManagedRoom(asset.getRoom());
        asset.ensureWarranty().update(input);
        asset.touch();
        repository.saveAndFlush(asset);
        return warrantyResponse(asset);
    }

    private WarrantyResponse warrantyResponse(AssetEntity asset) {
        WarrantyEntity w = asset.getWarranty();
        LocalDate today = LocalDate.now(ZoneId.of("Asia/Ho_Chi_Minh"));
        return new WarrantyResponse(asset.getId(), asset.getCode(), w != null,
            w == null ? null : w.getVendor(), w == null ? null : w.getReferenceNumber(),
            asset.getWarrantyEndDate(), WarrantyPolicy.evaluate(asset.getWarrantyEndDate(), today), today);
    }

    @Transactional
    @PreAuthorize("hasRole('ADMIN')")
    public AssetResponse create(AssetRequest input) {
        if (repository.existsByCode(input.code())) throw duplicate();
        return response(repository.saveAndFlush(new AssetEntity(input, room(input.roomCode()))));
    }

    @Transactional
    @PreAuthorize("hasAnyRole('ADMIN','TECH')")
    public AssetResponse update(UUID id, AssetRequest input) {
        AssetEntity asset = active(id);
        access.requireManagedRoom(asset.getRoom());
        if (input.version() == null) {
            throw new ResponseStatusException(HttpStatus.BAD_REQUEST, "Thiếu version. Hãy tải lại thiết bị trước khi lưu.");
        }
        if (!input.version().equals(asset.getVersion())) {
            throw new ResponseStatusException(HttpStatus.CONFLICT, "Thiết bị đã được thay đổi. Hãy tải lại dữ liệu mới trước khi sửa tiếp.");
        }
        if (repository.existsByCodeAndIdNot(input.code(), id)) throw duplicate();
        RoomEntity destination = room(input.roomCode());
        access.requireManagedRoom(destination);
        asset.update(input, destination);
        repository.saveAndFlush(asset);
        return response(asset);
    }

    @Transactional
    @PreAuthorize("hasRole('ADMIN')")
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
            a.getRoom().getName(), a.getStatus(), a.getWarrantyEndDate(), a.getSerialNumber(), a.getVersion());
    }
}
