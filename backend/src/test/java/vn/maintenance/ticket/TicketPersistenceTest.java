package vn.maintenance.ticket;

import java.time.*;
import java.util.List;
import java.util.UUID;
import org.junit.jupiter.api.*;
import org.junit.jupiter.api.condition.EnabledIfEnvironmentVariable;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.boot.test.context.SpringBootTest;
import org.springframework.boot.test.context.TestConfiguration;
import org.springframework.context.annotation.Bean;
import org.springframework.context.annotation.Primary;
import org.springframework.context.annotation.Import;
import org.springframework.dao.DataIntegrityViolationException;
import org.springframework.jdbc.core.JdbcTemplate;
import org.springframework.security.authentication.UsernamePasswordAuthenticationToken;
import org.springframework.security.core.authority.SimpleGrantedAuthority;
import org.springframework.security.core.context.SecurityContextHolder;
import org.springframework.web.server.ResponseStatusException;
import static org.junit.jupiter.api.Assertions.*;

@SpringBootTest
@Import(TicketPersistenceTest.FixedTime.class)
@EnabledIfEnvironmentVariable(named="SESSION21_DB",matches="true")
class TicketPersistenceTest {
    static final Instant NOW=Instant.parse("2026-12-14T16:00:00Z");
    static final UUID ASSET=UUID.fromString("30000000-0000-0000-0000-000000000010");
    static final UUID REPORTER=UUID.fromString("10000000-0000-0000-0000-000000000001");
    @TestConfiguration static class FixedTime {
        @Bean @Primary Clock fixedTicketClock() { return Clock.fixed(NOW,ZoneOffset.UTC); }
    }
    @Autowired TicketService service;
    @Autowired TicketRepository tickets;
    @Autowired JdbcTemplate db;
    @BeforeEach void login() {
        assertTrue(System.getenv("DB_URL").matches(".*[/]session21_[a-f0-9]+$"),"Only isolated session21 databases are allowed");
        db.update("UPDATE maintenance.assets SET status='ACTIVE' WHERE id=?",ASSET);
        SecurityContextHolder.getContext().setAuthentication(new UsernamePasswordAuthenticationToken(REPORTER.toString(),null,List.of(new SimpleGrantedAuthority("ROLE_USER"))));
    }
    @AfterEach void logout() { SecurityContextHolder.clearContext(); }
    @Test void highTicketAndEventPersistTogetherWithServerReporter() {
        var t=service.create(ASSET,"  Máy không lên nguồn  ",TicketPriority.HIGH);
        var saved=tickets.findById(t.getId()).orElseThrow();
        assertEquals(ASSET,saved.getAssetId()); assertEquals(REPORTER,saved.getReporterId());
        assertEquals("Máy không lên nguồn",saved.getDescription());
        assertEquals(NOW,saved.getCreatedAt()); assertEquals(NOW.plusSeconds(14400),saved.getDueAt());
        var event=db.queryForMap("SELECT * FROM maintenance.ticket_events WHERE ticket_id=?",t.getId());
        assertEquals(REPORTER,event.get("actor_id")); assertEquals("CREATED",event.get("event_type"));
        assertNull(event.get("from_status")); assertEquals("NEW",event.get("to_status"));
        assertEquals(1,db.queryForObject("SELECT count(*) FROM maintenance.ticket_events WHERE ticket_id=? AND occurred_at=(SELECT created_at FROM maintenance.tickets WHERE id=?)",Integer.class,t.getId(),t.getId()));
    }
    @Test void normalDeadlineSurvivesReload() {
        var t=service.create(ASSET,"Quạt phát tiếng ồn",TicketPriority.NORMAL);
        assertEquals(NOW.plusSeconds(86400),tickets.findById(t.getId()).orElseThrow().getDueAt());
    }
    @Test void blankDescriptionRejectedWithoutWriting() {
        long before=tickets.count();
        assertEquals(400,assertThrows(ResponseStatusException.class,()->service.create(ASSET," ",TicketPriority.HIGH)).getStatusCode().value());
        assertEquals(before,tickets.count());
    }
    @Test void missingAssetRejected() {
        assertEquals(404,assertThrows(ResponseStatusException.class,()->service.create(UUID.randomUUID(),"test",TicketPriority.HIGH)).getStatusCode().value());
    }
    @Test void inactiveAssetRejected() {
        assertEquals(409,assertThrows(ResponseStatusException.class,()->service.create(UUID.fromString("30000000-0000-0000-0000-000000000012"),"test",TicketPriority.HIGH)).getStatusCode().value());
    }
    @Test void anonymousCannotCreate() {
        SecurityContextHolder.clearContext();
        assertThrows(org.springframework.security.authentication.AuthenticationCredentialsNotFoundException.class,()->service.create(ASSET,"test",TicketPriority.HIGH));
    }
    @Test void unknownReporterRejected() {
        SecurityContextHolder.getContext().setAuthentication(new UsernamePasswordAuthenticationToken(UUID.randomUUID().toString(),null,List.of(new SimpleGrantedAuthority("ROLE_USER"))));
        assertEquals(401,assertThrows(ResponseStatusException.class,()->service.create(ASSET,"test",TicketPriority.HIGH)).getStatusCode().value());
    }
    @Test void eventFailureRollsBackTicket() {
        long before=tickets.count();
        db.execute("CREATE FUNCTION maintenance.fail_event_s21() RETURNS trigger LANGUAGE plpgsql AS $$ BEGIN RAISE EXCEPTION 'simulated event failure'; END $$");
        db.execute("CREATE TRIGGER fail_event_s21 BEFORE INSERT ON maintenance.ticket_events FOR EACH ROW EXECUTE FUNCTION maintenance.fail_event_s21()");
        try {
            assertThrows(RuntimeException.class,()->service.create(ASSET,"rollback",TicketPriority.HIGH));
            assertEquals(before,tickets.count());
        } finally {
            db.execute("DROP TRIGGER fail_event_s21 ON maintenance.ticket_events");
            db.execute("DROP FUNCTION maintenance.fail_event_s21()");
        }
    }
    @Test void databaseRejectsInvalidDeadlineAndIncompleteClosure() {
        var t=service.create(ASSET,"constraint",TicketPriority.HIGH);
        assertThrows(DataIntegrityViolationException.class,()->db.update("UPDATE maintenance.tickets SET due_at=created_at-interval '1 second' WHERE id=?",t.getId()));
        assertThrows(DataIntegrityViolationException.class,()->db.update("UPDATE maintenance.tickets SET status='CLOSED' WHERE id=?",t.getId()));
        assertThrows(DataIntegrityViolationException.class,()->db.update("UPDATE maintenance.tickets SET reporter_id=? WHERE id=?",UUID.randomUUID(),t.getId()));
        assertThrows(DataIntegrityViolationException.class,()->db.update("UPDATE maintenance.tickets SET priority='INVALID' WHERE id=?",t.getId()));
    }
}
