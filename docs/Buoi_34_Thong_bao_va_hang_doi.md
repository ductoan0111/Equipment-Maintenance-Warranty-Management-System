# Buổi 34 — Thông báo và hàng đợi

## Yêu cầu trong kế hoạch

Lưu job thông báo khi phân công/sắp đến hạn, dùng worker xử lý và thử lại khi lỗi. Có hộp thư trong app, đánh dấu đã đọc. Dừng worker, tạo phiếu rồi bật lại: thông báo đến đúng người, mỗi sự kiện chỉ có một thông báo.

## Chức năng

- **Phân công phiếu sửa chữa:** ADMIN giao phiếu cho TECH tạo một job trong cùng transaction với phân công và lịch sử. Nếu không lưu được job, toàn bộ phân công rollback.
- **Phân công phiếu bảo trì:** khi job buổi 32 sinh work order, lưu job cho TECH được giao. Chạy lại job sinh phiếu không tạo thêm thông báo.
- **Nhắc hạn:** quét kế hoạch bảo trì đang bật, thiết bị chưa xóa và TECH còn hoạt động. Nhắc từ ngày hiện tại đến hết 3 ngày tiếp theo, theo Asia/Ho_Chi_Minh. Không nhắc kế hoạch chưa có lịch, quá hạn hoặc ngoài khoảng này. Mỗi kế hoạch/ngày đến hạn/người nhận chỉ nhắc một lần, kể cả quét vào nhiều ngày liên tiếp.
- **Hộp thư trong app:** mọi tài khoản đăng nhập có hộp thư riêng; ADMIN cũng không xem/đánh dấu hộ người khác. Có số chưa đọc, lọc chưa đọc, phân trang, tải lại, tự cập nhật mỗi 15 giây khi trang mở và đánh dấu đã đọc. Tải lại trang/đăng nhập lại vẫn giữ trạng thái đọc.

Phạm vi buổi này là thông báo trong app, không gửi email/SMS. Nhắc hạn dựa trên lịch kế hoạch; nhắc sắp đến hạn có thể xuất hiện trước khi job buổi 32 tạo phiếu. Liên kết trong thông báo mở danh sách công việc/lịch tương ứng; chọn đúng tuần khi cần.

## Lưu trữ và chống trùng

Migration V18 tạo `notification_jobs` và `notifications`. Job được lưu cùng giao dịch nghiệp vụ qua `NotificationQueue` (MANDATORY). Khóa duy nhất `(event_key, recipient_id)` ngăn lặp sự kiện; `notifications.job_id` duy nhất ngăn lặp giao thông báo.

Worker lấy tối đa 50 job mỗi lượt bằng `FOR UPDATE SKIP LOCKED`. Lưu thông báo và đánh dấu DELIVERED trong cùng transaction. Nếu ứng dụng chết trước commit, cả hai rollback; sau commit, job không được lấy lại. Dữ liệu hàng đợi nằm trong PostgreSQL nên sống qua lần khởi động lại backend.

Lỗi giao thông báo rollback rồi ghi lần thử và lịch thử lại trong transaction riêng: chờ 5, 10, 20… giây, giới hạn 3.600 giây. Sau 8 lần lỗi, giữ job ở FAILED để ADMIN kiểm tra và cho thử lại. API quản trị không trả lỗi SQL/stack trace hay thông tin đăng nhập.

## Cấu hình và demo dừng/bật worker

Docker Compose bật mặc định `NOTIFICATION_WORKER_ENABLED=true`. Chạy Java trực tiếp mặc định tắt nếu không đặt biến này. Khi bật, worker chạy mỗi 5 giây; nhắc hạn quét mỗi 60 giây. Tắt worker không chặn việc lưu job mới. API ADMIN chạy thủ công vẫn dùng được khi scheduler tắt.

Trong PowerShell, tại thư mục gốc dự án:

```powershell
$env:NOTIFICATION_WORKER_ENABLED='false'
docker compose --profile app up -d --force-recreate backend
```

1. Chờ backend khởi động, đăng nhập lại vì token dev cũ hết hiệu lực sau restart.
2. ADMIN phân công một phiếu mới cho TECH; hoặc tạo kế hoạch đến hạn và sinh work order bằng Postman buổi 32/34.
3. TECH mở **Hộp thư**: chưa có thông báo của sự kiện mới. ADMIN gọi GET `/api/notifications/jobs` thấy job PENDING.
4. Bật lại trong cùng cửa sổ PowerShell:

```powershell
$env:NOTIFICATION_WORKER_ENABLED='true'
docker compose --profile app up -d --force-recreate backend
Remove-Item Env:NOTIFICATION_WORKER_ENABLED
```

5. Chờ backend sẵn sàng và khoảng 5 giây, đăng nhập lại TECH → **Hộp thư** → **Tải lại hộp thư**. Thông báo đúng người xuất hiện một lần.
6. Nhấn **Đánh dấu đã đọc**, tải lại trang và đăng nhập lại để kiểm tra trạng thái được giữ.

Các thao tác demo trên ứng dụng chính tạo dữ liệu thật. Không sửa/xóa thông báo bằng SQL để giả lập kết quả.

## API và Postman

| API | Quyền và công dụng |
| --- | --- |
| GET `/api/notifications?page=0&size=10&unreadOnly=false` | Chỉ hộp thư người đăng nhập |
| PATCH `/api/notifications/{id}/read` | Người nhận, 204; ID không thuộc mình trả 404; gọi lại giữ nguyên read_at |
| POST `/api/notifications/jobs/run` | ADMIN xử lý mọi job đang đến lượt, tối đa 50 |
| POST `/api/notifications/jobs/reminders` | ADMIN quét nhắc hạn, body `{}` hoặc `{"asOf":"2030-01-01"}` |
| GET `/api/notifications/jobs` | ADMIN xem số lượng theo trạng thái và tối đa 50 job FAILED |
| POST `/api/notifications/jobs/{id}/retry` | ADMIN đưa job FAILED về PENDING để thử lại, 204 |

Import `docs/postman/Session34.postman_collection.json`, điền ADMIN/TECH và chạy 01–18. Collection tạo hai kế hoạch thật, tự lấy ID, kiểm tra thông báo phân công, nhắc hạn không trùng, quyền điều khiển worker và trạng thái đọc. API worker/nhắc hạn xử lý tất cả job/kế hoạch phù hợp, không chỉ dữ liệu mẫu của collection. Mỗi lần chạy toàn bộ tạo kế hoạch mẫu mới.

## Kiểm thử tự động

```powershell
cd backend
.\mvnw.cmd package
cd ..
powershell -NoProfile -ExecutionPolicy Bypass -File .\backend\Test-Session34.ps1
```

Script tạo database tạm, tài khoản thử và backend cổng 18104; luôn dọn database/tiến trình khi kết thúc. Kiểm tra dừng worker, chống trùng, phân quyền, rollback phân công, lỗi giao thông báo, backoff, 8 lần lỗi, ADMIN retry, hai worker đồng thời và khởi động lại với scheduler thật.

Thêm `-WithUi` để chạy Chrome/Playwright thật với Vite cổng 15174 trỏ tới `API_PROXY_TARGET=http://127.0.0.1:18104`. Đặt `PLAYWRIGHT_MODULE` tới module Playwright nếu cần. Bài kiểm thử `frontend/tests/session34.mjs` kiểm tra hộp thư, đánh dấu đã đọc, refresh/đăng nhập lại, lọc, liên kết và bố cục điện thoại.

Minh chứng: `docs/kiem-thu/Buoi_34_ket_qua.json`, `docs/kiem-thu/Buoi_34_giao_dien.png`. Postman là bộ thực hành riêng; kiểm tra cú pháp collection không được coi là đã chạy trong ứng dụng Postman.

## Kết quả ngày 25/12/2026

- 19 nhóm API/SQL/worker/giao diện thật đạt, bao gồm dừng rồi bật lại worker và hai worker đồng thời.
- Maven package thành công: 46 kiểm thử đạt, 9 kiểm thử tích hợp có điều kiện được bỏ qua. Kiểm thử PostgreSQL thực được thực hiện riêng trong script buổi 34.
- Frontend type-check/build thành công; hộp thư hoạt động trên màn hình 390 px.
- Collection Postman có 18 request và 19 script hợp lệ cú pháp.
- Đã sao lưu database trước cập nhật V18. Bộ dữ liệu/tài khoản kiểm thử tạm được tự dọn; không đưa mật khẩu/token vào minh chứng.
