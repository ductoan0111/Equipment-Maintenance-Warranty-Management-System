package vn.maintenance.auth;

import java.nio.charset.StandardCharsets;
import java.security.MessageDigest;
import java.security.NoSuchAlgorithmException;
import java.security.SecureRandom;
import java.util.Base64;
import java.util.HexFormat;
import java.util.UUID;
import org.springframework.beans.factory.ObjectProvider;
import org.springframework.beans.factory.annotation.Value;
import org.springframework.http.HttpStatus;
import org.springframework.jdbc.core.JdbcTemplate;
import org.springframework.mail.SimpleMailMessage;
import org.springframework.mail.MailException;
import org.springframework.mail.javamail.JavaMailSender;
import org.springframework.security.crypto.password.PasswordEncoder;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Transactional;
import org.springframework.web.server.ResponseStatusException;

@Service
public class PasswordResetService {
    private final JdbcTemplate db;
    private final PasswordEncoder passwords;
    private final ObjectProvider<JavaMailSender> mail;
    private final String frontendUrl;
    private final SecureRandom random = new SecureRandom();
    public PasswordResetService(JdbcTemplate db, PasswordEncoder passwords,
            ObjectProvider<JavaMailSender> mail, @Value("${app.password-reset.frontend-url:}") String frontendUrl) {
        this.db = db; this.passwords = passwords; this.mail = mail; this.frontendUrl = frontendUrl;
    }
    static String hash(String token) {
        try { return HexFormat.of().formatHex(MessageDigest.getInstance("SHA-256").digest(token.getBytes(StandardCharsets.UTF_8))); }
        catch (NoSuchAlgorithmException e) { throw new IllegalStateException(e); }
    }
    @Transactional
    public void request(String email) {
        var sender = mail.getIfAvailable();
        if (sender == null || frontendUrl.isBlank()) throw unavailable();
        // User row is the shared lock for issuing and consuming tokens, including concurrent requests.
        var users = db.query("SELECT id FROM maintenance.users WHERE email=? AND active=true AND password_hash IS NOT NULL FOR UPDATE",
            (r,n) -> r.getObject("id", UUID.class), email);
        if (users.isEmpty()) return;
        byte[] bytes = new byte[32]; random.nextBytes(bytes);
        String token = Base64.getUrlEncoder().withoutPadding().encodeToString(bytes);
        db.update("DELETE FROM maintenance.password_resets WHERE user_id=?", users.getFirst());
        db.update("INSERT INTO maintenance.password_resets(user_id,token_hash,expires_at) VALUES (?,?,clock_timestamp()+interval '15 minutes')",
            users.getFirst(), hash(token));
        var message = new SimpleMailMessage();
        message.setFrom("no-reply@maintenance.example"); message.setTo(email);
        message.setSubject("Dat lai mat khau - Quan ly thiet bi");
        message.setText("Mở liên kết để đặt lại mật khẩu (có hiệu lực 15 phút, dùng một lần):\n"
            + frontendUrl.replaceAll("/+$", "") + "/#/reset-password?token=" + token
            + "\nNếu không yêu cầu, bạn có thể bỏ qua thư này. Liên kết mới thay thế liên kết trước đó.");
        try { sender.send(message); }
        catch (MailException ex) { throw unavailable(); }
    }
    @Transactional
    public void confirm(String token, String password) {
        if (password.getBytes(StandardCharsets.UTF_8).length > 72)
            throw new ResponseStatusException(HttpStatus.BAD_REQUEST, "Mật khẩu tối đa 72 byte UTF-8.");
        String digest = hash(token);
        var ids = db.query("SELECT user_id FROM maintenance.password_resets WHERE token_hash=?",
            (r,n) -> r.getObject("user_id", UUID.class), digest);
        if (ids.isEmpty()) throw invalid();
        UUID id = ids.getFirst();
        var users = db.query("SELECT id FROM maintenance.users WHERE id=? AND active=true FOR UPDATE",
            (r,n) -> r.getObject("id", UUID.class), id);
        if (users.isEmpty()) throw invalid();
        int consumed = db.update("DELETE FROM maintenance.password_resets WHERE user_id=? AND token_hash=? AND expires_at>clock_timestamp()", id, digest);
        if (consumed != 1) throw invalid();
        db.update("UPDATE maintenance.users SET password_hash=?,password_version=password_version+1 WHERE id=?", passwords.encode(password), id);
    }
    private ResponseStatusException invalid() {
        return new ResponseStatusException(HttpStatus.BAD_REQUEST, "Liên kết không hợp lệ, đã hết hạn hoặc đã được sử dụng.");
    }
    private ResponseStatusException unavailable() {
        return new ResponseStatusException(HttpStatus.SERVICE_UNAVAILABLE, "Chưa gửi được thư đặt lại mật khẩu. Vui lòng thử lại sau.");
    }
}
