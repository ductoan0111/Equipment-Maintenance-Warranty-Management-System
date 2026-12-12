package vn.maintenance.asset;

import jakarta.validation.Valid;
import java.util.UUID;
import org.springframework.web.bind.annotation.*;

@RestController
@RequestMapping("/api/assets/{id}/warranty")
public class WarrantyController {
    private final AssetService service;
    public WarrantyController(AssetService service) { this.service = service; }
    @GetMapping public WarrantyResponse get(@PathVariable UUID id) { return service.warranty(id); }
    @PutMapping public WarrantyResponse save(@PathVariable UUID id, @Valid @RequestBody WarrantyRequest input) {
        return service.saveWarranty(id, input);
    }
}
