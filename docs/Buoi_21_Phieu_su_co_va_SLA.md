# Buổi 21 — Phiếu sự cố và SLA

## Mục tiêu và phạm vi

Theo kế hoạch 12 tuần: tạo `tickets`, `ticket_events`, lưu hạn xử lý khi tạo
phiếu và kiểm thử bằng đồng hồ giả. Đây là phần nền backend; API
`POST /api/tickets`, biểu mẫu báo hỏng và “Phiếu của tôi” thuộc buổi 22.
Web buổi 21 vẫn giữ giao diện hiện tại.

## Quy tắc SLA mẫu

Áp dụng đề xuất trong `Thiet_ke_du_lieu_buoi_7.md` (tổng hợp yêu cầu buổi 2):

| Ưu tiên | Hạn khôi phục |
| --- | --- |
| HIGH | Thời điểm tạo + 4 giờ liên tục |
| NORMAL | Thời điểm tạo + 24 giờ liên tục |

Đây là quy tắc thực hành, chưa phải cam kết SLA đã được đơn vị thực tập xác nhận.
Không bỏ qua cuối tuần, không dừng đồng hồ khi chờ bảo hành. `due_at` được
lưu một lần, không tính lại mỗi lần đọc hoặc đổi trạng thái. Java dùng `Instant`,
PostgreSQL dùng `timestamptz`; dữ liệu không phụ thuộc múi giờ máy người dùng.

- Phiếu chưa đóng: `now > due_at` là quá hạn. Đúng tại hạn vẫn chưa quá hạn.
- Chỉ chốt kết quả sau khi đóng: `restored_at <= due_at` là khôi phục đúng hạn.
- Dùng thời điểm khôi phục, không dùng thời điểm ADMIN xác nhận đóng phiếu.
- Chưa đóng thì kết quả vẫn tạm thời, kể cả đã ghi nhận thời điểm khôi phục.

## Các phần đã triển khai

1. Migration `V9__tickets_and_events.sql`: bảng phiếu, khóa ngoại tới thiết bị,
   người báo/người xử lý, hạn xử lý và trường đóng phiếu; kiểm tra trạng thái,
   ưu tiên, ngày tháng và dữ liệu bắt buộc khi đóng. Chỉ mục phục vụ tra cứu.
2. `TicketEntity`, `TicketEventEntity` và repository JPA để lưu dữ liệu.
3. `TicketService.create`: lấy người báo từ phiên xác thực, kiểm tra người dùng
   còn hoạt động, thiết bị tồn tại/chưa xóa/đang ACTIVE và mô tả hợp lệ.
4. Lưu phiếu NEW và sự kiện CREATED trong cùng transaction. Sự kiện ghi đúng
   người thực hiện và cùng thời điểm tạo. Lỗi lưu sự kiện sẽ rollback phiếu.
5. `SlaPolicy` và `Clock` có thể thay thế trong test để kiểm tra biên thời gian
   mà không phải chờ thật. Các phương thức chuyển trạng thái sẽ thêm ở buổi 24–25.

Buổi 21 chưa tự đổi trạng thái thiết bị khi tạo phiếu; phần luồng báo hỏng sẽ
được nối tại buổi 22. Bảng sự kiện hiện hỗ trợ CREATED; các loại sự kiện phân
công/chuyển trạng thái sẽ được bổ sung bằng migration mới.

## Cách chạy và kiểm thử

Từ thư mục gốc của dự án:

```powershell
docker compose up -d --wait
powershell -NoProfile -ExecutionPolicy Bypass -File .\backend\Test-Session21.ps1
```

Script tạo database `session21_<mã ngẫu nhiên>`, chạy Flyway/JPA và test rồi
xóa database thử trong `finally`. Không chèn phiếu thử vào `maintenance_dev`.
Chạy với múi giờ UTC để PostgreSQL không gặp tên múi giờ alias của Windows.

Kết quả đã kiểm tra ngày 14/12/2026:

- 12 unit test SLA: hai mức ưu tiên, các mốc trước/tại/sau hạn, chờ bảo hành,
  chờ xác nhận, khôi phục đúng/muộn, dữ liệu bắt buộc.
- 9 integration test PostgreSQL: đúng thiết bị/người báo/hạn/sự kiện, tải lại
  vẫn giữ hạn, từ chối dữ liệu sai, tài nguyên không hợp lệ, thiếu xác thực,
  người báo không tồn tại, rollback khi lỗi sự kiện và ràng buộc SQL.
- 25 unit test cũ vẫn đạt; tổng 37 unit test đạt. Bộ tích hợp chạy riêng bằng
  script, mặc định bị bỏ qua khi chạy Maven không có database thử.

Trong bài test rollback, dòng `simulated event failure` là lỗi cố ý để chứng
minh không lưu phiếu dở dang; kết quả cuối phải là `BUILD SUCCESS`.

## Xem bảng bằng SQL

Khởi động lại backend để Flyway áp dụng V9:

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File .\backend\Start-Dev.ps1
```

Mở terminal khác tại thư mục gốc:

```powershell
docker compose exec postgres psql -U maintenance -d maintenance_dev
```

Trong psql:

```sql
\d maintenance.tickets
\d maintenance.ticket_events
SELECT id, asset_id, reporter_id, priority, status, created_at, due_at
FROM maintenance.tickets ORDER BY created_at DESC;
SELECT ticket_id, actor_id, event_type, from_status, to_status, occurred_at
FROM maintenance.ticket_events ORDER BY occurred_at, id;
```

Không có dòng phiếu trong database thật là bình thường ở buổi này: dữ liệu thử
được tạo trong database riêng và đã dọn. Có thể xem câu lệnh tạo bảng trong
`backend/src/main/resources/db/migration/V9__tickets_and_events.sql`.
