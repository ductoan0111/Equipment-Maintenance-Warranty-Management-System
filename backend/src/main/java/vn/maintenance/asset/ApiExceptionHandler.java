package vn.maintenance.asset;

import java.sql.SQLException;
import java.util.LinkedHashMap;
import java.util.Map;
import org.springframework.dao.DataIntegrityViolationException;
import org.springframework.http.ResponseEntity;
import org.springframework.http.converter.HttpMessageNotReadableException;
import org.springframework.web.bind.MethodArgumentNotValidException;
import org.springframework.web.bind.annotation.ExceptionHandler;
import org.springframework.web.bind.annotation.RestControllerAdvice;
import org.springframework.web.method.annotation.MethodArgumentTypeMismatchException;
import org.springframework.web.server.ResponseStatusException;

@RestControllerAdvice
public class ApiExceptionHandler {
    @ExceptionHandler(org.springframework.web.multipart.support.MissingServletRequestPartException.class)
    public ResponseEntity<?> missingFile(Exception exception) {
        return ResponseEntity.badRequest().body(Map.of("message","Vui lòng chọn ảnh trong trường file."));
    }
    @ExceptionHandler(org.springframework.web.multipart.MaxUploadSizeExceededException.class)
    public ResponseEntity<?> tooLarge(Exception exception) {
        return ResponseEntity.status(413).body(Map.of("message","Ảnh vượt dung lượng cho phép (tối đa 5 MB)."));
    }
    @ExceptionHandler(org.springframework.security.access.AccessDeniedException.class)
    public ResponseEntity<?> forbidden(Exception exception) {
        return ResponseEntity.status(403).body(Map.of("message", "Bạn không có quyền thực hiện thao tác này trên tài nguyên được chọn."));
    }
    @ExceptionHandler({org.springframework.dao.OptimisticLockingFailureException.class,
                       jakarta.persistence.OptimisticLockException.class})
    public ResponseEntity<?> concurrentUpdate(Exception exception) {
        return ResponseEntity.status(409).body(Map.of("message",
            "Thiết bị đã được thay đổi. Hãy tải lại dữ liệu mới trước khi sửa tiếp."));
    }
    @ExceptionHandler(MethodArgumentNotValidException.class)
    public ResponseEntity<?> validation(MethodArgumentNotValidException exception) {
        Map<String, String> fields = new LinkedHashMap<>();
        exception.getBindingResult().getFieldErrors()
            .forEach(error -> fields.putIfAbsent(error.getField(), error.getDefaultMessage()));
        return ResponseEntity.badRequest().body(Map.of("message", "Dữ liệu đầu vào không hợp lệ.", "fields", fields));
    }

    @ExceptionHandler(ResponseStatusException.class)
    public ResponseEntity<?> business(ResponseStatusException exception) {
        return ResponseEntity.status(exception.getStatusCode()).body(Map.of("message", exception.getReason()==null ? "Yêu cầu không hợp lệ." : exception.getReason()));
    }

    @ExceptionHandler({HttpMessageNotReadableException.class, MethodArgumentTypeMismatchException.class})
    public ResponseEntity<?> malformed(Exception exception) {
        return ResponseEntity.badRequest().body(Map.of("message", "JSON, UUID hoặc ngày tháng không hợp lệ."));
    }

    // The DB unique constraint also handles two concurrent requests using the same code.
    @ExceptionHandler(DataIntegrityViolationException.class)
    public ResponseEntity<?> integrity(DataIntegrityViolationException exception) {
        for (Throwable cause = exception; cause != null; cause = cause.getCause()) {
            if (cause instanceof SQLException sql && "23505".equals(sql.getSQLState())) {
                return ResponseEntity.status(409).body(Map.of("message", "Mã thiết bị đã tồn tại."));
            }
        }
        return ResponseEntity.badRequest().body(Map.of("message", "Dữ liệu vi phạm ràng buộc cơ sở dữ liệu."));
    }
}
