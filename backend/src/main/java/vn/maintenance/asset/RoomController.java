package vn.maintenance.asset;

import java.util.List;
import org.springframework.web.bind.annotation.GetMapping;
import org.springframework.web.bind.annotation.RestController;

@RestController
public class RoomController {
    private final AssetService service;
    public RoomController(AssetService service) { this.service = service; }

    @GetMapping("/api/rooms")
    public List<RoomResponse> listRooms() { return service.listRooms(); }
}
