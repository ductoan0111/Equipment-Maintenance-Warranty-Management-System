package vn.maintenance.asset;

import java.util.List;
import java.util.UUID;
import org.junit.jupiter.api.AfterEach;
import org.junit.jupiter.api.Test;
import org.springframework.security.access.AccessDeniedException;
import org.springframework.security.authentication.UsernamePasswordAuthenticationToken;
import org.springframework.security.core.authority.SimpleGrantedAuthority;
import org.springframework.security.core.context.SecurityContextHolder;
import static org.junit.jupiter.api.Assertions.*;
import static org.mockito.Mockito.*;

class AssetAccessTest {
    final AssetAccess access=new AssetAccess();
    final UUID user=UUID.randomUUID();
    RoomEntity room(UUID manager) {
        var room=mock(RoomEntity.class);when(room.getManagerId()).thenReturn(manager);return room;
    }
    void login(String role) {
        SecurityContextHolder.getContext().setAuthentication(new UsernamePasswordAuthenticationToken(
            user.toString(),null,List.of(new SimpleGrantedAuthority("ROLE_"+role))));
    }
    @AfterEach void cleanup() { SecurityContextHolder.clearContext(); }
    @Test void adminMayEditAnyRoom() { login("ADMIN");assertDoesNotThrow(()->access.requireManagedRoom(room(UUID.randomUUID()))); }
    @Test void assignedTechMayEdit() { login("TECH");assertDoesNotThrow(()->access.requireManagedRoom(room(user))); }
    @Test void otherTechDenied() { login("TECH");assertThrows(AccessDeniedException.class,()->access.requireManagedRoom(room(UUID.randomUUID()))); }
    @Test void userDeniedEvenIfRoomManager() { login("USER");assertThrows(AccessDeniedException.class,()->access.requireManagedRoom(room(user))); }
    @Test void anonymousDenied() { assertThrows(AccessDeniedException.class,()->access.requireManagedRoom(room(user))); }
}
