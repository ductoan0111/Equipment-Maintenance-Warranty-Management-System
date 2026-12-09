# Hệ thống quản lý bảo trì và bảo hành thiết bị

## Cấu trúc

- `frontend/` dành cho giao diện.
- `backend/` chứa dự án Maven và Maven Wrapper.
- `docs/` chứa báo cáo buổi 1 và buổi 2 hiện có.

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

## Nguồn tham khảo công cụ

- Maven Wrapper https://maven.apache.org/tools/wrapper/
- JDK https://adoptium.net/installation
- Docker Desktop https://docs.docker.com/desktop/setup/install/windows-install/
- PostgreSQL Docker image và quy tắc khởi tạo dữ liệu https://hub.docker.com/_/postgres
