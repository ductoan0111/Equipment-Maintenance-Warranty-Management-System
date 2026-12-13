package vn.maintenance.asset;

import java.util.List;
import org.junit.jupiter.api.*;
import org.springframework.context.annotation.*;
import org.springframework.security.config.annotation.method.configuration.EnableMethodSecurity;
import org.springframework.security.access.AccessDeniedException;
import org.springframework.security.authentication.AuthenticationCredentialsNotFoundException;
import org.springframework.security.authentication.UsernamePasswordAuthenticationToken;
import org.springframework.security.core.authority.SimpleGrantedAuthority;
import org.springframework.security.core.context.SecurityContextHolder;
import org.springframework.web.server.ResponseStatusException;
import static org.junit.jupiter.api.Assertions.*;
import static org.mockito.Mockito.*;

class ServiceAuthorizationTest {
    @Configuration @EnableMethodSecurity static class Config {
        @Bean AssetRepository assets() { return mock(AssetRepository.class); }
        @Bean RoomRepository rooms() { return mock(RoomRepository.class); }
        @Bean AssetService service(AssetRepository a,RoomRepository r) { return new AssetService(a,r,new AssetAccess()); }
    }
    AnnotationConfigApplicationContext context;
    AssetService service;
    AssetRepository repository;
    final AssetRequest request=new AssetRequest("TEST","Test","LAB-A",null,null,"ACTIVE",null);
    @BeforeEach void setup() {
        context=new AnnotationConfigApplicationContext(Config.class);
        service=context.getBean(AssetService.class);repository=context.getBean(AssetRepository.class);
    }
    @AfterEach void close() { SecurityContextHolder.clearContext();context.close(); }
    void login(String role) { SecurityContextHolder.getContext().setAuthentication(
        new UsernamePasswordAuthenticationToken("user",null,List.of(new SimpleGrantedAuthority("ROLE_"+role)))); }
    @Test void directServiceReadRequiresAuthentication() {
        assertThrows(AuthenticationCredentialsNotFoundException.class,()->service.listRooms());
        verifyNoInteractions(repository);
    }
    @Test void directServiceUserCannotCreate() {
        login("USER");assertThrows(AccessDeniedException.class,()->service.create(request));
        verifyNoInteractions(repository);
    }
    @Test void directServiceTechCannotDelete() {
        login("TECH");assertThrows(AccessDeniedException.class,()->service.delete(java.util.UUID.randomUUID()));
        verifyNoInteractions(repository);
    }
    @Test void adminReachesBusinessValidation() {
        login("ADMIN");when(repository.existsByCode("TEST")).thenReturn(true);
        assertEquals(409,assertThrows(ResponseStatusException.class,()->service.create(request)).getStatusCode().value());
        verify(repository).existsByCode("TEST");
    }
}
