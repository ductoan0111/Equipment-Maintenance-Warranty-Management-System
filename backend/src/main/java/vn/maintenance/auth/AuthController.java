package vn.maintenance.auth;

import jakarta.validation.Valid;
import jakarta.validation.constraints.*;
import java.util.Locale;
import org.springframework.http.ResponseEntity;
import org.springframework.security.core.annotation.AuthenticationPrincipal;
import org.springframework.security.oauth2.jwt.Jwt;
import org.springframework.web.bind.annotation.*;

@RestController
@RequestMapping("/api/auth")
public class AuthController {
    private final AuthService service;
    public AuthController(AuthService service) { this.service = service; }
    static String email(String value) { return value == null ? null : value.strip().toLowerCase(Locale.ROOT); }
    public record Register(@NotBlank @Email @Size(max=254) String email,
                           @NotBlank @Size(min=8,max=72) String password,
                           @NotBlank @Size(max=150) String fullName) {
        public Register { email = AuthController.email(email); fullName = fullName == null ? null : fullName.strip(); }
    }
    public record Login(@NotBlank @Email @Size(max=254) String email,
                        @NotBlank @Size(max=72) String password) {
        public Login { email = AuthController.email(email); }
    }
    @PostMapping("/register")
    public ResponseEntity<AuthService.UserView> register(@Valid @RequestBody Register input) {
        return ResponseEntity.status(201).body(service.register(input));
    }
    @PostMapping("/login")
    public AuthService.TokenView login(@Valid @RequestBody Login input) { return service.login(input); }
    @GetMapping("/me")
    public AuthService.UserView me(@AuthenticationPrincipal Jwt jwt) { return service.me(jwt.getSubject()); }
}
