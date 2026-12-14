package vn.maintenance.auth;

import jakarta.validation.Valid;
import jakarta.validation.constraints.*;
import java.util.Map;
import org.springframework.http.ResponseEntity;
import org.springframework.web.bind.annotation.*;

@RestController
@RequestMapping("/api/auth/password-reset")
public class PasswordResetController {
    private final PasswordResetService service;
    public PasswordResetController(PasswordResetService service) { this.service = service; }
    public record Request(@NotBlank @Email @Size(max=254) String email) {
        public Request { email = AuthController.email(email); }
    }
    public record Confirm(@NotBlank @Pattern(regexp="[A-Za-z0-9_-]{43}") String token,
                          @NotBlank @Size(min=8,max=72) String password) {}
    @PostMapping("/request")
    public ResponseEntity<?> request(@Valid @RequestBody Request input) {
        service.request(input.email());
        return ResponseEntity.accepted().body(Map.of("message", "Nếu tài khoản phù hợp tồn tại, thư hướng dẫn đã được gửi. Vui lòng kiểm tra hộp thư."));
    }
    @PostMapping("/confirm")
    public Map<String,String> confirm(@Valid @RequestBody Confirm input) {
        service.confirm(input.token(), input.password());
        return Map.of("message", "Đã đặt lại mật khẩu. Vui lòng đăng nhập bằng mật khẩu mới.");
    }
}
