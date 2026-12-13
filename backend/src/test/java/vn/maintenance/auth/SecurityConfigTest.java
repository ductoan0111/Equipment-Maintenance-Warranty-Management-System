package vn.maintenance.auth;

import java.time.Instant;
import java.util.Base64;
import javax.crypto.SecretKey;
import javax.crypto.spec.SecretKeySpec;
import org.junit.jupiter.api.Test;
import org.springframework.mock.env.MockEnvironment;
import org.springframework.security.oauth2.jose.jws.MacAlgorithm;
import org.springframework.security.oauth2.jwt.*;
import static org.junit.jupiter.api.Assertions.*;

class SecurityConfigTest {
    final SecurityConfig config=new SecurityConfig();
    final SecretKey key=new SecretKeySpec(new byte[32],"HmacSHA256");
    String token(String issuer, Instant expiry) {
        var claims=JwtClaimsSet.builder().issuer(issuer).subject("test")
            .issuedAt(expiry.minusSeconds(900)).expiresAt(expiry).build();
        return config.jwtEncoder(key).encode(JwtEncoderParameters.from(
            JwsHeader.with(MacAlgorithm.HS256).build(),claims)).getTokenValue();
    }
    @Test void signedTokenAccepted() {
        assertEquals("test",config.jwtDecoder(key).decode(token("equipment-maintenance",Instant.now().plusSeconds(900))).getSubject());
    }
    @Test void expiredTokenRejected() {
        assertThrows(JwtException.class,()->config.jwtDecoder(key).decode(token("equipment-maintenance",Instant.now().minusSeconds(120))));
    }
    @Test void wrongIssuerRejected() {
        assertThrows(JwtException.class,()->config.jwtDecoder(key).decode(token("another-app",Instant.now().plusSeconds(900))));
    }
    @Test void productionRequiresStrongKey() {
        assertThrows(IllegalStateException.class,()->config.jwtKey(new MockEnvironment()));
        assertThrows(IllegalStateException.class,()->config.jwtKey(new MockEnvironment().withProperty("JWT_SECRET",Base64.getEncoder().encodeToString(new byte[8]))));
    }
    @Test void devKeysAreRandomPerStartup() {
        var env=new MockEnvironment();env.setActiveProfiles("dev");
        assertFalse(java.util.Arrays.equals(config.jwtKey(env).getEncoded(),config.jwtKey(env).getEncoded()));
    }
    @Test void passwordHashUsesSalt() {
        var encoder=config.passwordEncoder();
        String first=encoder.encode("ExamplePassword123"),second=encoder.encode("ExamplePassword123");
        assertNotEquals(first,second);
        assertTrue(encoder.matches("ExamplePassword123",first));
        assertFalse(encoder.matches("wrong",first));
    }
}
