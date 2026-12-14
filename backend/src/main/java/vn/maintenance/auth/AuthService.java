package vn.maintenance.auth;

import java.nio.charset.StandardCharsets;
import java.time.Instant;
import java.util.UUID;
import org.springframework.dao.DuplicateKeyException;
import org.springframework.http.HttpStatus;
import org.springframework.jdbc.core.JdbcTemplate;
import org.springframework.security.crypto.password.PasswordEncoder;
import org.springframework.security.oauth2.jose.jws.MacAlgorithm;
import org.springframework.security.oauth2.jwt.*;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Transactional;
import org.springframework.web.server.ResponseStatusException;

@Service
public class AuthService {
    public record UserView(UUID id, String email, String fullName, String role) {}
    public record TokenView(String accessToken, String tokenType, long expiresIn, UserView user) {}
    private record Account(UserView user, String hash, boolean active, int version) {}
    private final JdbcTemplate db;
    private final PasswordEncoder passwords;
    private final JwtEncoder encoder;
    private final String dummyHash;
    public AuthService(JdbcTemplate db, PasswordEncoder passwords, JwtEncoder encoder) {
        this.db=db; this.passwords=passwords; this.encoder=encoder;
        dummyHash=passwords.encode(UUID.randomUUID().toString());
    }
    @Transactional
    public UserView register(AuthController.Register input) {
        if (input.password().getBytes(StandardCharsets.UTF_8).length > 72)
            throw new ResponseStatusException(HttpStatus.BAD_REQUEST,"Mật khẩu tối đa 72 byte UTF-8.");
        UUID id=UUID.randomUUID();
        try {
            db.update("INSERT INTO maintenance.users(id,username,full_name,role,email,password_hash) VALUES (?,?,?,'USER',?,?)",
                id, id.toString(), input.fullName(), input.email(), passwords.encode(input.password()));
        } catch (DuplicateKeyException ex) {
            throw new ResponseStatusException(HttpStatus.CONFLICT,"Email đã được đăng ký.");
        }
        return new UserView(id,input.email(),input.fullName(),"USER");
    }
    @Transactional(readOnly=true)
    public TokenView login(AuthController.Login input) {
        var accounts=db.query("SELECT id,email,full_name,role,password_hash,active,password_version FROM maintenance.users WHERE email=?",
            (r,n)->new Account(new UserView(r.getObject("id",UUID.class),r.getString("email"),r.getString("full_name"),r.getString("role")),r.getString("password_hash"),r.getBoolean("active"),r.getInt("password_version")),input.email());
        Account a=accounts.isEmpty()?null:accounts.getFirst();
        String hash=a==null?dummyHash:a.hash();
        boolean valid=input.password().getBytes(StandardCharsets.UTF_8).length<=72 && passwords.matches(input.password(),hash);
        if (!valid || a==null || !a.active()) throw unauthorized();
        Instant now=Instant.now();
        var claims=JwtClaimsSet.builder().issuer("equipment-maintenance").subject(a.user().id().toString())
            .issuedAt(now).expiresAt(now.plusSeconds(900)).claim("role",a.user().role()).claim("pv",a.version()).build();
        String token=encoder.encode(JwtEncoderParameters.from(JwsHeader.with(MacAlgorithm.HS256).build(),claims)).getTokenValue();
        return new TokenView(token,"Bearer",900,a.user());
    }
    @Transactional(readOnly=true)
    public UserView me(String subject) {
        UUID id;
        try { id=UUID.fromString(subject); } catch (IllegalArgumentException ex) { throw unauthorized(); }
        var users=db.query("SELECT id,email,full_name,role FROM maintenance.users WHERE id=? AND active=true AND email IS NOT NULL",
            (r,n)->new UserView(r.getObject("id",UUID.class),r.getString("email"),r.getString("full_name"),r.getString("role")),id);
        if(users.isEmpty())throw unauthorized();
        return users.getFirst();
    }
    @Transactional(readOnly=true)
    public void checkPasswordVersion(String subject, Number version) {
        Integer current = db.queryForObject("SELECT password_version FROM maintenance.users WHERE id=?", Integer.class, UUID.fromString(subject));
        if (version == null || current == null || version.longValue() != current.longValue()) throw unauthorized();
    }
    private ResponseStatusException unauthorized() {
        return new ResponseStatusException(HttpStatus.UNAUTHORIZED,"Email hoặc mật khẩu không đúng, hoặc tài khoản không hoạt động.");
    }
}
