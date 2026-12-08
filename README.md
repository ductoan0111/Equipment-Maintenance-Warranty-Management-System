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

## Nguồn công cụ

- Maven Wrapper https://maven.apache.org/tools/wrapper/
- JDK https://adoptium.net/installation
- Docker Desktop https://docs.docker.com/desktop/setup/install/windows-install/
