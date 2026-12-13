# Buổi 16 — Tài khoản và xác thực

## Kết quả

Đăng ký qua API luôn tạo USER, kể cả khi body gửi role ADMIN/TECH.
Email được cắt khoảng trắng hai đầu, chuyển chữ thường và kiểm tra duy nhất.
Mật khẩu giữ nguyên nội dung, băm BCrypt cost 12, không trả về trong API.
Đăng nhập đúng trả JWT HS256 có hạn 15 phút; sai mật khẩu hoặc tài khoản
không hoạt động trả 401. GET `/api/auth/me` yêu cầu Bearer JWT hợp lệ.

V7 bổ sung email/password_hash vào bảng users hiện có. Tài khoản mẫu admin_demo
vẫn giữ quan hệ với các phòng nhưng không được cấp mật khẩu mặc định và chưa
đăng nhập được. Vai trò có sẵn: ADMIN, TECH, USER. Đăng ký công khai không được
tự cấp quyền quản trị hoặc thay trạng thái active.

## Chạy và thử bằng Postman

Mở Docker Desktop, đứng tại thư mục dự án:

```powershell
docker compose up -d --wait
powershell -NoProfile -ExecutionPolicy Bypass -File .\backend\Start-Dev.ps1
```

Import `docs/postman/Session16.postman_collection.json`, chạy 01–08 theo thứ tự.
Collection tự tạo email/mật khẩu thử riêng. Các biến token và mật khẩu chỉ phục vụ
thử tại máy; không chia sẻ export đã chứa giá trị đó. Tài khoản thử được giữ trong
database khi chạy collection; script kiểm thử bên dưới dùng database tạm.

### Đăng ký

POST `http://127.0.0.1:8080/api/auth/register`, Body → raw → JSON:

```json
{
  "email": "student@example.com",
  "fullName": "Sinh viên thực tập",
  "password": "Your-local-password-123"
}
```

201 trả id, email, fullName và role USER. Email trùng trả 409; email sai,
tên trống hoặc mật khẩu không hợp lệ trả 400. Mật khẩu từ 8–72 ký tự, đồng thời
không vượt 72 byte UTF-8 do giới hạn BCrypt; không tự cắt mật khẩu dài.

### Đăng nhập

POST `/api/auth/login`, body gồm email và password đã đăng ký.
200 trả accessToken, tokenType Bearer, expiresIn 900 và thông tin người dùng.
Dùng token tại Authorization → Bearer Token khi gọi GET `/api/auth/me`.
Không có token, token sửa chữ ký hoặc hết hạn nhận 401. Decoder kiểm tra issuer
`equipment-maintenance`; có dung sai đồng hồ mặc định của Spring Security.

## Khóa ký và phạm vi buổi 16

Trong profile dev, nếu không đặt JWT_SECRET, ứng dụng sinh khóa ngẫu nhiên mỗi
lần khởi động. Token cũ không còn dùng được sau restart; cần đăng nhập lại.
Muốn giữ token qua restart, đặt JWT_SECRET là base64 của ít nhất 32 byte ngẫu nhiên
trong `.env` hoặc biến môi trường. Start-Dev.ps1 đọc giá trị này mà không in ra.
Ngoài dev, thiếu khóa hoặc khóa quá ngắn khiến ứng dụng từ chối khởi động.
Không lưu khóa thực vào Git hoặc dùng chuỗi ví dụ làm khóa.

Buổi 16 mới bảo vệ `/api/auth/me`. API danh mục vẫn hoạt động như trước;
phân quyền theo vai trò/tài nguyên là buổi 17, trang đăng nhập Vue là buổi 18.
Chưa có refresh token, đăng xuất thu hồi token hoặc giới hạn số lần đăng nhập.
Ứng dụng thử nghiệm chỉ lắng nghe localhost; chưa phải bản xác thực để triển khai công khai.

## Kiểm thử tự động

```powershell
cd backend
.\mvnw.cmd package
cd ..
powershell -NoProfile -ExecutionPolicy Bypass -File .\backend\Test-Session16.ps1
```

JUnit kiểm tra JWT hợp lệ/hết hạn/sai issuer, khóa bắt buộc ngoài dev, khóa dev
ngẫu nhiên và BCrypt có salt. Script HTTP/SQL tạo PostgreSQL riêng, kiểm tra
đăng ký không nâng quyền, chuẩn hóa/trùng email, mật khẩu băm, đăng nhập,
token giả, tài khoản ngừng hoạt động và các vai trò lưu trong DB. Tự dọn database
thử khi kết thúc, không thay đổi tài khoản thực hành hiện có.

SQL đối chiếu an toàn, không in mật khẩu hoặc toàn bộ hash:

```sql
SELECT id, email, full_name, role, active,
       password_hash IS NOT NULL AS has_password,
       left(password_hash, 4) AS hash_format
FROM maintenance.users
ORDER BY email NULLS LAST;
```

Tham khảo API: [Spring Security NimbusJwtEncoder](https://docs.spring.io/spring-security/reference/api/java/org/springframework/security/oauth2/jwt/NimbusJwtEncoder.html).
