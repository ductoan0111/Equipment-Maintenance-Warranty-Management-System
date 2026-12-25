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
@org.springframework.security.config.annotation.method.configuration.EnableMethodSecurity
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
    @Bean SecurityFilterChain security(HttpSecurity http, AuthService users) throws Exception {
        return http.csrf(c->c.disable())
            .sessionManagement(s->s.sessionCreationPolicy(SessionCreationPolicy.STATELESS))
            .authorizeHttpRequests(a->a
                .requestMatchers("/api/auth/register","/api/auth/login","/api/auth/password-reset/request","/api/auth/password-reset/confirm").permitAll()
                .requestMatchers("/api/auth/me").authenticated()
                .requestMatchers("/api/assets/**","/api/rooms","/api/tickets/**","/api/parts/**","/api/maintenance-plans/**","/api/work-orders/**","/api/notifications/**").authenticated()
                .requestMatchers("/error").permitAll()
                .requestMatchers("/v3/api-docs/**", "/v3/api-docs.yaml", "/swagger-ui/**", "/swagger-ui.html").permitAll()
                .anyRequest().denyAll())
            .exceptionHandling(e->e.accessDeniedHandler((req,res,ex)->{
                res.setStatus(403); res.setContentType("application/json;charset=UTF-8");
                res.getWriter().write("{\"message\":\"Bạn không có quyền thực hiện thao tác này.\"}");
            }))
            .oauth2ResourceServer(o->o.jwt(j->j.jwtAuthenticationConverter(jwt->{
                try {
                    // Read current role/active state, rather than trusting a stale role claim.
                    var user=users.me(jwt.getSubject());
                    users.checkPasswordVersion(jwt.getSubject(), jwt.getClaim("pv"));
                    return new org.springframework.security.oauth2.server.resource.authentication.JwtAuthenticationToken(jwt,
                        java.util.List.of(new org.springframework.security.core.authority.SimpleGrantedAuthority("ROLE_"+user.role())));
                } catch (org.springframework.web.server.ResponseStatusException | IllegalArgumentException ex) {
                    throw new org.springframework.security.oauth2.core.OAuth2AuthenticationException("invalid_token");
                }
            })).authenticationEntryPoint((req,res,ex)->{
                res.setStatus(401); res.setContentType("application/json;charset=UTF-8");
                res.getWriter().write("{\"message\":\"Cần đăng nhập hoặc token không hợp lệ.\"}");
            })).build();
    }
}
