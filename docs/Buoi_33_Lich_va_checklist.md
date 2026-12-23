# Buổi 33 — Lịch và checklist trên Vue

## Yêu cầu và phần đã triển khai

Theo kế hoạch Excel: lịch hoặc danh sách theo tuần, lọc kỹ thuật viên, tick từng mục; chặn hoàn tất nếu còn mục bắt buộc. TECH thao tác trên web, tải lại vẫn giữ kết quả và API phải từ chối hoàn tất thiếu mục.

- Trang **Lịch bảo trì** (`#/maintenance`) dành cho ADMIN/TECH. Danh sách theo 7 ngày kể từ ngày chọn, có tuần trước/sau, bộ lọc kỹ thuật viên và phân trang 10 phiếu.
- ADMIN xem mọi phiếu; TECH chỉ xem và thao tác phiếu được giao, kể cả khi tự sửa tham số bộ lọc.
- Tick hoặc bỏ tick được lưu ngay qua API; phiếu chuyển từ PENDING sang IN_PROGRESS. Ghi người thực hiện và thời điểm tick; bỏ tick xóa hai trường này.
- Chỉ hoàn tất khi mọi mục bắt buộc đã tick. Mục tùy chọn có thể bỏ qua. Hoàn tất ghi thời điểm, chuyển COMPLETED và khóa sửa checklist.
- Mỗi thao tác gửi `version`. Phiên bản cũ trả 409, yêu cầu tải lại phiếu. Transaction và khóa hàng phiếu ngăn hoàn tất đồng thời với bỏ tick tạo dữ liệu sai.
- Sử dụng bảng snapshot của buổi 32; không thay đổi checklist mẫu và không cần migration mới.

## Thao tác trên web

1. Mở ứng dụng, đăng nhập TECH đã được giao kế hoạch buổi 31/32.
2. Chọn **Lịch bảo trì**, chọn ngày đầu tuần có lịch và nhấn **Xem lịch**. ADMIN có thể lọc từng kỹ thuật viên.
3. Nhấn **Mở checklist** ở phiếu cần làm. Tick từng mục và chờ thông báo **Đã lưu checklist**.
4. Khi còn mục bắt buộc chưa tick, nút **Hoàn tất bảo trì** bị khóa. Tick đủ rồi nhấn nút để hoàn tất.
5. Tải lại trang, đăng nhập lại và mở cùng phiếu: kết quả vẫn được lưu. Đăng nhập lại là hành vi hiện tại do token chỉ được giữ trong bộ nhớ trình duyệt.

Nếu không thấy phiếu, kiểm tra tuần đã chọn và người được giao. Job buổi 32 phải sinh phiếu từ kế hoạch đến hạn trước; trang này không tự tạo kế hoạch hay tự gọi job. Có thể dùng collection buổi 33 để tạo một kế hoạch/phiếu mẫu.

Khi lỗi mạng hoặc báo phiên bản cũ, nhấn **Tải lại phiếu** để đọc trạng thái mới trước khi sửa tiếp. Giao diện chỉ xác nhận tick sau khi API đã lưu.

## API và Postman

Import `docs/postman/Session33.postman_collection.json`, điền các biến `adminEmail`, `adminPassword`, `techEmail`, `techPassword`, `baseUrl`, chạy 01–15 theo thứ tự. Collection lấy ID và phiên bản tự động, tạo kế hoạch mẫu, kiểm tra từ chối hoàn tất, tick hai mục bắt buộc, hoàn tất và kiểm tra phiếu bị khóa.

Lưu ý: tạo kế hoạch là thao tác thật. Job ở bước 05 xử lý **tất cả** kế hoạch đến hạn. Mỗi lần chạy lại cả collection sẽ tạo một kế hoạch mới.

| API | Chức năng |
| --- | --- |
| GET `/api/work-orders?weekStart=2026-12-21&assigneeId=...` | Danh sách từ ngày chọn đến trước ngày chọn + 7 |
| GET `/api/work-orders/technicians` | Các kỹ thuật viên trong phạm vi được phép |
| GET `/api/work-orders/{id}` | Chi tiết, checklist và phiên bản |
| PATCH `/api/work-orders/{id}/checklist/{itemId}` | Body `{"completed":true,"version":0}`, thành công 204 |
| POST `/api/work-orders/{id}/complete` | Body `{"version":2}`, thành công 204 |

Thiếu mục bắt buộc, phiên bản cũ hoặc sửa phiếu đã hoàn tất: 409. Không có quyền: 403. Không đăng nhập: 401. Body không hợp lệ: 400. Không tìm thấy phiếu/mục trong phiếu: 404.

## Kiểm thử tái lập

```powershell
cd backend
.\mvnw.cmd package
cd ..
powershell -NoProfile -ExecutionPolicy Bypass -File .\backend\Test-Session33.ps1
```

Script tạo database tạm, khởi động backend cổng 18103 với scheduler tắt, tạo tài khoản thử rồi tự dọn database và tiến trình. Không thay đổi tài khoản hoặc dữ liệu thực tập chính.

Kiểm thử giao diện thật dùng thêm Playwright/Chrome: mở Vite cổng 15173 với `API_PROXY_TARGET=http://127.0.0.1:18103`, đặt `PLAYWRIGHT_MODULE` trỏ tới module Playwright nếu chưa cài trong dự án, sau đó chạy script với `-WithUi`. Bài kiểm tra nằm ở `frontend/tests/session33.mjs`, thao tác TECH qua trình duyệt, không giả lập phản hồi API.

Kết quả lưu ở `docs/kiem-thu/Buoi_33_ket_qua.json`; ảnh giao diện ở `docs/kiem-thu/Buoi_33_giao_dien.png`. Postman được cung cấp riêng để người học thực hành, không đồng nghĩa với việc đã chạy trong ứng dụng Postman.

Kết quả ngày 23/12/2026: 16 nhóm API/SQL/giao diện thật đạt. Maven có 46 kiểm thử đạt, 9 kiểm thử tích hợp có điều kiện được bỏ qua; phần PostgreSQL thực được kiểm tra riêng bằng script buổi 33. Frontend type-check và build thành công. Collection có 15 request và 16 script hợp lệ về cú pháp.
