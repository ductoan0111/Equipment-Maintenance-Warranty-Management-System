package vn.maintenance.ticket;
import java.io.IOException;
import java.util.*;
import org.springframework.http.*;
import org.springframework.web.bind.annotation.*;
import org.springframework.web.multipart.MultipartFile;

@RestController
@RequestMapping("/api/tickets/{ticketId}/attachments")
public class AttachmentController {
    private final AttachmentService service;
    public AttachmentController(AttachmentService service){this.service=service;}
    @GetMapping public List<AttachmentService.Info> list(@PathVariable UUID ticketId){return service.list(ticketId);}
    @PostMapping(consumes=MediaType.MULTIPART_FORM_DATA_VALUE)
    public ResponseEntity<AttachmentService.Info> upload(@PathVariable UUID ticketId,@RequestParam MultipartFile file) throws IOException {
        return ResponseEntity.status(201).body(service.upload(ticketId,file));
    }
    @GetMapping("/{id}") public ResponseEntity<byte[]> content(@PathVariable UUID ticketId,@PathVariable UUID id) throws IOException {
        var result=service.content(ticketId,id);
        return ResponseEntity.ok().contentType(MediaType.parseMediaType(result.type())).cacheControl(CacheControl.noStore())
            .header("X-Content-Type-Options","nosniff").header("Content-Disposition","inline; filename=\"attachment\"").body(result.bytes());
    }
}
