package vn.maintenance.asset;

import org.springframework.security.access.AccessDeniedException;
import org.springframework.security.core.context.SecurityContextHolder;
import org.springframework.stereotype.Component;

@Component
public class AssetAccess {
    public void requireManagedRoom(RoomEntity room) {
        var auth=SecurityContextHolder.getContext().getAuthentication();
        if(auth!=null && auth.isAuthenticated()) {
            if(auth.getAuthorities().stream().anyMatch(a->a.getAuthority().equals("ROLE_ADMIN")))return;
            if(auth.getAuthorities().stream().anyMatch(a->a.getAuthority().equals("ROLE_TECH"))
                && room.getManagerId()!=null && room.getManagerId().toString().equals(auth.getName()))return;
        }
        throw new AccessDeniedException("Bạn không được giao phụ trách phòng của thiết bị này.");
    }
}
