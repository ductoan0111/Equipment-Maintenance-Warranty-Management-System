package vn.maintenance.asset;

import java.math.BigDecimal;
import java.util.*;
import java.time.Clock;
import java.sql.Timestamp;
import jakarta.validation.Valid;
import jakarta.validation.constraints.*;
import org.springframework.jdbc.core.JdbcTemplate;
import org.springframework.security.access.prepost.PreAuthorize;
import org.springframework.security.core.context.SecurityContextHolder;
import org.springframework.transaction.annotation.Transactional;
import org.springframework.web.bind.annotation.*;
import org.springframework.http.HttpStatus;
import org.springframework.web.server.ResponseStatusException;

@RestController
@RequestMapping("/api/parts")
public class PartController {
    private final JdbcTemplate db;
    private final Clock clock;
    public PartController(JdbcTemplate db,Clock clock){this.db=db;this.clock=clock;}
    public record NewPart(@NotBlank @Pattern(regexp="[A-Za-z0-9_-]{1,30}") String code,
                          @NotBlank @Size(max=150) String name,@NotBlank @Size(max=30) String unit){}
    public record Receipt(@NotNull @Min(1) @Max(1000000) Integer quantity,
                          @NotNull @DecimalMin("0") @Digits(integer=16,fraction=2) BigDecimal unitPrice,
                          @Size(max=1000) String note){}
    @GetMapping
    @PreAuthorize("hasAnyRole('ADMIN','TECH')")
    public Map<String,Object> list(@RequestParam(defaultValue="0") int page){
        if(page<0||page>1000000)throw new ResponseStatusException(HttpStatus.BAD_REQUEST);
        return Map.of("items",db.queryForList("SELECT * FROM maintenance.parts ORDER BY code LIMIT 50 OFFSET ?",page*50),
            "totalElements",db.queryForObject("SELECT count(*) FROM maintenance.parts",Long.class));
    }
    @PostMapping
    @ResponseStatus(HttpStatus.CREATED)
    @PreAuthorize("hasRole('ADMIN')")
    public Map<String,Object> create(@Valid @RequestBody NewPart p){
        UUID id=UUID.randomUUID();
        int n=db.update("INSERT INTO maintenance.parts(id,code,name,unit) VALUES(?,?,?,?) ON CONFLICT(code) DO NOTHING",id,p.code().toUpperCase(Locale.ROOT),p.name().strip(),p.unit().strip());
        if(n==0)throw new ResponseStatusException(HttpStatus.CONFLICT,"Mã linh kiện đã tồn tại.");
        return Map.of("id",id);
    }
    @PostMapping("/{id}/receipts")
    @ResponseStatus(HttpStatus.CREATED)
    @PreAuthorize("hasRole('ADMIN')")
    @Transactional
    public Map<String,Object> receive(@PathVariable UUID id,@Valid @RequestBody Receipt input){
        var rows=db.queryForList("SELECT stock FROM maintenance.parts WHERE id=? FOR UPDATE",id);
        if(rows.isEmpty())throw new ResponseStatusException(HttpStatus.NOT_FOUND,"Không tìm thấy linh kiện.");
        if(((Number)rows.getFirst().get("stock")).longValue()+input.quantity()>Integer.MAX_VALUE)throw new ResponseStatusException(HttpStatus.CONFLICT,"Tồn kho vượt giới hạn.");
        UUID movement=UUID.randomUUID();
        UUID actor=UUID.fromString(SecurityContextHolder.getContext().getAuthentication().getName());
        db.update("INSERT INTO maintenance.stock_movements(id,part_id,movement_type,quantity,unit_price,actor_id,occurred_at,note) VALUES(?,?,'IN',?,?,?,?,?)",movement,id,input.quantity(),input.unitPrice(),actor,Timestamp.from(clock.instant()),input.note());
        db.update("UPDATE maintenance.parts SET stock=stock+? WHERE id=?",input.quantity(),id);
        return Map.of("id",movement);
    }
    @GetMapping("/{id}/movements")
    @PreAuthorize("hasAnyRole('ADMIN','TECH')")
    public List<Map<String,Object>> history(@PathVariable UUID id,@RequestParam(defaultValue="0") int page){
        if(page<0||page>1000000)throw new ResponseStatusException(HttpStatus.BAD_REQUEST);
        if(db.queryForObject("SELECT count(*) FROM maintenance.parts WHERE id=?",Integer.class,id)==0)throw new ResponseStatusException(HttpStatus.NOT_FOUND);
        return db.queryForList("SELECT m.*,u.full_name AS actor_name FROM maintenance.stock_movements m JOIN maintenance.users u ON u.id=m.actor_id WHERE part_id=? ORDER BY occurred_at DESC,m.id DESC LIMIT 50 OFFSET ?",id,page*50);
    }
}
