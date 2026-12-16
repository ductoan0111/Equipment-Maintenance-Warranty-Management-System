# Buổi 25 — Nối báo hỏng với bảo hành

ADMIN tiếp nhận ở **Phân công phiếu**: xem ngày hết hạn và nhà cung cấp bảo hành, giao TECH.
TECH mở **Phiếu được giao** và chọn **Bắt đầu sửa nội bộ** hoặc **Gửi bảo hành**.
Gửi bảo hành chỉ chấp nhận hồ sơ còn hạn theo ngày Việt Nam (ngày hết hạn vẫn hợp lệ).
Hồ sơ thiếu ngày hoặc hết hạn bị từ chối; vẫn có thể sửa nội bộ.

Sau sửa nội bộ hoặc nhận máy từ bảo hành, TECH nhập kết quả và chọn **Khôi phục hoạt động**.
Người báo đăng nhập, mở **Báo hỏng và phiếu của tôi**, tải lại danh sách rồi chọn
**Xác nhận hoạt động và đóng phiếu**. Hộp xác nhận yêu cầu xác nhận máy hoạt động bình thường.
Chỉ người báo được đóng phiếu đang chờ xác nhận. Không tự đóng khi TECH khôi phục.

Phiếu lưu repair_route (INTERNAL/WARRANTY), restored_at, closed_at, closed_by.
Lịch sử ghi CREATED, ASSIGNED, STARTED hoặc SENT_WARRANTY, RESTORED và CLOSED.
Hạn SLA không thay đổi. Version cũ, sai bước, hết bảo hành nhận 409; sai quyền nhận 403.
Migration V12 giữ lịch sử cũ và mở rộng các chuyển trạng thái hợp lệ.

API mới: POST /api/tickets/{id}/warranty và POST /api/tickets/{id}/close.
Body JSON chứa version hiện tại; thành công trả 204. POST restore dùng chung cả hai luồng.
GET /api/tickets/work bổ sung repair_route, warranty_end_date, warranty_vendor.
GET /api/tickets/mine bổ sung version để người báo xác nhận đúng phiên bản.

Kiểm tra: powershell -NoProfile -ExecutionPolicy Bypass -File .\backend\Test-Session25.ps1
Script dùng database riêng, kiểm tra hai luồng, quyền, version, hết hạn và lịch sử rồi tự dọn.

Kết quả: 14 nhóm kiểm tra HTTP/SQL đạt, 37 unit test đạt, frontend build đạt. Chưa kiểm tra thao tác giao diện bằng trình duyệt cho buổi 25.
