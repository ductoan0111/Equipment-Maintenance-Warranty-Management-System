package vn.maintenance.asset;

import java.util.Optional;
import java.util.UUID;
import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.Test;
import org.springframework.web.server.ResponseStatusException;
import static org.junit.jupiter.api.Assertions.*;
import static org.mockito.Mockito.*;

class AssetServiceTest {
    AssetRepository repository;
    RoomRepository rooms;
    AssetService service;
    final UUID id = UUID.randomUUID();
    AssetRequest input(Long version) {
        return new AssetRequest("TEST", "Device", "LAB-A", null, null, "ACTIVE", version);
    }
    @BeforeEach void setup() {
        repository = mock(AssetRepository.class);
        rooms = mock(RoomRepository.class);
        service = new AssetService(repository, rooms, mock(AssetAccess.class));
    }
    void status(int expected, Runnable action) {
        assertEquals(expected, assertThrows(ResponseStatusException.class, action::run).getStatusCode().value());
    }
    @Test void duplicateCodeDoesNotSave() {
        when(repository.existsByCode("TEST")).thenReturn(true);
        status(409, () -> service.create(input(null)));
        verify(repository, never()).saveAndFlush(any());
        verifyNoInteractions(rooms);
    }
    @Test void missingRoomDoesNotSave() {
        when(rooms.findByCode("LAB-A")).thenReturn(Optional.empty());
        status(400, () -> service.create(input(null)));
        verify(repository, never()).saveAndFlush(any());
    }
    @Test void staleVersionDoesNotMutateEntity() {
        AssetEntity asset = mock(AssetEntity.class);
        when(asset.getVersion()).thenReturn(2L);
        when(repository.findByIdAndDeletedAtIsNull(id)).thenReturn(Optional.of(asset));
        status(409, () -> service.update(id, input(1L)));
        verify(asset, never()).update(any(), any());
        verify(repository, never()).saveAndFlush(any());
    }
    @Test void missingVersionDoesNotSave() {
        when(repository.findByIdAndDeletedAtIsNull(id)).thenReturn(Optional.of(mock(AssetEntity.class)));
        status(400, () -> service.update(id, input(null)));
        verify(repository, never()).saveAndFlush(any());
    }
    @Test void deletedOrUnknownAssetCannotBeEdited() {
        when(repository.findByIdAndDeletedAtIsNull(id)).thenReturn(Optional.empty());
        status(404, () -> service.update(id, input(0L)));
        verify(repository, never()).saveAndFlush(any());
    }
    @Test void deleteMarksEntityInsteadOfRemovingRow() {
        AssetEntity asset = mock(AssetEntity.class);
        when(repository.findByIdAndDeletedAtIsNull(id)).thenReturn(Optional.of(asset));
        service.delete(id);
        verify(asset).softDelete();
        verify(repository).flush();
        verify(repository, never()).delete(any());
        verify(repository, never()).deleteById(any());
    }
    @Test void invalidPaginationNeverQueriesDatabase() {
        status(400, () -> service.listAssets("", "", "", -1, 20, "code,asc"));
        status(400, () -> service.listAssets("", "", "", 0, 101, "code,asc"));
        verifyNoInteractions(repository);
    }
}
