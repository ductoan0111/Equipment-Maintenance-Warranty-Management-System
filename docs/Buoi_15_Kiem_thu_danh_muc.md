# Buổi 15 — Kiểm thử danh mục

## Chạy toàn bộ bằng một lệnh

Mở Docker Desktop, đứng tại thư mục gốc dự án và chạy:

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File .\backend\Test-Session15.ps1
```

Lệnh kiểm tra PostgreSQL, build sạch backend, chạy JUnit rồi chạy integration
HTTP/SQL CRUD và xung đột. Lần đầu Maven có thể tải phụ thuộc. Không cần tắt
backend cổng 8080; các bộ integration dùng cổng 18081 và 18084.
Không chạy nhiều bản kiểm thử cùng lúc vì các bộ dùng cổng và đường dẫn log cố định.

## Phạm vi kiểm thử

- `AssetServiceTest`: 7 unit test, mock repository bằng Mockito; kiểm tra mã trùng,
  phòng không tồn tại, version thiếu/cũ, thiết bị không còn hoạt động, xóa mềm và phân trang sai.
- `WarrantyPolicyTest`: 3 unit test quy tắc ngày bảo hành hiện có.
- `Test-Session11.ps1`: 24 kiểm tra integration qua HTTP và PostgreSQL thật,
  gồm tạo, đọc, sửa, xóa mềm, mã trùng, trường bắt buộc, khóa ngoại và giữ lịch sử.
- `Test-Session14.ps1`: 15 kiểm tra version, bản cũ 409, cập nhật đồng thời,
  không ghi đè dữ liệu thắng, thay đổi bảo hành và thiết bị đã xóa.

Các integration test chạy ứng dụng Spring Boot đã đóng gói với Flyway và PostgreSQL,
không dùng database giả. Mỗi bộ tạo database tên ngẫu nhiên, tự dừng backend thử
và xóa database đó trong `finally`. Không sửa dữ liệu `maintenance_dev`.
Script trả lỗi nếu build hoặc bất kỳ bộ kiểm thử nào thất bại.

Kết quả ngày 12/12/2026: 10 unit test và 39 kiểm tra HTTP/SQL đều đạt.
JUnit XML nằm trong `backend/target/surefire-reports`; log backend thử nằm trong
`backend/target/session11-check` và `backend/target/session14-check`.

## Demo CRUD và collection

Import [Session15.postman_collection.json](postman/Session15.postman_collection.json).
Chọn collection rồi **Run**, chạy hai nhóm theo thứ tự, một lượt:

1. CRUD và xóa mềm: tạo thiết bị, thử mã trùng/thiếu phòng, sửa, đọc lại,
   xóa mềm, kiểm tra danh sách và thiết bị đã xóa trả 404.
2. Version: A lưu bản mới, B lưu bản cũ nhận 409, tải lại dữ liệu A,
   B lưu lại thành công, kiểm tra dữ liệu không hợp lệ, xóa mềm thiết bị thử.

`baseUrl` mặc định là `http://127.0.0.1:8080`. Backend phải đang chạy.
Collection tự tạo mã thử và lưu ID/version; không thay ID bằng thiết bị thật.
Các bản ghi thử được xóa mềm, nên vẫn còn trong database để giữ lịch sử.
Frontend hiện có danh sách và biểu mẫu sửa; demo tạo/xóa thực hiện qua Postman.

## Minh chứng để review

Ảnh trong `docs/evidence/session15` được chụp từ Chrome với backend thử riêng:
biểu mẫu xung đột hai tab và giao diện điện thoại khi lỗi máy chủ.
Ảnh dùng thiết bị thử T14-BROWSER; tên này thuộc kịch bản kiểm tra lại chức năng
buổi 14 trong buổi 15, không phải dữ liệu thiết bị thật.
