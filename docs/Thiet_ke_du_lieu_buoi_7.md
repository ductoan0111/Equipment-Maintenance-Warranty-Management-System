# Buổi 7 — ERD và thiết kế dữ liệu

Phần mở rộng bảo trì định kỳ (buổi 31): [ERD kế hoạch, checklist và work order](Buoi_31_Ke_hoach_bao_tri.md#mô-hình-dữ-liệu-và-erd).

Thiết kế lõi của hệ thống quản lý bảo trì, bảo hành thiết bị. Bốn bảng trong buổi này phục vụ phòng máy, thiết bị, người dùng và phiếu sự cố. SQL đối chiếu: `database/design/session7.sql`. Đây là bản thiết kế, chưa phải migration và chưa thay thế schema `practice` của buổi 6.

## Sơ đồ quan hệ

```mermaid
erDiagram
    users ||--o{ rooms : "phụ trách"
    rooms ||--o{ assets : "chứa"
    assets ||--o{ tickets : "phát sinh"
    users ||--o{ tickets : "báo lỗi"
    users o|--o{ tickets : "được giao"
    users o|--o{ tickets : "đóng phiếu"
    users {
        uuid id PK
        varchar username UK
        varchar full_name
        varchar role
        boolean active
    }
    rooms {
        uuid id PK
        varchar code UK
        varchar name
        uuid manager_id FK
    }
    assets {
        uuid id PK
        varchar code UK
        varchar name
        uuid room_id FK
        varchar serial_number
        date warranty_end_date
        varchar status
    }
    tickets {
        uuid id PK
        uuid asset_id FK
        uuid reporter_id FK
        uuid assignee_id FK
        text description
        varchar priority
        varchar status
        timestamptz created_at
        timestamptz due_at
        timestamptz restored_at
        timestamptz closed_at
        uuid closed_by FK
        text resolution
    }
```

Một phòng có thể chưa có máy hoặc có nhiều máy. Mỗi máy thuộc đúng một phòng. Một máy có thể chưa có phiếu hoặc có nhiều phiếu; mỗi phiếu sự cố gắn đúng một máy. Mỗi phòng có một người phụ trách. Mỗi phiếu có một người báo, chưa nhất thiết có người được giao hay người đóng.

## Khóa và quy ước

- Cả bốn bảng dùng `uuid` làm khóa chính, do backend sinh trước khi INSERT. Khóa không đổi khi sửa tên hoặc chuyển phòng.
- `assets.code` là mã nghiệp vụ duy nhất toàn hệ thống (ví dụ PC-012), dùng để tìm kiếm và hiển thị. Khóa ngoại dùng `id`, không dùng mã.
- Chuẩn hóa mã phòng/máy thành chữ hoa và username thành chữ thường, bỏ khoảng trắng đầu/cuối tại backend. UNIQUE của PostgreSQL phân biệt hoa/thường nên backend phải áp dụng quy tắc này nhất quán.
- `serial_number` chưa bắt buộc, chưa UNIQUE vì chưa xác minh tính duy nhất giữa nhà sản xuất. Thiếu ngày hết hạn dùng NULL, không dùng một ngày giả.
- Không xóa dây chuyền lịch sử: mọi FK dùng ON DELETE RESTRICT. Vô hiệu hóa người dùng bằng `active=false`.
- Dùng `timestamptz` cho sự kiện; API hiển thị theo Asia/Saigon. Dùng `date` cho ngày hết hạn bảo hành.

## Từ điển dữ liệu

PK = khóa chính, FK = khóa ngoại, UK = duy nhất. “Có” nghĩa là NOT NULL; PK luôn bắt buộc.

### users

| Cột | Kiểu | Bắt buộc | Ràng buộc / ý nghĩa |
|---|---|---|---|
| id | uuid | Có | PK, backend sinh |
| username | varchar(100) | Có | UK, không rỗng; tên đăng nhập |
| full_name | varchar(150) | Có | Không rỗng; họ tên |
| role | varchar(10) | Có | USER, TECH hoặc ADMIN |
| active | boolean | Có | Mặc định true; trạng thái sử dụng |

### rooms

| Cột | Kiểu | Bắt buộc | Ràng buộc / ý nghĩa |
|---|---|---|---|
| id | uuid | Có | PK |
| code | varchar(20) | Có | UK, không rỗng, ví dụ LAB-A |
| name | varchar(100) | Có | Không rỗng; tên phòng |
| manager_id | uuid | Có | FK → users.id; người phụ trách |

### assets

| Cột | Kiểu | Bắt buộc | Ràng buộc / ý nghĩa |
|---|---|---|---|
| id | uuid | Có | PK |
| code | varchar(30) | Có | UK, không rỗng, ví dụ PC-012 |
| name | varchar(150) | Có | Không rỗng; tên thiết bị |
| room_id | uuid | Có | FK → rooms.id |
| serial_number | varchar(100) | Không | Số sê-ri; chưa có thông tin dùng NULL |
| warranty_end_date | date | Không | Ngày cuối còn bảo hành; NULL = chưa biết |
| status | varchar(20) | Có | ACTIVE / REPORTED / MAINTENANCE; mặc định ACTIVE |

### tickets

| Cột | Kiểu | Bắt buộc | Ràng buộc / ý nghĩa |
|---|---|---|---|
| id | uuid | Có | PK |
| asset_id | uuid | Có | FK → assets.id |
| reporter_id | uuid | Có | FK → users.id; người báo |
| assignee_id | uuid | Không | FK → users.id; người được giao |
| description | text | Có | Mô tả lỗi không rỗng |
| priority | varchar(10) | Có | NORMAL hoặc HIGH |
| status | varchar(30) | Có | NEW / IN_PROGRESS / UNDER_WARRANTY / PENDING_CONFIRMATION / CLOSED; mặc định NEW |
| created_at | timestamptz | Có | Mặc định CURRENT_TIMESTAMP |
| due_at | timestamptz | Có | Hạn khôi phục, không trước created_at |
| restored_at | timestamptz | Không* | Thời điểm TECH ghi nhận khôi phục; không trước created_at |
| closed_at | timestamptz | Không* | Thời điểm ADMIN đóng phiếu |
| closed_by | uuid | Không* | FK → users.id; ADMIN xác nhận |
| resolution | text | Không* | Kết quả xử lý |

*Khi CLOSED, cả bốn trường cuối bắt buộc có giá trị, resolution không rỗng, restored_at không sau closed_at. Khi chưa CLOSED, closed_at và closed_by phải NULL. Các mốc thời gian xử lý không được trước created_at.

## Quy tắc cần backend thực thi

FK chỉ đảm bảo người dùng tồn tại, không kiểm tra vai trò. Backend phải kiểm tra manager là ADMIN, assignee là TECH, người đóng là ADMIN phụ trách phòng và người dùng còn hoạt động. Kiểm tra quyền và cập nhật phải trong cùng giao dịch.

Giữ trạng thái phiếu giống TicketStatus.java của buổi 4. Luồng đề xuất: NEW → IN_PROGRESS → PENDING_CONFIRMATION → CLOSED; IN_PROGRESS có thể chuyển UNDER_WARRANTY rồi về PENDING_CONFIRMATION. Khi kiểm tra không đạt, trả về IN_PROGRESS hoặc UNDER_WARRANTY, giữ due_at. Không cho phép nhảy trạng thái tùy ý. Chưa cho phép mở lại CLOSED trong phạm vi thiết kế này.

due_at được tính khi tạo phiếu: HIGH +4 giờ, NORMAL +24 giờ liên tục theo đề xuất buổi 2, vẫn cần xác nhận với đơn vị thực tập. Không tính lại hạn khi đổi trạng thái. Chỉ đánh giá đúng hạn sau khi ADMIN xác nhận: restored_at <= due_at. Không dùng closed_at thay cho thời điểm khôi phục.

Tạm không cho chuyển phòng khi thiết bị còn phiếu chưa CLOSED để tránh thay đổi người có quyền xác nhận giữa quá trình xử lý. Khi mở rộng lịch sử điều chuyển sẽ lưu phòng tại thời điểm phát sinh phiếu.

## Phạm vi các buổi sau

Bốn bảng này chưa mô hình hóa toàn bộ SRS: lịch sử chuyển trạng thái, tệp đính kèm, bàn giao bảo hành, kế hoạch/kỳ bảo trì và checklist sẽ có bảng riêng. Phiếu bảo trì cho nhiều máy không được nhét vào tickets.asset_id. Đăng nhập và lưu mật khẩu băm sẽ được thiết kế ở phần xác thực; bảng users hiện chỉ mô tả danh tính và vai trò.

Buổi 8 tạo Spring Boot và migration Flyway cho rooms/assets theo thứ tự phụ thuộc đã chọn. Nếu triển khai rooms với manager_id ngay, phải tạo users trước. Không sửa trực tiếp schema practice để biến thành bảng ứng dụng.

## Kết quả kiểm tra thiết kế

Ngày 09/12/2026 đã chạy `database/design/Test-Session7.ps1` trên PostgreSQL của dự án. Kết quả PASS cho 10 nội dung: truy quan hệ phòng–máy–phiếu, phòng trống, mã trùng, khóa ngoại sai, trạng thái sai, đóng phiếu thiếu dữ liệu, hạn trước ngày tạo, thiếu mô tả, xóa máy đang có phiếu và đóng phiếu hợp lệ. Cuối kiểm tra đã ROLLBACK toàn bộ schema tạm. Kiểm tra này xác nhận ràng buộc dữ liệu, chưa kiểm tra phân quyền hay luồng API.
