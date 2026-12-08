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

## Công việc còn lại của buổi 3

- Khởi động lại Windows để kích hoạt Virtual Machine Platform và Windows Subsystem for Linux đã được Docker bật.
- Mở Docker Desktop và kiểm tra Docker Engine bằng docker info sau khi khởi động lại.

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

## Nguồn tham khảo công cụ

- Maven Wrapper https://maven.apache.org/tools/wrapper/
- JDK https://adoptium.net/installation
- Docker Desktop https://docs.docker.com/desktop/setup/install/windows-install/
