package vn.maintenance.ticket;

import java.io.*;
import java.nio.file.*;
import java.util.*;
import javax.imageio.ImageIO;
import org.springframework.beans.factory.annotation.Value;
import org.springframework.http.HttpStatus;
import org.springframework.jdbc.core.JdbcTemplate;
import org.springframework.security.access.prepost.PreAuthorize;
import org.springframework.security.core.context.SecurityContextHolder;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Transactional;
import org.springframework.transaction.support.*;
import org.springframework.web.multipart.MultipartFile;
import org.springframework.web.server.ResponseStatusException;

@Service
@PreAuthorize("hasAnyRole('USER','TECH','ADMIN')")
public class AttachmentService {
    public record Info(UUID id,String contentType,long sizeBytes) {}
    public record Content(byte[] bytes,String type) {}
    private final JdbcTemplate db;
    private final Path root;
    public AttachmentService(JdbcTemplate db,@Value("${app.attachments.root:./data/ticket-images}") String root) throws IOException {
        this.db=db; this.root=Path.of(root).toAbsolutePath().normalize(); Files.createDirectories(this.root);
    }
    private UUID access(UUID ticket,boolean lock) {
        var auth=SecurityContextHolder.getContext().getAuthentication();
        UUID actor=UUID.fromString(auth.getName());
        var rows=db.queryForList("SELECT reporter_id,assignee_id FROM maintenance.tickets WHERE id=?"+(lock?" FOR UPDATE":""),ticket);
        if(rows.isEmpty()) throw new ResponseStatusException(HttpStatus.NOT_FOUND,"Không tìm thấy phiếu.");
        var row=rows.getFirst();
        boolean admin=auth.getAuthorities().stream().anyMatch(a->a.getAuthority().equals("ROLE_ADMIN"));
        boolean tech=auth.getAuthorities().stream().anyMatch(a->a.getAuthority().equals("ROLE_TECH"));
        if(!admin && !actor.equals(row.get("reporter_id")) && !(tech && actor.equals(row.get("assignee_id"))))
            throw new ResponseStatusException(HttpStatus.FORBIDDEN,"Bạn không có quyền xem ảnh của phiếu này.");
        return actor;
    }
    @Transactional(readOnly=true)
    public List<Info> list(UUID ticket) {
        access(ticket,false);
        return db.query("SELECT id,content_type,size_bytes FROM maintenance.ticket_attachments WHERE ticket_id=? ORDER BY created_at,id",
            (r,n)->new Info(r.getObject(1,UUID.class),r.getString(2),r.getLong(3)),ticket);
    }
    @Transactional
    public Info upload(UUID ticket,MultipartFile file) throws IOException {
        UUID actor=access(ticket,true);
        if(file.isEmpty() || file.getSize()>5242880) throw new ResponseStatusException(HttpStatus.PAYLOAD_TOO_LARGE,"Ảnh phải có dữ liệu và không quá 5 MB.");
        if(db.queryForObject("SELECT count(*) FROM maintenance.ticket_attachments WHERE ticket_id=?",Integer.class,ticket)>=10)
            throw new ResponseStatusException(HttpStatus.BAD_REQUEST,"Mỗi phiếu tối đa 10 ảnh.");
        String format; byte[] bytes;
        // Inspect dimensions before decoding; re-encode to discard metadata and appended payloads.
        try(var raw=file.getInputStream();var input=ImageIO.createImageInputStream(raw)) {
            var readers=ImageIO.getImageReaders(input);
            if(!readers.hasNext()) throw invalidImage();
            var reader=readers.next();
            try {
                format=reader.getFormatName().toLowerCase(Locale.ROOT);
                if(!List.of("png","jpeg","jpg").contains(format)) throw invalidImage();
                reader.setInput(input,true,true);
                if((long)reader.getWidth(0)*reader.getHeight(0)>20000000L) throw invalidImage();
                var image=reader.read(0); var output=new ByteArrayOutputStream();
                if(!ImageIO.write(image,format,output)) throw invalidImage();
                bytes=output.toByteArray();
            } finally {reader.dispose();}
        } catch(javax.imageio.IIOException ex) {throw invalidImage();}
        if(bytes.length>5242880) throw new ResponseStatusException(HttpStatus.PAYLOAD_TOO_LARGE,"Ảnh sau xử lý vượt 5 MB, hãy giảm kích thước ảnh.");
        String type=format.equals("png")?"image/png":"image/jpeg";
        UUID id=UUID.randomUUID(); String key=id+(format.equals("png")?".png":".jpg");
        Path path=root.resolve(key);
        TransactionSynchronizationManager.registerSynchronization(new TransactionSynchronization() {
            @Override public void afterCompletion(int status) {
                if(status!=STATUS_COMMITTED) try {Files.deleteIfExists(path);} catch(IOException ex) {System.getLogger(AttachmentService.class.getName()).log(System.Logger.Level.WARNING,"Could not clean uncommitted attachment",ex);}
            }
        });
        Files.write(path,bytes,StandardOpenOption.CREATE_NEW);
        db.update("INSERT INTO maintenance.ticket_attachments(id,ticket_id,uploaded_by,storage_key,content_type,size_bytes) VALUES (?,?,?,?,?,?)",id,ticket,actor,key,type,bytes.length);
        return new Info(id,type,bytes.length);
    }
    @Transactional(readOnly=true)
    public Content content(UUID ticket,UUID id) throws IOException {
        access(ticket,false);
        var rows=db.queryForList("SELECT storage_key,content_type FROM maintenance.ticket_attachments WHERE id=? AND ticket_id=?",id,ticket);
        if(rows.isEmpty()) throw new ResponseStatusException(HttpStatus.NOT_FOUND,"Không tìm thấy ảnh.");
        Path path=root.resolve((String)rows.getFirst().get("storage_key")).normalize();
        if(!path.startsWith(root) || !Files.isRegularFile(path,LinkOption.NOFOLLOW_LINKS))
            throw new ResponseStatusException(HttpStatus.NOT_FOUND,"Tệp ảnh không còn trong kho lưu trữ.");
        return new Content(Files.readAllBytes(path),(String)rows.getFirst().get("content_type"));
    }
    private ResponseStatusException invalidImage() {return new ResponseStatusException(HttpStatus.BAD_REQUEST,"Chỉ nhận ảnh PNG/JPEG hợp lệ, tối đa 20 triệu điểm ảnh.");}
}
