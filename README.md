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
| JDK | Chọn JDK 21 | Chưa cài thành công. Java hiện trỏ tới Oracle Java cũ và bị treo |
| Maven | Chọn 3.9.11 | Wrapper đã cấu hình, chưa chạy được do thiếu JDK hoạt động |
| Maven Wrapper | 3.3.4, only-script | Đã tải script chính thức từ Maven Central |
| Docker Desktop / Compose | Chưa xác định bản cài thực tế | Chưa cài thành công, lệnh docker chưa được nhận diện |

JDK 21 và Maven 3.9.11 là bộ phiên bản dự kiến cho backend. Khả năng chạy thực tế còn cần kiểm tra sau khi cài JDK. Phiên bản framework frontend và backend sẽ được chốt khi khởi tạo ứng dụng.

## Kiểm tra môi trường

Mở PowerShell mới sau khi cài công cụ và cấu hình JAVA_HOME trỏ tới JDK 21.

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

- Hoàn tất cài JDK 21. Đã thử tải Temurin và Microsoft OpenJDK, kết nối tải bị ngắt hoặc treo.
- Hoàn tất cài Docker Desktop. Winget đã nhận diện gói nhưng chưa hoàn tất tải.
- Kiểm tra Java, Maven Wrapper, Docker Compose và Docker Engine bằng các lệnh trên.
- Ghi phiên bản cài thực tế và kết quả kiểm tra vào README.

## Nguồn công cụ

- Maven Wrapper https://maven.apache.org/tools/wrapper/
- JDK https://adoptium.net/installation
- Docker Desktop https://docs.docker.com/desktop/setup/install/windows-install/
