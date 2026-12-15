# Hệ thống quản lý bảo trì và bảo hành thiết bị

## Bắt đầu nhanh — mốc buổi 20

Buổi 24 có **Phân công phiếu** cho ADMIN và **Phiếu được giao** cho TECH,
ghi kết quả khôi phục và lịch sử từng bước. Xem
[hướng dẫn buổi 24](docs/Buoi_24_Phan_cong_va_chuyen_trang_thai.md).

Buổi 23 thêm **Ảnh đính kèm** trong mỗi phiếu: PNG/JPEG tối đa 5 MB, xem ảnh
theo quyền. Xem [hướng dẫn buổi 23](docs/Buoi_23_Anh_dinh_kem.md).
Backend có thể chạy trong Docker bằng `docker compose --profile app up -d backend`
sau khi đóng gói JAR; ảnh dùng bind volume `backend/data/ticket-images`.
Khi backend Docker đang chạy ở 8080, không chạy thêm Start-Dev.ps1 cùng cổng;
muốn chuyển về Java trên máy thì chạy `docker compose stop backend` trước.

Buổi 22 đã có menu **Báo hỏng và phiếu của tôi**, API tạo phiếu và danh sách
cá nhân. Xem [hướng dẫn buổi 22](docs/Buoi_22_Form_bao_hong.md), hoặc import
`docs/postman/Session22.postman_collection.json` để thực hành.

Buổi 21 đã bổ sung nền dữ liệu phiếu sự cố và SLA (HIGH 4 giờ, NORMAL 24 giờ).
Xem [hướng dẫn buổi 21](docs/Buoi_21_Phieu_su_co_va_SLA.md) và chạy
`powershell -NoProfile -ExecutionPolicy Bypass -File .\backend\Test-Session21.ps1`
để kiểm tra trên database tạm. API/form báo hỏng thuộc buổi 22.

Ứng dụng gồm Vue 3/TypeScript, Spring Boot 4.2/Java 21, PostgreSQL 17 và hộp thư
thử Mailpit. Đã có đăng nhập, phân quyền, đặt lại mật khẩu, danh mục thiết bị,
lọc/phân trang, sửa thiết bị, xóa mềm và hồ sơ bảo hành.

### 1. Chuẩn bị máy và database

Cần Git, JDK 21 (JAVA_HOME và PATH đúng), Node.js 24.12+ hoặc 22.18+ tương thích
package.json, Docker Desktop đã hiện Engine running. Maven Wrapper tự tải Maven.
Clone repository rồi mở terminal tại thư mục gốc chứa compose.yaml:

```powershell
git clone https://github.com/ductoan0111/Equipment-Maintenance-Warranty-Management-System.git
cd Equipment-Maintenance-Warranty-Management-System
# Chỉ làm lần đầu nếu chưa có .env:
if (-not (Test-Path .env)) { Copy-Item .env.example .env }
notepad .env
```

Trong `.env`, thay `POSTGRES_PASSWORD` bằng mật khẩu cục bộ riêng, giữ
`POSTGRES_PORT=5432` nếu cổng trống. Không đưa file này lên Git. `JWT_SECRET` có
thể để trống trong dev; khởi động lại backend khi đó cần đăng nhập lại.

```powershell
docker compose up -d --wait
docker compose ps
```

Named volume giữ dữ liệu PostgreSQL. Thay mật khẩu trong `.env` không tự thay
mật khẩu của database đã tạo trước đó. Không xóa volume khi cần giữ dữ liệu.

### 2. Khởi động backend và frontend

Terminal thứ nhất, từ thư mục gốc:

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File .\backend\Start-Dev.ps1
```

Đợi log `Started EquipmentMaintenanceApplication`. Terminal thứ hai:

```powershell
cd frontend
npm.cmd ci
npm.cmd run dev -- --host 127.0.0.1 --port 5173 --strictPort
```

| Địa chỉ | Mục đích |
| --- | --- |
| http://127.0.0.1:5173 | Web đăng nhập và danh mục |
| http://127.0.0.1:8080/swagger-ui.html | Swagger: xem và thử API |
| http://127.0.0.1:8080/v3/api-docs | OpenAPI JSON |
| http://127.0.0.1:8025 | Hộp thư thử đặt lại mật khẩu |

Swagger bật trong profile `dev`, mặc định tắt ngoài dev. API nghiệp vụ vẫn yêu
cầu JWT. Database rỗng được Flyway tạo bảng và dữ liệu mẫu; tài khoản legacy
`admin_demo` không có mật khẩu đăng nhập mặc định.

### 3. Chuẩn bị ba tài khoản thực hành trên máy mới

Trong Swagger, mở **POST /api/auth/register → Try it out**, tạo lần lượt ba
email `admin.demo@example.com`, `tech.demo@example.com`, `user.demo@example.com`.
Mỗi lần gửi JSON với `email`, `password` do bạn chọn (8–72 ký tự, tối đa 72 byte
UTF-8) và `fullName`. Không gửi `role`; đăng ký luôn tạo USER. Ví dụ cấu trúc:

```json
{
  "email": "admin.demo@example.com",
  "password": "THAY_BANG_MAT_KHAU_RIENG",
  "fullName": "Admin demo"
}
```

Email đã có thì dùng tài khoản hiện hữu hoặc đặt lại mật khẩu. Dùng quyền quản trị
cơ sở dữ liệu để cấp vai trò cho đúng các tài khoản thực hành đã tạo:

```powershell
docker compose exec postgres psql -U maintenance -d maintenance_dev
```

```sql
UPDATE maintenance.users SET role='ADMIN' WHERE email='admin.demo@example.com';
UPDATE maintenance.users SET role='TECH' WHERE email='tech.demo@example.com';
UPDATE maintenance.rooms
SET manager_id=(SELECT id FROM maintenance.users WHERE email='tech.demo@example.com')
WHERE code='LAB-A' AND EXISTS
(SELECT 1 FROM maintenance.users WHERE email='tech.demo@example.com' AND role='TECH');
SELECT email,role FROM maintenance.users
WHERE email IN ('admin.demo@example.com','tech.demo@example.com','user.demo@example.com');
```

Ba câu UPDATE phải báo `UPDATE 1`; SELECT phải có đủ ba vai trò. Gõ `\q` để thoát.
Máy đang dùng đã có tài khoản buổi 17 thì có thể dùng tiếp, không cần đăng ký lại.

### 4. Đăng nhập và kiểm tra quyền

Trên web, đăng nhập USER để xem danh mục/bảo hành; ADMIN hoặc TECH có menu
**Chỉnh sửa thiết bị**. TECH chỉ lưu được thiết bị thuộc LAB-A được giao.
Trên Swagger, gọi **POST /api/auth/login**, sao chép `accessToken` vào nút
**Authorize** (chỉ dán token, không thêm chữ Bearer). Logout trong hộp Authorize
trước khi đổi vai trò. Token có hạn 15 phút; web lưu trong bộ nhớ nên F5 cần đăng nhập lại.

Import `docs/postman/Session20.postman_collection.json` vào Postman. Trong
Variables điền ba cặp email/password đã chuẩn bị, giữ `managedRoom=LAB-A`,
`outsideRoom=LAB-B`, `baseUrl=http://127.0.0.1:8080`. Run toàn bộ 01–19 theo thứ tự.
Bộ demo tạo một thiết bị riêng, cập nhật và tra bảo hành, rồi xóa mềm ở cuối.
Kỳ vọng **19 request, 23 assertion đạt**. 401/403/404 trong các request từ chối
là kết quả đúng theo tên kiểm tra. Không export biến chứa mật khẩu/token lên Git.

### 5. Kiểm thử tự động và xử lý lỗi

```powershell
cd backend
.\mvnw.cmd package
cd ..
# Cài công cụ chạy collection lần đầu vào thư mục tạm:
npm.cmd install --prefix "$env:TEMP/equipment-newman" --no-audit --no-fund newman@6.2.1
powershell -NoProfile -ExecutionPolicy Bypass -File .\backend\Test-Session20.ps1 -NewmanPath "$env:TEMP/equipment-newman/node_modules/.bin/newman.cmd"
```

Script tạo database và ba tài khoản thử riêng; không cần tài khoản demo thật.
Tự dọn database, backend thử và file biến chứa thông tin đăng nhập khi xong.
Dùng cổng 18090; kết quả OpenAPI nằm ở `backend/target/session20-check/openapi.json`.

- PowerShell chặn script: dùng câu lệnh `powershell -ExecutionPolicy Bypass -File ...`
  như trên; không cần đổi chính sách toàn máy.
- `no configuration file provided`: quay về thư mục chứa compose.yaml.
- Không kết nối database: kiểm tra Docker Engine, `docker compose ps`, mật khẩu/cổng `.env`.
- Cổng 8080/5173 đang dùng: kiểm tra ứng dụng đã chạy trước đó; không mở thêm bản trùng.
- 401: đăng nhập lại, lấy token mới; 403: kiểm tra vai trò và phòng được giao.
- 409 khi sửa: GET lại thiết bị lấy `version` mới rồi gửi PUT; không ghi đè mù.
- Quên mật khẩu: dùng liên kết trên web và xem Mailpit; không có thư đến Gmail thật.

Để dừng: Ctrl+C tại terminal frontend/backend, sau đó `docker compose stop`.
Không dùng `docker compose down -v` nếu muốn giữ dữ liệu.

[Demo và nghiệm thu buổi 20](docs/Buoi_20_Tai_lieu_API_va_moc_thang_1.md) ·
[Backlog mốc tháng 1](docs/Backlog_Thang_1.md).

## Nhật ký các buổi trước

Các nội dung dưới đây ghi lại từng mốc lịch sử; hướng dẫn hiện hành nằm ở phần
Bắt đầu nhanh bên trên (các API danh mục hiện đã yêu cầu đăng nhập).


## Cấu trúc

- `frontend/` dành cho giao diện.
- `backend/` chứa dự án Maven và Maven Wrapper.
- `docs/` chứa báo cáo, hướng dẫn thực hành và các collection Postman.

## Môi trường buổi 3

Kiểm tra ngày 08/12/2026.

| Công cụ | Phiên bản / lựa chọn | Kết quả |
| --- | --- | --- |
| Git | 2.52.0.windows.1 | Lệnh kiểm tra chạy thành công |
| Node.js | 24.12.0 | Lệnh kiểm tra chạy thành công |
| npm | 11.6.2 | Lệnh kiểm tra chạy thành công |
| JDK | Microsoft OpenJDK 21.0.13.1 | java và javac chạy thành công, đã cấu hình JAVA_HOME và PATH |
| Maven | 3.9.11 | Maven Wrapper chạy thành công, validate trả BUILD SUCCESS |
| Maven Wrapper | 3.3.4, only-script | Đã tải script chính thức từ Maven Central |
| Docker Desktop | 4.102.0 | Đã cài thành công |
| Docker CLI / Compose | 29.10.1 / 5.8.1 | Các lệnh kiểm tra phiên bản chạy thành công |
| WSL | 3.0.5.0 | Đã cài thành công, wsl --version trả kết quả |

JDK 21 và Maven 3.9.11 đã chạy được cùng nhau qua Maven Wrapper. Phiên bản framework frontend và backend sẽ được chốt khi khởi tạo ứng dụng.

## Kiểm tra môi trường

Mở PowerShell mới sau khi cài công cụ. JAVA_HOME đã trỏ tới JDK 21.

```powershell
git --version
java -version
javac -version
node -v
npm.cmd -v
docker compose version
docker info
cd backend
.\mvnw.cmd -v
.\mvnw.cmd validate
```

Lần chạy Maven Wrapper đầu tiên cần Internet để tải Maven 3.9.11.

## Kiểm tra Docker sau buổi 3

Ngày 08/12/2026 đã chạy container `hello-world` thành công. Mỗi lần thực hành cơ sở dữ liệu, mở Docker Desktop và chờ Engine running trước khi chạy Docker Compose.

## Bài thực hành buổi 4 — Java căn bản

Mã nguồn ở `backend/src/main/java/vn/maintenance/`.

- `Asset.java` lưu mã, tên thiết bị và ngày hết hạn bảo hành. Hàm `checkWarranty(receivedDate)` nhận ngày nhận phiếu để xác định tình trạng bảo hành.
- `WarrantyStatus.java` gồm ACTIVE (còn hạn), EXPIRED (hết hạn), UNKNOWN (chưa có thông tin).
- `TicketStatus.java` đề xuất các trạng thái NEW (mới), IN_PROGRESS (đang thực hiện), UNDER_WARRANTY (đang bảo hành), PENDING_CONFIRMATION (chờ xác nhận), CLOSED (đã đóng), dựa trên quy trình buổi 2.
- `Session4Demo.java` dùng List, LocalDate và record để lưu ví dụ cùng kết quả kỳ vọng. Chương trình báo lỗi nếu kết quả khác kỳ vọng.

Quy tắc của bài tập dùng ngày hết hạn. Ngày nhận phiếu bằng ngày hết hạn vẫn còn bảo hành. Thiếu ngày hết hạn trả UNKNOWN. Thiếu ngày nhận phiếu gây lỗi với thông báo rõ ràng. Ngày nhận phiếu được truyền vào, giúp kiểm tra phiếu cũ.

| Thiết bị | Ngày nhận phiếu | Ngày hết hạn | Kỳ vọng |
| --- | --- | --- | --- |
| PC-001 | 2026-12-08 | 2026-12-09 | ACTIVE |
| PC-002 | 2026-12-08 | 2026-12-07 | EXPIRED |
| PC-003 | 2026-12-08 | 2026-12-08 | ACTIVE |
| PC-004 | 2026-12-08 | Thiếu | UNKNOWN |
| PC-005 | 2025-12-30 | 2025-12-31 | ACTIVE |

Hai ví dụ bổ sung kiểm tra ngày nhận phiếu bị thiếu, với thiết bị có và thiếu ngày hết hạn. Tổng cộng có 7 lần kiểm tra.

Mở terminal tại thư mục gốc và chạy từng lệnh. Chỉ chạy lệnh Java sau khi Maven báo BUILD SUCCESS.

```powershell
cd backend
.\mvnw.cmd compile
java -cp target/classes vn.maintenance.Session4Demo
```

Kết quả cuối mong đợi là `PASS: 7/7 warranty checks.` Trong VS Code, mở thư mục backend và chạy hàm main trong Session4Demo.java sau khi cài Extension Pack for Java.

## Bài thực hành buổi 5 — Vue và TypeScript

Frontend được khởi tạo bằng create-vue, bật TypeScript. Trang danh sách máy dùng ref, props, v-for, v-model và computed để tìm mã, lọc phòng và trạng thái. Bộ dữ liệu mẫu có 6 máy. Gõ PC-012 với các bộ lọc mặc định sẽ chỉ còn máy PC-012.

Tại thư mục frontend, chạy `npm.cmd install` rồi `npm.cmd run dev` để mở giao diện. Chạy `npm.cmd run type-check` và `npm.cmd run build` để kiểm tra kiểu và tạo bản build. Xem frontend/README.md để đối chiếu các tình huống kiểm tra.

## Bài thực hành buổi 6 — PostgreSQL và SQL

PostgreSQL 17 chạy bằng `compose.yaml`, database `maintenance_dev`, tài khoản `maintenance`.
Dữ liệu bài tập nằm trong schema `practice`, tách khỏi các bảng ứng dụng sẽ thiết kế ở buổi 7–8.
Named volume `postgres_data` giữ dữ liệu. Cổng chỉ mở trên máy này (`127.0.0.1:5432`).

### Khởi động

Mở Docker Desktop, chờ Engine running. Mở Terminal tại thư mục gốc dự án.
Máy hiện tại đã có `.env`. Khi tải dự án sang máy khác, sao chép `.env.example` thành `.env`
và thay `POSTGRES_PASSWORD` bằng mật khẩu riêng trước khi chạy. `.env` không được đưa lên Git.

```powershell
docker compose up -d --wait
docker compose ps
docker compose exec postgres psql -U maintenance -d maintenance_dev
```

Sau khi hiện `maintenance_dev=#`, nhập SQL, kết thúc mỗi câu bằng dấu `;`:

```sql
SELECT * FROM practice.assets ORDER BY code;
```

Gõ `\q` để thoát psql. Dùng lệnh sau để chạy toàn bộ bài tập SELECT, WHERE, JOIN, GROUP BY, HAVING:

```powershell
docker compose exec -T postgres psql -U maintenance -d maintenance_dev -v ON_ERROR_STOP=1 -f /exercises/session6.sql
docker compose exec -T postgres psql -U maintenance -d maintenance_dev -v ON_ERROR_STOP=1 -f /exercises/verify-session6.sql
```

Kết quả ban đầu: 6 thiết bị, PC-012 ở LAB-A. Số thiết bị LAB-A/B/C/D lần lượt 3/2/1/0.
Dùng `LEFT JOIN` và `COUNT(a.id)` để phòng trống vẫn có số lượng 0; `COUNT(*)` sẽ đếm cả dòng phòng trống.
ACTIVE = hoạt động, REPORTED = báo hỏng, MAINTENANCE = đang bảo trì.

### Kiểm tra dữ liệu sau khi khởi động lại

```powershell
docker compose restart postgres
docker compose up -d --wait
docker compose exec -T postgres psql -U maintenance -d maintenance_dev -v ON_ERROR_STOP=1 -f /exercises/verify-session6.sql
```

Kết quả kiểm tra phải vẫn PASS. Khi xong, chạy `docker compose stop` để dừng và giữ dữ liệu.

Đã kiểm tra thực tế ngày 09/12/2026: container Healthy, các truy vấn trả đúng 6 thiết bị
và số lượng phòng 3/2/1/0. Sau restart, bộ kiểm tra vẫn PASS; một bản ghi thử được thêm
sau khởi tạo cũng còn nguyên (bảng kiểm tra tạm đã được dọn).

`docker compose down` cũng giữ named volume; **không thêm `-v` nếu muốn giữ dữ liệu**.
Script `database/init/01-session6.sql` chỉ tự chạy khi volume chưa có database.
Thay đổi file init không tự cập nhật database đã có. Buổi 8 sẽ dùng migration.
Frontend hiện vẫn dùng dữ liệu mẫu; kết nối Vue → API → database thuộc buổi 10.

Nếu cổng 5432 bận, đổi `POSTGRES_PORT` trong `.env` sang 5433 rồi chạy lại `docker compose up -d --wait`.
Nếu dùng pgAdmin/DBeaver: host `localhost`, port theo `.env`, database `maintenance_dev`, user `maintenance`, mật khẩu trong `.env`.

## Bài thực hành buổi 7 — ERD và thiết kế bảng

- [ERD, từ điển dữ liệu và quy tắc nghiệp vụ](docs/Thiet_ke_du_lieu_buoi_7.md).
- `database/design/session7.sql`: thiết kế 4 bảng users, rooms, assets, tickets với UUID, UNIQUE, NOT NULL, CHECK và FK.
- `database/design/verify-session7.sql`: kiểm tra quan hệ một phòng → nhiều máy → nhiều phiếu và các ràng buộc.

Mở tài liệu ERD trên GitHub để xem sơ đồ Mermaid. Đây là bản thiết kế cho các buổi sau, chưa phải migration ứng dụng.
Chạy kiểm tra bằng PowerShell tại thư mục gốc, khi PostgreSQL đang hoạt động:

```powershell
.\database\design\Test-Session7.ps1
```

Script tạo schema tạm trong một giao dịch, chạy kiểm tra rồi ROLLBACK. Không sửa các bảng hay dữ liệu `practice` của buổi 6.
Kết quả mong đợi: `PASS: relationship traversal...valid closure` và `ROLLBACK`.

## Bài thực hành buổi 8 — Spring Boot và Flyway

Backend được cấu hình từ Spring Initializr với Spring Boot 4.2.0, Java 21,
Spring Web MVC, Validation, Data JPA, PostgreSQL và Flyway. Giữ nguyên bài Java buổi 4.

### Chạy backend

Mở Docker Desktop rồi chạy tại thư mục gốc:

```powershell
docker compose up -d --wait
.\backend\Start-Dev.ps1
```

Script đọc mật khẩu từ `.env` ở thư mục gốc và bật profile `dev`.
Nếu PowerShell báo `running scripts is disabled`, chỉ cho phép script trong phiên Terminal hiện tại rồi chạy lại:

```powershell
Set-ExecutionPolicy -Scope Process -ExecutionPolicy Bypass
.\backend\Start-Dev.ps1
```

Thiết lập này hết hiệu lực khi đóng Terminal, không thay đổi chính sách lâu dài của máy.
Khi thấy `Started EquipmentMaintenanceApplication`, backend đã chạy ở `http://127.0.0.1:8080`.
Ở mốc buổi 8 chưa có API danh sách; từ buổi 9, truy cập `/api/assets` để xem JSON.
Trang `/` vẫn chưa có giao diện. Nhấn Ctrl+C trong terminal để dừng backend.

### Migration và dữ liệu

- `backend/src/main/resources/db/migration/V1__create_users_rooms_assets.sql`: tạo users trước rooms (do manager_id), sau đó assets và chỉ mục.
- `backend/src/main/resources/db/dev/V2__seed_dev.sql`: tạo 1 ADMIN mẫu, 4 phòng, 6 máy gồm PC-012 ở LAB-A. Chỉ được tìm thấy khi bật profile dev.
- Các bảng nằm trong schema `maintenance` của database `maintenance_dev`. Schema `practice` buổi 6 giữ nguyên.
- Flyway lưu phiên bản/checksum trong `maintenance.flyway_schema_history`; không sửa migration đã áp dụng. Thay đổi cấu trúc tiếp theo dùng migration phiên bản mới.
- Hibernate dùng `ddl-auto=validate`, không tạo/xóa bảng thay Flyway. Buổi 8 chưa có JPA entity; việc đối chiếu entity sẽ thực hiện ở buổi 9.
- Không bật dev trên database triển khai thật. Dùng database riêng cho mỗi môi trường; không đổi một database đã seed dev thành production.
- JVM dùng UTC trước khi mở JDBC để tránh lỗi tên múi giờ Asia/Saigon trên máy hiện tại. Khi làm giao diện sẽ chuyển thời gian hiển thị sang giờ Việt Nam.

Để chạy từ IDE hoặc bằng `java -jar`, cấu hình biến môi trường `DB_PASSWORD`, tùy chọn `DB_URL`, `DB_USER`, `SERVER_PORT`; bật `SPRING_PROFILES_ACTIVE=dev` khi cần dữ liệu mẫu. Không đưa mật khẩu thật vào Git.

Trong psql, kiểm tra dữ liệu ứng dụng:

```sql
SELECT version, description, success FROM maintenance.flyway_schema_history ORDER BY installed_rank;
SELECT a.id, a.code, r.code AS room
FROM maintenance.assets a JOIN maintenance.rooms r ON r.id = a.room_id
WHERE a.code = 'PC-012';
```

Build và kiểm tra khởi động lại:

```powershell
cd backend
.\mvnw.cmd package
.\Test-Session8.ps1
```

Script chạy JAR hai lần ở cổng 18080, kiểm tra V1/V2, PC-012 và so sánh dữ liệu thiết bị trước/sau restart; sau kiểm tra tự dừng các tiến trình Java do script tạo. Log nằm trong `backend/target/session8-check` (không đưa lên Git).
Đã kiểm tra ngày 09/12/2026: build thành công; lần đầu áp dụng V1/V2; lần hai không chạy lại migration; dữ liệu thiết bị không đổi. Frontend vẫn dùng dữ liệu mẫu của buổi 5.

## Bài thực hành buổi 9 — API đọc thiết bị

`GET http://127.0.0.1:8080/api/assets` đọc dữ liệu thật từ schema `maintenance` và trả JSON:

```json
{
  "items": [
    {
      "id": "30000000-0000-0000-0000-000000000012",
      "code": "PC-012",
      "name": "Máy tính Dell OptiPlex",
      "roomCode": "LAB-A",
      "roomName": "Phòng máy A",
      "status": "REPORTED",
      "warrantyEndDate": null
    }
  ]
}
```

Ví dụ trên rút gọn một máy; dữ liệu dev ban đầu có 6 máy, sắp theo mã tăng dần.
Nếu không có thiết bị, API trả HTTP 200 với `{"items":[]}`. Chưa phân trang/lọc phía server ở buổi này.
Trạng thái dùng ACTIVE/REPORTED/MAINTENANCE; frontend sẽ ánh xạ nhãn tiếng Việt khi kết nối ở buổi 10.

Mã nguồn trong `backend/src/main/java/vn/maintenance/asset/`:

- `AssetEntity`, `RoomEntity`: ánh xạ bảng, kiểm tra cấu trúc bằng Hibernate validate khi khởi động.
- `AssetRepository`: JOIN FETCH phòng trong cùng truy vấn, tránh truy vấn thêm cho từng máy.
- `AssetService`: giao dịch chỉ đọc, chuyển entity thành DTO.
- `AssetResponse`, `AssetListResponse`: định dạng dữ liệu trả về, không xuất trực tiếp entity.
- `AssetController`: tiếp nhận GET /api/assets.

Bài Java `vn.maintenance.Asset` của buổi 4 được giữ riêng, không phải JPA entity.

Chạy `docker compose up -d --wait` và `.\backend\Start-Dev.ps1` tại thư mục gốc như buổi 8.
Nếu backend cũ đang chạy, Ctrl+C rồi khởi động lại để nạp code buổi 9.
Mở URL trên trong trình duyệt hoặc import `docs/postman/Session9.postman_collection.json` vào Postman:
chọn Import → chọn file → mở request GET danh sách → Send. `baseUrl` mặc định là `http://127.0.0.1:8080`.
Collection có kiểm tra HTTP 200, items là mảng và PC-012 ở LAB-A theo dữ liệu dev.

Đối chiếu trong psql:

```sql
SELECT a.code, a.name, r.code AS room_code, r.name AS room_name
FROM maintenance.assets a JOIN maintenance.rooms r ON r.id=a.room_id
WHERE a.code='PC-012';
```

Kiểm tra tự động HTTP và SQL (chỉ đọc dữ liệu):

```powershell
cd backend
.\mvnw.cmd package
.\Test-Session9.ps1
```

Script tự chạy JAR mới ở cổng 18080, đối chiếu từng trường API với SQL, kiểm tra PC-012 và tự dừng tiến trình kiểm tra.
Đáp ứng mẫu và log được lưu ở `backend/target/session9-check`, không đưa lên Git.
Chưa kết nối frontend hoặc bổ sung đăng nhập ở buổi này; backend vẫn chỉ lắng nghe trên máy cục bộ.

## Bài thực hành buổi 10 — Kết nối Vue, API và PostgreSQL

Frontend đã bỏ danh sách mẫu viết trong App.vue và dùng `fetch('/api/assets')`.
Vite proxy `/api` tới backend `http://127.0.0.1:8080`; trạng thái và mã phòng từ DTO được ánh xạ sang giao diện.

Terminal 1 tại thư mục gốc:

```powershell
docker compose up -d --wait
.\backend\Start-Dev.ps1
```

Terminal 2:

```powershell
cd frontend
npm.cmd run dev
```

Mở địa chỉ Local mà Vite in ra (thường http://localhost:5173). Giữ cả hai terminal chạy.
Nếu PowerShell chặn script, áp dụng hướng dẫn Scope Process của buổi 8. Nếu Vite báo đã có tiến trình, dùng URL đang chạy hoặc Ctrl+C tại terminal cũ trước khi chạy lại.

Trang có Đang tải, Chưa có thiết bị, lỗi kèm Thử lại và nút Tải lại. Bộ lọc không khớp có thông báo riêng.
Để kiểm tra kết nối ba tầng, đổi tên máy trong `maintenance.assets` rồi tải lại trang, kiểm tra tên mới và khôi phục tên gốc.
Không dùng schema `practice` khi đối chiếu API. Tắt backend rồi Tải lại để xem lỗi; bật lại backend và bấm Thử lại.
Trong kiểm thử tự động có thể đặt biến môi trường `API_PROXY_TARGET` trước khi chạy Vite để trỏ tới backend kiểm tra riêng; mặc định vẫn là cổng 8080.

Đã kiểm tra ngày 09/12/2026: type-check và build đạt; trình duyệt hiển thị 6 thiết bị từ API thật;
tìm PC-012 có khoảng trắng vẫn đúng; bộ lọc kết hợp và Đặt lại hoạt động.
Đổi tên PC-012 trong PostgreSQL đã hiển thị trên giao diện sau tải lại, sau đó khôi phục tên gốc.
Phản hồi rỗng và chậm được mô phỏng để kiểm tra giao diện; backend kiểm tra riêng được dừng thật
để kiểm tra lỗi và khởi động lại để xác nhận Thử lại phục hồi danh sách.

## Bài thực hành buổi 11 — API tạo, sửa và xóa mềm thiết bị

Đã bổ sung POST `/api/assets`, GET/PUT/DELETE `/api/assets/{id}`; DTO đầu vào
kiểm tra trường bắt buộc, phòng tồn tại và mã trùng (409). Migration V3 thêm
`deleted_at`; thiết bị xóa mềm bị ẩn khỏi danh sách, nhưng bản ghi và mã vẫn được giữ.

Hướng dẫn body JSON, mã lỗi, SQL đối chiếu và chạy kiểm thử:
[Buổi 11 — CRUD thiết bị](docs/Buoi_11_CRUD_thiet_bi.md).
Import [Postman buổi 11](docs/postman/Session11.postman_collection.json) để thực hành.
Sau khi gọi API, bấm **Tải lại** ở frontend để thấy danh sách mới.

```powershell
cd backend
.\mvnw.cmd package
powershell -NoProfile -ExecutionPolicy Bypass -File .\Test-Session11.ps1
```

Đã đạt 24 kiểm tra HTTP/SQL trên database PostgreSQL riêng ngày 10/12/2026.

## Bài thực hành buổi 12 — Danh sách, bộ lọc và phân trang

`GET /api/assets` hỗ trợ `code`, `room`, `status`, `page`, `size`, `sort`.
Phản hồi giữ `items` và thêm `page`, `size`, `totalElements`, `totalPages`.
Frontend dùng 5 dòng/trang mặc định; nút chuyển trang, bộ lọc và sắp xếp được đồng bộ
với URL. Đổi điều kiện sẽ về trang đầu; F5 giữ bộ lọc.

- [Hướng dẫn buổi 12 và SQL đối chiếu](docs/Buoi_12_Danh_sach_va_bo_loc.md)
- [Postman buổi 12](docs/postman/Session12.postman_collection.json)
- Kiểm thử: build backend rồi chạy `powershell -ExecutionPolicy Bypass -File .\backend\Test-Session12.ps1` từ thư mục gốc.

API mặc định tối đa 20 dòng mỗi trang. Khi đọc toàn bộ danh sách bằng chương trình,
cần duyệt các trang dựa vào `totalPages`, không coi `items` của một trang là toàn bộ database.

## Bài thực hành buổi 13 — Hồ sơ bảo hành

Mỗi dòng thiết bị có nút **Hồ sơ bảo hành** để xem và lưu nhà cung cấp, số phiếu,
ngày hết hạn. Đúng ngày hết hạn vẫn còn hiệu lực theo giờ Việt Nam; thiếu ngày/hồ sơ
hiện **Chưa có thông tin**. PC-012 có hồ sơ minh họa nếu trước đó chưa có hồ sơ.

V4 chuyển ngày từ `assets.warranty_end_date` sang `warranties.end_date` và bỏ cột cũ;
API thiết bị vẫn giữ trường `warrantyEndDate`. V5 chỉ bổ sung hồ sơ mẫu trong profile dev.
Các SQL cũ đọc trực tiếp cột ngày ở assets cần đổi sang LEFT JOIN warranties.

- [Hướng dẫn buổi 13, quy tắc ngày và SQL](docs/Buoi_13_Ho_so_bao_hanh.md)
- [Postman buổi 13](docs/postman/Session13.postman_collection.json)
- Kiểm thử: build backend rồi chạy `powershell -ExecutionPolicy Bypass -File .\backend\Test-Session13.ps1`.

## Bài thực hành buổi 14 — Biểu mẫu và xung đột cập nhật

Nút **Chỉnh sửa** mở biểu mẫu thiết bị, kiểm tra trường bắt buộc và giữ nội dung
khi lưu thất bại. Hai tab cùng sửa: bản cũ nhận 409 và có nút **Tải lại dữ liệu mới**.
V6 thêm `version`; PUT thiết bị phải gửi version từ GET, thành công nhận version mới.
JPA optimistic locking bảo vệ cả các yêu cầu đồng thời.

- [Hướng dẫn buổi 14 và SQL đối chiếu](docs/Buoi_14_Bieu_mau_va_xung_dot.md)
- [Postman buổi 14](docs/postman/Session14.postman_collection.json)
- Kiểm thử: build backend rồi chạy `powershell -ExecutionPolicy Bypass -File .\backend\Test-Session14.ps1`.

## Bài thực hành buổi 15 — Kiểm thử danh mục

Chạy unit test dịch vụ và integration CRUD/PostgreSQL bằng một lệnh:

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File .\backend\Test-Session15.ps1
```

Mở Docker Desktop trước. Bộ kiểm thử dùng database tạm, kiểm tra mã trùng,
xóa mềm và cập nhật bản cũ; tự dọn dữ liệu thử khi kết thúc.
Xem [hướng dẫn và demo CRUD](docs/Buoi_15_Kiem_thu_danh_muc.md),
[collection Postman](docs/postman/Session15.postman_collection.json).

## Bài thực hành buổi 16 — Tài khoản và xác thực

POST `/api/auth/register` tạo USER, POST `/api/auth/login` cấp JWT 15 phút,
GET `/api/auth/me` xác thực Bearer token. Email chuẩn hóa, mật khẩu băm BCrypt.
V7 giữ tài khoản và quan hệ dữ liệu cũ, không cấp mật khẩu mặc định cho admin_demo.
Dev không có JWT_SECRET sẽ sinh khóa mới mỗi lần chạy, cần đăng nhập lại sau restart.
Phân quyền danh mục và giao diện đăng nhập thuộc buổi 17–18.

- [Hướng dẫn và SQL buổi 16](docs/Buoi_16_Tai_khoan_va_xac_thuc.md)
- [Postman buổi 16](docs/postman/Session16.postman_collection.json)
- Build backend rồi chạy `powershell -ExecutionPolicy Bypass -File .\backend\Test-Session16.ps1`.

## Bài thực hành buổi 17 — Phân quyền theo tài nguyên

Danh mục yêu cầu JWT. USER đọc; ADMIN thêm/sửa/xóa; TECH sửa thiết bị và bảo hành
trong phòng phụ trách (`rooms.manager_id`), kiểm tra cả phòng đích khi chuyển máy.
Quyền được kiểm tra ở service, role/active đọc lại từ database mỗi request.
Web chưa có trang đăng nhập nên hiện thông báo cần token; buổi 18 sẽ tích hợp Vue.

- [Ma trận quyền, kiểm thử và cách chuẩn bị tài khoản](docs/Buoi_17_Phan_quyen.md)
- [Postman buổi 17](docs/postman/Session17.postman_collection.json)
- Build backend rồi chạy `powershell -ExecutionPolicy Bypass -File .\backend\Test-Session17.ps1`.

## Nguồn tham khảo công cụ

- Maven Wrapper https://maven.apache.org/tools/wrapper/
- JDK https://adoptium.net/installation
- Docker Desktop https://docs.docker.com/desktop/setup/install/windows-install/
- PostgreSQL Docker image và quy tắc khởi tạo dữ liệu https://hub.docker.com/_/postgres
- Spring Initializr https://start.spring.io/
- Spring Boot và khởi tạo database https://docs.spring.io/spring-boot/how-to/data-initialization.html

## Buổi 18 — Phiên đăng nhập Vue

Web đã có trang đăng nhập và đăng xuất. Token chỉ lưu trong bộ nhớ; tải lại trang
cần đăng nhập lại. `#/assets` dành cho các tài khoản đã đăng nhập; `#/manage`
dành cho ADMIN/TECH. Hết hạn hoặc 401 trở về đăng nhập, 403 hiển thị thiếu quyền.
Backend tiếp tục kiểm tra phạm vi phòng của TECH.

Hướng dẫn và kết quả kiểm thử: [Buổi 18](docs/Buoi_18_Phien_dang_nhap_Vue.md).

## Buổi 19 — Đặt lại mật khẩu

Trang đăng nhập có liên kết **Quên mật khẩu?**. Chạy `docker compose up -d --wait`
để mở PostgreSQL và Mailpit; xem thư thử tại http://127.0.0.1:8025.
Liên kết có hạn 15 phút, chỉ dùng một lần; mật khẩu cũ và JWT cũ bị từ chối sau
khi đặt lại thành công. Mật khẩu mẫu không bị thay đổi trong kiểm thử tự động.

Hướng dẫn, API và cách kiểm thử: [Buổi 19](docs/Buoi_19_Dat_lai_mat_khau.md).
