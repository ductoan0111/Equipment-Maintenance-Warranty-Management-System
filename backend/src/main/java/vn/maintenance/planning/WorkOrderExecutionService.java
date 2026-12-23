package vn.maintenance.planning;

import java.util.*;
import org.springframework.jdbc.core.JdbcTemplate;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Transactional;
import org.springframework.security.core.context.SecurityContextHolder;
import org.springframework.http.HttpStatus;
import org.springframework.web.server.ResponseStatusException;

@Service
public class WorkOrderExecutionService {
    private final JdbcTemplate db;
    public WorkOrderExecutionService(JdbcTemplate db) { this.db=db; }
    private UUID actor() { return UUID.fromString(SecurityContextHolder.getContext().getAuthentication().getName()); }
    private Map<String,Object> lock(UUID id, long version) {
        var rows=db.queryForList("SELECT * FROM maintenance.work_orders WHERE id=? FOR UPDATE",id);
        if(rows.isEmpty()) throw new ResponseStatusException(HttpStatus.NOT_FOUND,"Không tìm thấy phiếu bảo trì.");
        var row=rows.getFirst();
        boolean admin=SecurityContextHolder.getContext().getAuthentication().getAuthorities().stream().anyMatch(a->a.getAuthority().equals("ROLE_ADMIN"));
        if(!admin&&!actor().equals(row.get("assignee_id"))) throw new ResponseStatusException(HttpStatus.FORBIDDEN);
        if(((Number)row.get("version")).longValue()!=version) throw new ResponseStatusException(HttpStatus.CONFLICT,"Phiếu đã thay đổi. Hãy tải lại trước khi thao tác.");
        if("COMPLETED".equals(row.get("status"))) throw new ResponseStatusException(HttpStatus.CONFLICT,"Phiếu đã hoàn tất, không thể sửa checklist.");
        return row;
    }
    @Transactional
    public void tick(UUID id, UUID itemId, boolean completed, long version) {
        lock(id,version);
        int updated=db.update("UPDATE maintenance.work_order_checklist_items SET completed=?,completed_by=?,completed_at=CASE WHEN ? THEN now() ELSE NULL END WHERE id=? AND work_order_id=?",
            completed,completed?actor():null,completed,itemId,id);
        if(updated==0) throw new ResponseStatusException(HttpStatus.NOT_FOUND,"Mục checklist không thuộc phiếu này.");
        db.update("UPDATE maintenance.work_orders SET status='IN_PROGRESS',version=version+1 WHERE id=?",id);
    }
    @Transactional
    public void complete(UUID id,long version) {
        lock(id,version);
        Long missing=db.queryForObject("SELECT count(*) FROM maintenance.work_order_checklist_items WHERE work_order_id=? AND required AND NOT completed",Long.class,id);
        if(missing>0) throw new ResponseStatusException(HttpStatus.CONFLICT,"Chưa hoàn thành tất cả mục bắt buộc.");
        db.update("UPDATE maintenance.work_orders SET status='COMPLETED',completed_at=now(),version=version+1 WHERE id=?",id);
    }
}
