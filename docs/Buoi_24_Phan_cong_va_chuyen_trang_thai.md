# Buổi 24 — Phân công và chuyển trạng thái

## Thực hành trên web

1. USER tạo phiếu báo hỏng như buổi 22.
2. ADMIN đăng nhập → **Phân công phiếu** → chọn TECH còn hoạt động → **Giao phiếu**.
3. TECH đó đăng nhập → **Phiếu được giao** → **Bắt đầu sửa**.
4. TECH nhập **Kết quả sửa** → **Khôi phục hoạt động**.
5. Bấm **Xem lịch sử** để xem ai tạo, ai giao, TECH nào sửa và thời điểm từng bước.

Trạng thái phiếu: NEW → IN_PROGRESS → PENDING_CONFIRMATION. Trạng thái thiết
bị: REPORTED → MAINTENANCE → ACTIVE. Nếu thiết bị còn phiếu khác chưa xử lý,
không chuyển máy về ACTIVE. Hạn SLA giữ nguyên từ lúc tạo phiếu. Khôi phục
lưu `restored_at` và `resolution`; đóng phiếu sau xác nhận thuộc buổi 25.

ADMIN xem danh sách toàn bộ phiếu và được phân công lại khi phiếu còn NEW.
TECH chỉ xem hàng đợi được giao và chỉ người được giao mới bắt đầu/khôi phục.
USER xem lịch sử phiếu mình báo. Người ngoài phiếu nhận 403; USER không được
vào màn hình xử lý. Kỹ thuật viên không hoạt động hoặc tài khoản không phải
TECH không thể nhận phân công. Ảnh đính kèm buổi 23 dùng được trong hàng đợi.

## API

| API | Quyền / nội dung |
| --- | --- |
| GET /api/tickets/work?page=0&size=10 | ADMIN tất cả; TECH chỉ phiếu được giao |
| GET /api/tickets/technicians | ADMIN lấy TECH đang hoạt động |
| PUT /api/tickets/{id}/assignment | ADMIN gửi assigneeId và version |
| POST /api/tickets/{id}/start | TECH được giao gửi version |
| POST /api/tickets/{id}/restore | TECH được giao gửi version và resolution |
| GET /api/tickets/{id}/events | Người báo, ADMIN hoặc người được giao |

Đọc version trong kết quả `/work` trước mỗi thao tác. Thành công ghi trả 204,
version cũ hoặc sai bước trả 409, thiếu kết quả sửa trả 400. Không dùng version
cố định khi chạy lại nhiều lần. UI tải lại sau thao tác thành công.

## Thiết kế dữ liệu

Migration V11 mở rộng ticket_events với số thứ tự `sequence_no`, người được
giao và ghi chú. Dữ liệu CREATED cũ được giữ và đánh số. Mỗi thao tác thành
công thêm đúng một sự kiện: CREATED, ASSIGNED, STARTED, RESTORED. Sắp xếp
theo sequence_no để xác định thứ tự ngay cả khi hai mốc thời gian gần nhau.

Khóa phiếu trong transaction để kiểm tra version, cập nhật trạng thái và ghi
lịch sử cùng nhau. Bắt đầu/khôi phục khóa thiết bị trước phiếu để cùng thứ tự
với luồng tạo phiếu. Tăng version của cả phiếu và thiết bị khi phù hợp.
Không có API sửa hoặc xóa lịch sử.

## Kiểm thử

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File .\backend\Test-Session24.ps1
```

Script dùng database riêng và cổng 18094, tạo bốn tài khoản thử rồi tự dọn
database. 11 nhóm kiểm tra HTTP/SQL đã đạt: quyền phân công, assignee hợp lệ,
hàng đợi theo người, người ngoài bị chặn, bước/version sai, thiết bị chuyển
trạng thái, kết quả bắt buộc, lưu restored_at, giữ SLA, thứ tự/người trong lịch
sử và thao tác lặp không tạo sự kiện mới. 37 unit test backend và build Vue đạt.

Đã kiểm tra giao diện ở kích thước điện thoại 390×844: ADMIN giao phiếu,
TECH bắt đầu sửa, nhập kết quả, khôi phục và mở lịch sử thành công; không
tràn ngang. Kiểm thử dùng database riêng, không tạo phiếu thử trong dữ liệu chính.

## Chạy bản mới

Backend đang dùng Docker từ buổi 23. Sau khi đóng gói JAR, chạy:

```powershell
docker compose --profile app up -d --force-recreate backend
```

Frontend chạy tại http://127.0.0.1:5173. Khởi động lại backend có thể cần đăng
nhập lại. Không chạy thêm Start-Dev.ps1 khi container backend đang chiếm 8080.

## Đối chiếu SQL

```sql
SELECT t.id,t.status,t.assignee_id,t.version,t.resolution,t.restored_at,t.due_at
FROM maintenance.tickets t ORDER BY t.created_at DESC;
SELECT e.ticket_id,e.sequence_no,e.event_type,u.full_name AS actor,
       e.assignee_id,e.occurred_at,e.note
FROM maintenance.ticket_events e JOIN maintenance.users u ON u.id=e.actor_id
ORDER BY e.ticket_id,e.sequence_no;
```

Luồng chờ bảo hành, xác nhận và đóng phiếu tiếp tục ở buổi 25. Quyền cập nhật
trực tiếp danh mục thiết bị vẫn là chức năng riêng; không dùng màn hình sửa
danh mục để thay thế quy trình xử lý phiếu.
