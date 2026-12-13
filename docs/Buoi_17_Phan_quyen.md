# Buổi 17 — Phân quyền theo tài nguyên

## Ma trận quyền

| Thao tác | Chưa đăng nhập | USER | TECH | ADMIN |
| --- | --- | --- | --- | --- |
| Đăng ký / đăng nhập | Có | Có | Có | Có |
| GET /api/auth/me | 401 | Chính mình | Chính mình | Chính mình |
| GET /api/assets, /api/assets/{id} | 401 | Có | Có | Có |
| GET /api/rooms | 401 | Có | Có | Có |
| GET /api/assets/{id}/warranty | 401 | Có | Có | Có |
| POST /api/assets | 401 | 403 | 403 | Có |
| PUT /api/assets/{id} | 401 | 403 | Phòng được giao | Có |
| PUT /api/assets/{id}/warranty | 401 | 403 | Phòng được giao | Có |
| DELETE /api/assets/{id} | 401 | 403 | 403 | Có |

Phạm vi TECH dùng quan hệ hiện có: `rooms.manager_id` bằng UUID tài khoản.
Danh mục là dữ liệu dùng chung nên các vai trò đã đăng nhập đều được đọc.
TECH chỉ sửa thiết bị/bảo hành thuộc phòng phụ trách. Khi chuyển thiết bị, cả
phòng nguồn và đích phải thuộc TECH đó. USER vẫn chỉ đọc dù là manager của phòng.
Chưa có phiếu giao kỹ thuật viên riêng; phạm vi này áp dụng cho các route danh mục hiện có.

## Cơ chế bảo vệ

SecurityFilterChain yêu cầu xác thực cho danh mục. `@EnableMethodSecurity` và
`@PreAuthorize` bảo vệ AssetService, kể cả khi được gọi từ một bean khác thay vì
controller. AssetAccess kiểm tra quyền phòng trước khi sửa dữ liệu. Chặn truy cập
trả 403 có thông báo JSON, không sửa SQL; thiếu hoặc sai token trả 401.

JWT vẫn được kiểm tra chữ ký, thời hạn và issuer. Mỗi request đọc lại role và
active từ database: hạ quyền hoặc khóa tài khoản có hiệu lực ở request tiếp theo,
không chờ JWT hết hạn. Không dùng role người dùng tự gửi trong body để quyết định quyền.

## Kiểm thử tự động

Mở Docker Desktop, chạy từ thư mục gốc:

```powershell
docker compose up -d --wait
cd backend
.\mvnw.cmd package
cd ..
powershell -NoProfile -ExecutionPolicy Bypass -File .\backend\Test-Session17.ps1
```

Script tạo database ngẫu nhiên, đăng ký và cấp vai trò cho tài khoản thử trong
database đó; không nâng quyền tài khoản thật. Kiểm tra tất cả route danh mục,
USER sửa bị 403 trong khi ADMIN thành công, TECH đổi UUID ngoài phạm vi,
chuyển phòng trái phép, thu hồi phòng phụ trách, hạ quyền và khóa tài khoản.
Database thử và backend cổng 18087 được tự dọn khi kết thúc.

Kết quả kiểm tra ngày 13/12/2026: 25 unit test, 17 kiểm tra quyền HTTP/SQL
và 101 kiểm tra hồi quy (buổi 11–14, 16) đều đạt. Frontend type-check/build đạt.
Backend thực tế trả 401 khi truy cập danh mục không có JWT.

Các bộ kiểm thử buổi 11–14 đã bổ sung token ADMIN tự tạo trong database tạm.
`Test-AuthHelper.ps1` từ chối bootstrap nếu tên database không đúng dạng test.
Buổi 9 kiểm tra database thật nên yêu cầu tài khoản có sẵn:

```powershell
$credential = Get-Credential -Message 'Nhập email và mật khẩu tài khoản thực hành'
.\backend\Test-Session9.ps1 -Credential $credential
```

## Chuẩn bị demo Postman thủ công

1. Dùng API đăng ký buổi 16 tạo ba tài khoản riêng bằng email/password do bạn chọn.
2. Ghi lại UUID trả về. Qua psql với quyền quản trị database, cấp vai trò cho
   đúng tài khoản và giao phòng thử. Dùng UUID thật thay các giá trị mẫu dưới đây.
   Không đổi role bằng API đăng ký vì API này luôn tạo USER.

```sql
-- Thay ADMIN_UUID và TECH_UUID bằng UUID vừa đăng ký trước khi chạy.
UPDATE maintenance.users SET role = 'ADMIN' WHERE id = 'ADMIN_UUID';
UPDATE maintenance.users SET role = 'TECH' WHERE id = 'TECH_UUID';
-- Chọn phòng thực hành muốn giao; thay LAB-A nếu cần.
UPDATE maintenance.rooms SET manager_id = 'TECH_UUID' WHERE code = 'LAB-A';
```

3. Import `docs/postman/Session17.postman_collection.json`. Điền adminEmail,
   adminPassword, techEmail, techPassword, userEmail, userPassword trong Variables.
   `managedRoom` là phòng đã giao TECH, `outsideRoom` là phòng không giao.
4. Run 01–15 theo thứ tự. Collection đăng nhập ba tài khoản, tạo thiết bị thử,
   kiểm tra quyền và xóa mềm thiết bị thử ở cuối. Không dùng ID thiết bị thật.

Không chia sẻ export chứa mật khẩu/token thật. Các collection buổi 9, 11–15
đã thêm `catalogToken`: điền token đăng nhập tương ứng; tạo/xóa cần ADMIN.

## Giao diện web ở mốc buổi 17

Web hiện chưa gửi token vì trang đăng nhập thuộc buổi 18. Khi mở danh mục sẽ thấy
thông báo API cần đăng nhập, thay vì lỗi kết nối chung. Đây là kết quả của việc
bảo vệ API; thử bằng Postman trước. Không mở lại API công khai để bỏ qua phân quyền.

Nguồn tham khảo: [Spring Security method security](https://docs.spring.io/spring-security/reference/servlet/authorization/method-security.html),
[JWT authentication converter](https://docs.spring.io/spring-security/reference/servlet/oauth2/resource-server/jwt.html).
