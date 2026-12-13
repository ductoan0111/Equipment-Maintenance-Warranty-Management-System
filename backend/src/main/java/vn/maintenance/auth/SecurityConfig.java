package vn.maintenance.auth;

import java.security.SecureRandom;
import java.util.Base64;
import javax.crypto.SecretKey;
import javax.crypto.spec.SecretKeySpec;
import org.springframework.context.annotation.*;
import org.springframework.core.env.Environment;
import org.springframework.core.env.Profiles;
import org.springframework.security.config.annotation.web.builders.HttpSecurity;
import org.springframework.security.config.http.SessionCreationPolicy;
import org.springframework.security.crypto.bcrypt.BCryptPasswordEncoder;
import org.springframework.security.crypto.password.PasswordEncoder;
import org.springframework.security.oauth2.jose.jws.MacAlgorithm;
import org.springframework.security.oauth2.jwt.*;
import org.springframework.security.web.SecurityFilterChain;

@Configuration
public class SecurityConfig {
    @Bean PasswordEncoder passwordEncoder() { return new BCryptPasswordEncoder(12); }
    @Bean SecretKey jwtKey(Environment env) {
        String configured=env.getProperty("JWT_SECRET", "");
        byte[] bytes;
        if(configured.isBlank()) {
            if(!env.acceptsProfiles(Profiles.of("dev")))
                throw new IllegalStateException("JWT_SECRET base64 is required outside dev.");
            bytes=new byte[32]; new SecureRandom().nextBytes(bytes);
        } else {
            bytes=Base64.getDecoder().decode(configured);
            if(bytes.length<32)throw new IllegalStateException("JWT_SECRET must contain at least 32 random bytes.");
        }
        return new SecretKeySpec(bytes,"HmacSHA256");
    }
    @Bean JwtEncoder jwtEncoder(SecretKey key) { return NimbusJwtEncoder.withSecretKey(key).build(); }
    @Bean JwtDecoder jwtDecoder(SecretKey key) {
        var decoder=NimbusJwtDecoder.withSecretKey(key).macAlgorithm(MacAlgorithm.HS256).build();
        decoder.setJwtValidator(JwtValidators.createDefaultWithIssuer("equipment-maintenance"));
        return decoder;
    }
    @Bean SecurityFilterChain security(HttpSecurity http) throws Exception {
        return http.csrf(c->c.disable())
            .sessionManagement(s->s.sessionCreationPolicy(SessionCreationPolicy.STATELESS))
            .authorizeHttpRequests(a->a
                .requestMatchers("/api/auth/register","/api/auth/login").permitAll()
                .requestMatchers("/api/auth/me").authenticated()
                // Catalog authorization is the next planned session (17).
                .requestMatchers("/api/assets/**","/api/rooms","/error").permitAll()
                .anyRequest().denyAll())
            .oauth2ResourceServer(o->o.jwt(j->{}).authenticationEntryPoint((req,res,ex)->{
                res.setStatus(401); res.setContentType("application/json;charset=UTF-8");
                res.getWriter().write("{\"message\":\"Cần đăng nhập hoặc token không hợp lệ.\"}");
            })).build();
    }
}
