# Buổi 19 — Đặt lại mật khẩu

## Yêu cầu và kết quả

Theo sheet `60 buổi`, buổi 19: tạo mã đặt lại có hạn dùng, lưu bản băm, gửi liên
kết qua hộp thư thử, tạo form yêu cầu và xác nhận mật khẩu. Liên kết dùng một lần;
dùng lại/hết hạn bị từ chối, mật khẩu cũ không đăng nhập được.

Đã thực hiện hai API công khai:

| API POST | Nội dung JSON | Kết quả |
| --- | --- | --- |
| `/api/auth/password-reset/request` | `email` | 202, thông báo chung cho email tồn tại/không tồn tại |
| `/api/auth/password-reset/confirm` | `token`, `password` | 200 khi thành công; 400 nếu mã sai, đã dùng hoặc hết hạn |

Email không hợp lệ/mật khẩu không hợp lệ trả 400. Gửi thư không thành công trả
503 và giao dịch database được rollback. Token không được trả trong response API.

## Thực hành trên web

1. Mở Docker Desktop, tại thư mục dự án chạy `docker compose up -d --wait`.
   Compose gồm PostgreSQL và Mailpit. Hai cổng Mailpit chỉ bind trên máy cục bộ.
2. Chạy backend bằng `Start-Dev.ps1`, frontend bằng `npm.cmd run dev` trong
   thư mục frontend. Mở http://127.0.0.1:5173.
3. Chọn **Quên mật khẩu?**, nhập email tài khoản đã đăng ký rồi bấm **Gửi liên kết**.
4. Mở hộp thư thử http://127.0.0.1:8025, chọn đúng thư gửi đến email đó.
   Thư được giữ trong Mailpit, không gửi ra Gmail hoặc hộp thư thật.
5. Mở liên kết trong thư; nhập mật khẩu mới và nhập lại để xác nhận. Mật khẩu
   từ 8–72 ký tự, tối đa 72 byte UTF-8. Hai ô phải trùng nhau.
6. Thành công sẽ về trang đăng nhập. Mật khẩu mới đăng nhập được, mật khẩu cũ bị
   từ chối. JWT cũ cũng bị vô hiệu hóa ở lần gọi API tiếp theo.
7. Mở lại link cũ và gửi form: nhận thông báo link không hợp lệ/đã dùng/hết hạn.
   Link hết hạn sau 15 phút; yêu cầu mới sẽ thay thế link trước.

Nên dùng một tài khoản thực hành riêng. Đổi mật khẩu tài khoản mẫu sẽ làm mật khẩu
đã điền trong Postman không còn đúng; cập nhật Variables bằng mật khẩu mới.
Trong quá trình triển khai chỉ đổi mật khẩu tài khoản ở database thử, không đổi
mật khẩu ba tài khoản ADMIN/TECH/USER đã chuẩn bị cho người dùng.

## Cơ chế và tệp chính

- V8 tạo `maintenance.password_resets`: mỗi tài khoản có tối đa một mã đang lưu,
  gồm SHA-256 hash, thời điểm tạo và hết hạn; không lưu mã gốc.
- Mã ngẫu nhiên 32 byte từ SecureRandom, mã hóa base64url. Liên kết dùng fragment
  `#/reset-password?token=...`; mã được gửi tới API trong JSON khi xác nhận.
- PasswordResetService khóa dòng người dùng khi cấp/tiêu thụ mã. Kiểm tra hạn
  bằng thời gian database sau khi lấy khóa; xóa mã và đổi mật khẩu cùng giao dịch.
  Hai request xác nhận đồng thời chỉ có một request thành công.
- Mật khẩu mới vẫn băm BCrypt cost 12. V8 thêm `users.password_version`; JWT có
  claim `pv`. Đặt lại mật khẩu tăng phiên bản, backend từ chối JWT phiên bản cũ.
- PasswordReset.vue chứa hai form; App.vue giữ route đặt lại khi mở link trực tiếp.
  Thành công xóa mã khỏi URL hiện tại và làm sạch phiên trong tab.
- Mailpit dùng SMTP 1025 và giao diện 8025; cấu hình Spring Mail nằm trong profile dev.
  Môi trường khác cần cấu hình `spring.mail.*` và `app.password-reset.frontend-url`.
  Không dùng Mailpit làm hệ thống gửi thư thật.

Trước khi áp dụng V8 đã sao lưu database vào thư mục tạm của máy. Không đưa bản
sao lưu, mật khẩu, token hoặc thư thử vào Git. Phiên JWT từ buổi 18 chưa có claim
`pv` sẽ cần đăng nhập lại khi chạy backend mới.

## Kiểm thử ngày 14/12/2026

- Build backend đạt với 25 unit test hiện có. Frontend type-check/build đạt.
- 13 kiểm tra HTTP/SQL buổi 19 đạt: phản hồi chung, lưu hash, hạn dùng, mật khẩu
  không hợp lệ không tiêu thụ mã, mã giả, đổi mật khẩu, thu hồi JWT cũ, dùng lại,
  hết hạn, thay link mới, xác nhận đồng thời, tài khoản bị khóa và BCrypt.
- 9 kiểm tra trình duyệt với API/SMTP/PostgreSQL thật trong database tạm đạt:
  gửi yêu cầu, mở link trực tiếp, hai mật khẩu không khớp, thành công về đăng nhập,
  mật khẩu cũ bị từ chối, mật khẩu mới thành công, link dùng lại, thiếu mã,
  mobile và không có lỗi JavaScript.
- Hồi quy buổi 16: 15 kiểm tra đạt; buổi 17: 17 kiểm tra đạt; buổi 18: 17 kiểm tra
  trình duyệt đạt. Đã xem bố cục desktop và mobile.

```powershell
docker compose up -d --wait
cd backend
.\mvnw.cmd package
cd ..
powershell -NoProfile -ExecutionPolicy Bypass -File .\backend\Test-Session19.ps1
```

Script tạo database riêng, tự dọn database/backend thử và các thư do nó tạo.
Để chạy thêm trình duyệt, giữ frontend cổng 5173 hoạt động, cần Node và Playwright:

```powershell
# Nếu Playwright chưa ở node_modules, trỏ đến module có sẵn:
# $env:PLAYWRIGHT_MODULE = 'C:/duong-dan/node_modules/playwright'
powershell -NoProfile -ExecutionPolicy Bypass -File .\backend\Test-Session19.ps1 -Browser
```

Postman: import `docs/postman/Session19.postman_collection.json`. Điền thông tin
tài khoản thử, chạy request 01, lấy mã trong Mailpit rồi điền `resetToken` và chạy
02–06. Request 07 dùng mã thật đã hết hạn; script tự động kiểm tra hết hạn mà
không cần đợi 15 phút. Không export thông tin bí mật lên GitHub.

## Phạm vi còn lại

Đây là luồng thực hành cục bộ. Chưa thêm giới hạn tần suất/CAPTCHA, hàng đợi gửi
thư hoặc lịch dọn token hết hạn; chưa triển khai SMTP thật. Thông báo request giống
nhau cho email có/không có tài khoản, nhưng chưa chuẩn hóa thời gian phản hồi.

Tham khảo: [Spring Boot Mail](https://docs.spring.io/spring-boot/reference/io/email.html),
[Mailpit Docker](https://mailpit.axllent.org/docs/install/docker/),
[Mailpit API](https://mailpit.axllent.org/docs/api-v1/).
