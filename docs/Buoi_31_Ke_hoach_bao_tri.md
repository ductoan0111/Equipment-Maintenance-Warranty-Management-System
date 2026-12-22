# Buổi 31 — Kế hoạch bảo trì định kỳ

Cập nhật buổi 32: [job sinh phiếu và checklist thực thi](Buoi_32_Tac_vu_bao_tri.md).
Kế hoạch hiện có thể để trống nextDueDate khi chưa lên lịch; các mô tả dưới đây
ghi lại phạm vi đã bàn giao ở buổi 31.

## Phạm vi

Theo dòng buổi 31 trong kế hoạch: thiết kế maintenance_plans, work_orders,
checklist_items; chọn chu kỳ ngày, ngày đến hạn, TECH phụ trách và checklist.
Một kế hoạch trả được hạn kỳ sau và ba việc kiểm tra cụ thể.

Buổi này có database và API. Job tạo phiếu đến hạn thuộc buổi 32, giao diện
lịch/checklist thuộc buổi 33. `work_orders` hiện là bảng rỗng chuẩn bị cho job.
Không tạo phiếu hoặc đổi ngày đến hạn khi gọi GET.

## Mô hình dữ liệu và ERD

```mermaid
erDiagram
    assets ||--o{ maintenance_plans : asset_id
    users ||--o{ maintenance_plans : assignee_id
    users ||--o{ maintenance_plans : created_by
    maintenance_plans ||--|{ checklist_items : plan_id
    maintenance_plans ||--o{ work_orders : plan_id
    assets ||--o{ work_orders : asset_id
    users ||--o{ work_orders : assignee_id
    maintenance_plans {
        uuid id PK
        uuid asset_id FK
        varchar name
        int interval_days
        date next_due_date
        uuid assignee_id FK
        boolean active
        uuid created_by FK
        timestamptz created_at
        bigint version
    }
    checklist_items {
        uuid id PK
        uuid plan_id FK
        int position
        varchar description
        boolean required
    }
    work_orders {
        uuid id PK
        uuid plan_id FK
        uuid asset_id FK
        uuid assignee_id FK
        date scheduled_for
        varchar status
        timestamptz created_at
        timestamptz completed_at
        bigint version
    }
```

Migration: `V16__maintenance_plans.sql`. Checklist là mẫu của kế hoạch, chưa phải
kết quả tick cho từng phiếu. Snapshot checklist khi tạo phiếu sẽ được bổ sung ở
buổi 32. `work_orders` lưu thiết bị và TECH tại lúc tạo. UNIQUE(plan_id,scheduled_for)
chuẩn bị ngăn tạo trùng một kỳ; UNIQUE(plan_id,position) giữ thứ tự mẫu.
Khóa ngoại không tự xóa dây chuyền lịch sử. Trạng thái work order gồm PENDING,
IN_PROGRESS, COMPLETED; completed_at chỉ có khi COMPLETED.

## API

- POST `/api/maintenance-plans`: chỉ ADMIN, tạo kế hoạch cùng checklist trong một giao dịch.
- GET `/api/maintenance-plans/{id}`: ADMIN hoặc TECH được giao.
- GET `/api/maintenance-plans?page=0&size=20`: ADMIN xem tất cả; TECH chỉ thấy của mình.
- USER bị từ chối; TECH phụ trách phải còn hoạt động; thiết bị không được xóa mềm.
- Chu kỳ 1–3650 ngày, ngày đến hạn 2000-01-01 đến 9990-12-31, checklist 1–50 mục.
  Ngày quá khứ được phép để nhập lịch đến hạn/chậm hạn; không tự chuyển sang hôm nay.

Body mẫu (thay UUID bằng ID thật):

```json
{
  "assetId": "UUID thiết bị",
  "name": "Bảo trì PC-012 định kỳ",
  "intervalDays": 30,
  "nextDueDate": "2026-12-18",
  "assigneeId": "UUID TECH",
  "checklist": [
    {"description": "Vệ sinh quạt và khe thông gió", "required": true},
    {"description": "Kiểm tra RAM và khởi động máy", "required": true},
    {"description": "Kiểm tra sức khỏe và dung lượng SSD", "required": false}
  ]
}
```

Phản hồi dùng tên snake_case cho dữ liệu lưu: next_due_date, interval_days,
assignee_id, asset_code. `following_due_date` là giá trị tính toán:
2026-12-18 + 30 ngày = 2027-01-17. Đây là ngày lịch, không phải tháng hoặc 30×24 giờ;
không phụ thuộc giờ chạy hay múi giờ. Đọc lại vẫn giữ next_due_date ban đầu.
Cho phép nhiều kế hoạch khác nội dung trên một máy; gửi lại POST tạo thêm kế hoạch,
không phải thao tác idempotent. Chỉ bấm Send tạo một lần cho mỗi kế hoạch cần tạo.

## Postman và kiểm thử

Import `docs/postman/Session31.postman_collection.json` (9 bước).
Điền adminEmail/adminPassword, techEmail/techPassword trong Variables rồi chạy
01–09. Collection tự lấy ID TECH, tìm PC-012 và lưu planId. Bước 04 tạo kế hoạch
thật tại baseUrl. Mẫu ngày cố định dùng kiểm tra phép cộng; chỉnh ngày phù hợp
nếu sử dụng thực tế và cập nhật kỳ vọng trong test.

Script tự động (database riêng, cổng 18101, tự dọn):

```powershell
docker compose up -d --wait postgres
powershell -NoProfile -ExecutionPolicy Bypass -File .\backend\Test-Session31.ps1
```

Build backend trước khi chạy script nếu có thay đổi mã. Minh chứng sau lần chạy
thành công: `docs/kiem-thu/Buoi_31_ket_qua.json`. ID thử không tồn tại trong database thật.
Kiểm thử gồm ngày kỳ sau, thứ tự checklist, phân quyền, dữ liệu không hợp lệ,
TECH bị khóa, rollback khi lưu checklist lỗi, GET không đổi hạn và không tạo phiếu.

Kết quả: 10 nhóm API/SQL đạt; 42 unit test đạt, 9 integration test có điều kiện
bỏ qua trong Maven (API/SQL đã chạy riêng). Backend package thành công.
Đã sửa định dạng next_due_date thành YYYY-MM-DD trong phản hồi. Postman 9 bước
đã kiểm tra JSON và cú pháp script; chưa chạy trực tiếp trong ứng dụng Postman.
Database chính đã được sao lưu trước khi áp dụng migration V16; không thêm kế
hoạch mẫu vào dữ liệu thật. Báo cáo tổng hợp: `Báo cáo buổi 31.docx`.
