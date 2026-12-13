# Buổi 18 — Phiên đăng nhập trên Vue

## Yêu cầu và kết quả

Theo dòng buổi 18 trong sheet `60 buổi`: tạo trang đăng nhập, mô-đun gửi Bearer
token, route theo vai trò; lưu token trong bộ nhớ, xử lý hết hạn và đăng xuất.

- `#/login`: nhập email/mật khẩu; báo lỗi khi thông tin không hợp lệ.
- `#/assets`: USER, TECH và ADMIN xem danh mục và hồ sơ bảo hành.
- `#/manage`: ADMIN và TECH mở chỉnh sửa thiết bị/bảo hành; USER truy cập trực
  tiếp nhận thông báo không đủ quyền.
- Backend buổi 17 vẫn quyết định quyền theo tài nguyên. TECH ngoài phòng phụ
  trách bị 403, kể cả khi nhìn thấy nút chỉnh sửa trên web.

## Cách chạy và thực hành

Giữ Docker và backend hoạt động. Từ thư mục frontend chạy `npm.cmd run dev`,
mở http://127.0.0.1:5173. Đăng nhập bằng tài khoản đã chuẩn bị ở buổi 17.
Không lưu thông tin mật khẩu hoặc token vào tài liệu/repository.

1. Đăng nhập USER: xem danh mục, bộ lọc và bảo hành; không có nút sửa.
2. Thử mở `#/manage` bằng USER: thấy thông báo thiếu quyền.
3. Đăng xuất rồi đăng nhập ADMIN: chọn **Chỉnh sửa thiết bị** trên thanh menu,
   mở thiết bị cần sửa. Có thể sửa thông tin và bảo hành theo nghiệp vụ hiện có.
4. Đăng nhập TECH: chỉ lưu thành công trong phòng được giao. Tài khoản thử
   buổi 17 được giao LAB-A; sửa thiết bị LAB-B trả thông báo thiếu quyền.
5. Đăng xuất: dữ liệu danh mục, biểu mẫu và tài khoản được gỡ khỏi màn hình;
   ô đăng nhập được làm sạch. Request cũ không khôi phục lại dữ liệu.
6. Tải lại trang: cần đăng nhập lại. Token chỉ tồn tại trong bộ nhớ của tab,
   không dùng localStorage, sessionStorage hoặc cookie để lưu token.
7. Token hết hạn theo `expiresIn` (backend hiện cấp 15 phút) hoặc API trả 401:
   tự về đăng nhập. API trả 403: thông báo thiếu quyền, giữ phiên hiện tại.

## Thành phần triển khai

- `frontend/src/auth/session.ts`: trạng thái phiên, đồng hồ hết hạn, đăng nhập,
  đăng xuất và `apiFetch` gắn Bearer token. Chặn kết quả từ phiên cũ.
- `frontend/src/App.vue`: trang đăng nhập, menu tài khoản và điều hướng hash
  theo vai trò. Dữ liệu của trang danh mục được tạo mới sau mỗi phiên.
- `frontend/src/CatalogPage.vue`: giữ bộ lọc, phân trang và các panel hiện có.
- AssetEditor, WarrantyPanel dùng chung mô-đun API; USER xem bảo hành dạng chỉ đọc.

Không thêm thư viện frontend mới, không thay đổi schema hoặc quyền backend.
Đăng xuất xóa phiên phía trình duyệt; JWT đã cấp không bị thu hồi ở server và
có hiệu lực đến hạn nếu được dùng ở nơi khác. Chưa có refresh token hoặc ghi nhớ
đăng nhập. Vai trò hiển thị lấy lúc đăng nhập; nếu quản trị đổi quyền, backend
áp dụng ngay và giao diện cập nhật vai trò sau khi đăng nhập lại.

## Kiểm thử ngày 13/12/2026

- `npm.cmd run build`: type-check và Vite build đạt.
- `frontend/tests/session18.mjs`: 17 kiểm tra trình duyệt đạt với API mô phỏng:
  đăng nhập sai/đúng, route USER bị chặn, Bearer trên mọi request, bảo hành chỉ
  đọc, ADMIN chỉnh sửa, 403, 401, hết hạn tự động, tải lại trang, đăng xuất,
  request đến trễ, mobile và không có lỗi JavaScript.
- Kiểm tra tích hợp với backend thật: cả ba tài khoản đăng nhập và tải danh mục;
  USER đọc bảo hành; TECH thử lưu PC-013 thuộc LAB-B nhận 403; ADMIN mở editor;
  giao diện mobile không tràn chiều ngang trang, không có lỗi JavaScript.
- Đã xem ảnh desktop và mobile. Bảng nhiều cột cuộn ngang trong khung.

Chạy lại bộ trình duyệt khi frontend đang hoạt động (cần môi trường có Playwright):

```powershell
# Nếu Playwright không nằm trong node_modules, chỉ định đường dẫn module đã cài:
# $env:PLAYWRIGHT_MODULE = 'C:/duong-dan/node_modules/playwright'
# $env:CHROME_PATH = 'C:/Program Files/Google/Chrome/Application/chrome.exe'
node frontend/tests/session18.mjs
```

Bộ mô phỏng dùng context trình duyệt riêng, không tạo hoặc sửa tài khoản/dữ liệu
thật. Có thể đặt `FRONTEND_URL` nếu dùng cổng khác.
