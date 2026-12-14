package vn.maintenance.ticket;

import java.time.Clock;
import java.time.temporal.ChronoUnit;
import java.util.UUID;
import org.springframework.http.HttpStatus;
import org.springframework.jdbc.core.JdbcTemplate;
import org.springframework.security.access.prepost.PreAuthorize;
import org.springframework.security.core.context.SecurityContextHolder;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Transactional;
import org.springframework.web.server.ResponseStatusException;

@Service
public class TicketService {
    private final TicketRepository tickets;
    private final TicketEventRepository events;
    private final JdbcTemplate db;
    private final SlaPolicy sla;
    private final Clock clock;
    public TicketService(TicketRepository tickets, TicketEventRepository events, JdbcTemplate db, SlaPolicy sla, Clock clock) {
        this.tickets=tickets; this.events=events; this.db=db; this.sla=sla; this.clock=clock;
    }
    /** Internal application service; the HTTP endpoint and form arrive in session 22. */
    @Transactional
    @PreAuthorize("hasAnyRole('ADMIN','TECH','USER')")
    public TicketEntity create(UUID assetId, String description, TicketPriority priority) {
        if (assetId==null || description==null || description.isBlank() || description.strip().length()>4000 || priority==null)
            throw new ResponseStatusException(HttpStatus.BAD_REQUEST, "Thiết bị, mô tả (1–4000 ký tự) và mức ưu tiên là bắt buộc.");
        var auth=SecurityContextHolder.getContext().getAuthentication();
        UUID reporter;
        try { reporter=UUID.fromString(auth.getName()); }
        catch (RuntimeException ex) { throw new ResponseStatusException(HttpStatus.UNAUTHORIZED); }
        var users=db.queryForList("SELECT id FROM maintenance.users WHERE id=? AND active=true FOR SHARE",UUID.class,reporter);
        if(users.isEmpty()) throw new ResponseStatusException(HttpStatus.UNAUTHORIZED);
        var assets=db.queryForList("SELECT status FROM maintenance.assets WHERE id=? AND deleted_at IS NULL FOR UPDATE",String.class,assetId);
        if(assets.isEmpty()) throw new ResponseStatusException(HttpStatus.NOT_FOUND,"Không tìm thấy thiết bị.");
        if(!"ACTIVE".equals(assets.getFirst())) throw new ResponseStatusException(HttpStatus.CONFLICT,"Thiết bị không ở trạng thái hoạt động.");
        var now=clock.instant().truncatedTo(ChronoUnit.MICROS);
        var ticket=tickets.saveAndFlush(new TicketEntity(assetId,reporter,description.strip(),priority,now,sla.dueAt(now,priority)));
        events.saveAndFlush(new TicketEventEntity(ticket));
        db.update("UPDATE maintenance.assets SET status='REPORTED', version=version+1, updated_at=? WHERE id=?",java.sql.Timestamp.from(now),assetId);
        return ticket;
    }

    @Transactional(readOnly=true)
    @PreAuthorize("hasAnyRole('ADMIN','TECH','USER')")
    public TicketController.TicketPage mine(int page, int size) {
        if(page<0 || size<1 || size>50 || (long)page*size>Integer.MAX_VALUE)
            throw new ResponseStatusException(HttpStatus.BAD_REQUEST,"Trang từ 0; số phiếu mỗi trang từ 1 đến 50.");
        UUID reporter=UUID.fromString(SecurityContextHolder.getContext().getAuthentication().getName());
        var result=tickets.findByReporterId(reporter,org.springframework.data.domain.PageRequest.of(page,size,
            org.springframework.data.domain.Sort.by(org.springframework.data.domain.Sort.Direction.DESC,"createdAt","id")));
        return new TicketController.TicketPage(result.getContent().stream().map(TicketController.TicketView::from).toList(),page,size,result.getTotalElements(),result.getTotalPages());
    }
}
