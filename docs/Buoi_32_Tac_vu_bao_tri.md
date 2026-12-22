# Buổi 32 — Tác vụ tạo phiếu bảo trì định kỳ

## Hành vi

Job tìm kế hoạch đang bật, có next_due_date không trống và đã đến hạn.
Mỗi kế hoạch tạo một work order PENDING cho hạn cũ, sao chép checklist mẫu
vào work_order_checklist_items, rồi cập nhật next_due_date và version cùng giao dịch.
Các phiếu giữ bản sao mô tả, thứ tự, mục bắt buộc, thiết bị và TECH tại lúc tạo.
Sửa mẫu checklist sau đó không đổi checklist phiếu đã sinh.

Kỳ quá hạn được gộp: tạo một phiếu cho hạn cũ và chuyển đến kỳ đầu tiên sau ngày chạy,
vẫn bám chu kỳ gốc. Ví dụ hạn 01/10/2026, chu kỳ 30 ngày, chạy ngày 18/12/2026:
phiếu scheduled_for=01/10/2026, kỳ tiếp theo=30/12/2026. Không tạo hàng loạt phiếu
cho những kỳ đã lỡ. Job không tự đánh dấu máy đang sửa hoặc hoàn tất checklist.

Kế hoạch tương lai, chưa có ngày (null) hoặc tắt được giữ nguyên. Nếu thiết bị đã
xóa mềm, TECH không còn hoạt động/không còn vai trò TECH hoặc mẫu rỗng, giữ ngày cũ
và báo skipped để ADMIN xử lý. Lỗi lưu phiếu/checklist làm rollback cả lượt chạy.
Một kế hoạch vượt giới hạn ngày hỗ trợ được bỏ qua và báo lý do.

## Chống tạo trùng và dữ liệu

- Giữ UNIQUE(plan_id,scheduled_for) đã có từ V16; INSERT ON CONFLICT DO NOTHING.
- Khóa advisory PostgreSQL dùng chung giữa scheduler, API và các server; khóa
  bản ghi kế hoạch trong transaction. Hai lượt chạy đồng thời được xử lý tuần tự.
- Cùng ngày, lần đầu tạo phiếu và đưa hạn sang tương lai; lần sau không tạo thêm.
- Nếu con trỏ hạn cũ bị đặt lại thủ công, khóa duy nhất vẫn chặn phiếu trùng.
- V17 cho phép kế hoạch chưa có ngày hạn và thêm bảng checklist thực thi với
  completed, completed_by, completed_at; buổi 33 bổ sung API tick và giao diện.

```mermaid
erDiagram
    maintenance_plans ||--o{ work_orders : plan_id
    maintenance_plans ||--|{ checklist_items : plan_id
    work_orders ||--|{ work_order_checklist_items : work_order_id
    users o|--o{ work_order_checklist_items : completed_by
    work_order_checklist_items {
        uuid id PK
        uuid work_order_id FK
        int position
        varchar description
        boolean required
        boolean completed
        uuid completed_by FK
        timestamptz completed_at
    }
```

## Chạy tự động và API

Docker Compose bật job mặc định (MAINTENANCE_JOB_ENABLED=true), chạy sau khi
khởi động 60 giây và mỗi 60 giây sau lần chạy trước. Tắt bằng biến cùng tên=false
trong .env rồi tạo lại container backend. Chạy Java trực tiếp mặc định tắt;
đặt MAINTENANCE_JOB_ENABLED=true để bật. Scheduler dùng ngày Asia/Ho_Chi_Minh.

- ADMIN: POST `/api/maintenance-plans/jobs/run`, body `{}` chạy theo ngày hiện tại.
- Hoặc `{"asOf":"2026-12-18"}` để thử tại ngày cố định. Đây là chạy thật, không phải
  xem trước; xử lý **tất cả** kế hoạch đến hạn tính đến ngày đó. Không dùng ngày
  tương lai trên dữ liệu thật nếu không muốn tạo phiếu và đẩy lịch trước thời gian.
- GET `/api/work-orders?planId=UUID&page=0&size=20`: danh sách, có lọc theo kế hoạch.
- GET `/api/work-orders/{id}`: chi tiết và checklist riêng.
- ADMIN xem mọi phiếu; TECH chỉ xem phiếu được giao; USER không truy cập.

Phản hồi job: asOf, createdCount, workOrderIds, advancedCount và skipped.
Job chỉ tạo phiếu định kỳ; phiếu sự cố và luồng sửa RAM buổi 30 giữ riêng.

## Postman

Import `docs/postman/Session32.postman_collection.json`, điền email/mật khẩu
ADMIN và TECH trong Variables. Chạy 01–11: tạo kế hoạch ngày hôm nay cho PC-012,
chạy job hai lần, kiểm tra đúng một phiếu và ba mục checklist, ngày hạn tăng 30 ngày,
TECH không được chạy job và ngày không hợp lệ bị từ chối.

Scheduler có thể tạo phiếu trước lúc bấm chạy tay nên createdCount có thể bằng 0;
điều kiện nghiệm thu là kế hoạch mẫu có đúng một phiếu. Mỗi lần chạy lại bước tạo
kế hoạch sẽ tạo một kế hoạch mới. Tài khoản/token để trống trong file xuất.

## Kiểm thử tự động

Build JAR rồi chạy ở thư mục gốc:

```powershell
docker compose up -d --wait postgres
powershell -NoProfile -ExecutionPolicy Bypass -File .\backend\Test-Session32.ps1
```

Database riêng, cổng 18102 và tự dọn. Kiểm tra chạy hai lần, hai request đồng thời,
khóa UNIQUE, rollback, sao chép checklist, phân quyền, kế hoạch tương lai/chưa lịch,
quá hạn và TECH không hợp lệ. Khởi động lại server thử với scheduler thật để xác nhận
job tự tạo phiếu và các tick tiếp theo không tạo thêm. Minh chứng lưu tại
`docs/kiem-thu/Buoi_32_ket_qua.json`; ID chỉ thuộc database thử đã được dọn.

Kết quả: 14 nhóm kiểm thử API/SQL/scheduler đạt, 46 unit test đạt; 9 integration
test có điều kiện được bỏ qua trong Maven. Backend package thành công.
Postman 11 bước đã kiểm tra JSON và cú pháp script, chưa chạy trực tiếp trong Postman.
