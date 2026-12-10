package vn.maintenance.asset;

import org.springframework.web.bind.annotation.*;
import org.springframework.http.ResponseEntity;
import jakarta.validation.Valid;
import java.net.URI;
import java.util.UUID;

@RestController
@RequestMapping("/api/assets")
public class AssetController {
    private final AssetService service;
    public AssetController(AssetService service) { this.service = service; }

    @GetMapping
    public AssetListResponse listAssets(
        @RequestParam(defaultValue = "") String code,
        @RequestParam(defaultValue = "") String room,
        @RequestParam(defaultValue = "") String status,
        @RequestParam(defaultValue = "0") int page,
        @RequestParam(defaultValue = "20") int size,
        @RequestParam(defaultValue = "code,asc") String sort) {
        return service.listAssets(code, room, status, page, size, sort);
    }

    @GetMapping("/{id}")
    public AssetResponse get(@PathVariable UUID id) { return service.get(id); }

    @PostMapping
    public ResponseEntity<AssetResponse> create(@Valid @RequestBody AssetRequest input) {
        AssetResponse created = service.create(input);
        return ResponseEntity.created(URI.create("/api/assets/" + created.id())).body(created);
    }

    @PutMapping("/{id}")
    public AssetResponse update(@PathVariable UUID id, @Valid @RequestBody AssetRequest input) {
        return service.update(id, input);
    }

    @DeleteMapping("/{id}")
    public ResponseEntity<Void> delete(@PathVariable UUID id) {
        service.delete(id);
        return ResponseEntity.noContent().build();
    }
}
