# Buổi 20 — Tài liệu API và mốc tháng 1

## Yêu cầu

Theo sheet `60 buổi`: bổ sung Swagger/OpenAPI cho auth, thiết bị và bảo hành;
kiểm tra collection với ba tài khoản; demo đăng nhập → cập nhật → tra hồ sơ.
README cần đủ để người khác chạy danh mục và kiểm tra quyền, ghi việc còn lại vào backlog.

## Sản phẩm

- Swagger UI tại http://127.0.0.1:8080/swagger-ui.html và JSON tại `/v3/api-docs`.
  Có 13 thao tác, ba nhóm tài khoản/thiết bị và phòng/bảo hành, schema request và
  response, Bearer JWT, mô tả vai trò, version và mã HTTP.
- Dùng springdoc 3.2.0 cho Spring Boot 4.2. Swagger bật trong `dev`, tắt mặc định
  ngoài dev. Các đường dẫn tài liệu được phép truy cập nhưng API nghiệp vụ vẫn
  giữ xác thực/phân quyền. Swagger không lưu token sau khi tải lại trang.
- Collection `docs/postman/Session20.postman_collection.json`: 19 request,
  23 assertion; tạo thiết bị thử riêng và xóa mềm ở cuối.
- `backend/Test-Session20.ps1`: tạo database riêng, tài khoản ADMIN/TECH/USER,
  giao LAB-A cho TECH, kiểm tra tài liệu và chạy chính collection bằng Newman.
  Tự dọn backend/database/file biến bí mật sau khi kết thúc.
- README thêm hướng dẫn máy mới, `.env`, khởi động, chuẩn bị ba tài khoản, quyền,
  Swagger/Postman, lỗi thường gặp và dừng dịch vụ. Nhật ký cũ được ghi rõ là lịch sử.
- [Backlog tháng 1](Backlog_Thang_1.md) ghi các giới hạn và việc còn lại.

## Demo trực tiếp

1. Làm theo phần Bắt đầu nhanh ở README. Đăng nhập USER trên web để xem danh mục.
2. Trong Swagger, POST `/api/auth/login`, lấy `accessToken`, bấm Authorize và dán
   token thuần. Dùng GET `/api/assets` và GET `/api/assets/{id}/warranty` để xem dữ liệu.
3. Chạy collection buổi 20 với ba email/mật khẩu trong Variables. Collection tự
   đăng nhập cả ba vai trò, ADMIN tạo thiết bị, USER sửa bị 403, ADMIN/TECH sửa được
   trong phạm vi, TECH chuyển phòng khác bị 403, USER tra hồ sơ bảo hành và chi tiết.
4. Cuối lượt ADMIN xóa mềm, GET thiết bị đã xóa trả 404; không token trả 401.
   Các mã từ chối đó là kết quả kiểm thử mong đợi, không phải lỗi collection.
5. Có thể dừng sau bước tạo/sửa để dùng mã thiết bị thử lọc trên web, mở hồ sơ
   bảo hành. Sau demo chạy tiếp bước xóa mềm. Không dùng ID thiết bị thật để xóa thử.

## Chạy kiểm thử

```powershell
docker compose up -d --wait
cd backend
.\mvnw.cmd package
cd ..
npm.cmd install --prefix "$env:TEMP/equipment-newman" --no-audit --no-fund newman@6.2.1
powershell -NoProfile -ExecutionPolicy Bypass -File .\backend\Test-Session20.ps1 -NewmanPath "$env:TEMP/equipment-newman/node_modules/.bin/newman.cmd"
```

Không cần cung cấp tài khoản thật cho script. Cổng thử 18090 phải trống.
OpenAPI xuất sau kiểm tra ở `backend/target/session20-check/openapi.json` (không
đưa target vào Git). Không export mật khẩu/token từ Postman vào repository.

Việc chạy lại trên database trống kiểm tra đường khởi tạo và dữ liệu mẫu; README
đã được rà soát theo luồng máy mới, chưa có người độc lập xác nhận trên máy khác.

Tham khảo phiên bản và tích hợp: [springdoc OpenAPI](https://github.com/springdoc/springdoc-openapi).

## Kết quả nghiệm thu ngày 14/12/2026

- Maven package thành công, 25 unit test đạt.
- 10 kiểm tra tài liệu/HTTP/SQL đạt: đủ 13 thao tác, Bearer, phân biệt API công khai,
  mã 201/202/204, version/409, Swagger HTML, bảo vệ /me, xóa mềm dữ liệu demo,
  tất cả schema tham chiếu tồn tại và mô tả tiếng Việt UTF-8 đúng.
- Newman chạy chính collection: 19 request, 23 assertion, không lỗi; dùng ba tài
  khoản thử ADMIN/TECH/USER và database riêng được tạo mới.
- Chrome đã mở Swagger thực tế, hiển thị tiêu đề và hộp Authorize; schema ApiError
  tồn tại trên backend cổng 8080. Backend đã khởi động lại với bản cuối.
- Không có thay đổi nghiệp vụ frontend hoặc migration database trong buổi này.
