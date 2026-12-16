# Buổi 26 — Danh mục và nhập linh kiện

Đăng nhập ADMIN, mở **Linh kiện và tồn kho**. Tạo mã RAM-8GB, tên RAM 8GB,
đơn vị thanh; tạo thêm SSD-256GB, tên SSD 256GB, đơn vị cái.
Chọn **Nhập kho / Xem chứng từ**, nhập số lượng 5 và đơn giá RAM theo lô,
ghi chú rồi bấm **Nhập kho**. Tồn tăng thêm 5, chứng từ lưu người nhập,
thời điểm, số lượng và đơn giá VND tại thời điểm nhập.

TECH chỉ xem tồn và chứng từ, USER không có quyền vào kho. ADMIN tạo danh mục
và nhập kho. Mã không phân biệt hoa thường, không được trùng. Số lượng nguyên
từ 1 đến 1.000.000; giá không âm, tối đa hai chữ số thập phân.

Migration V13 tạo parts và stock_movements, hỗ trợ loại IN/OUT. Buổi này chỉ
có API nhập (IN); xuất cho phiếu sửa thực hiện ở buổi 27. Khóa dòng tồn kho,
ghi chứng từ và tăng tồn trong cùng transaction. Giá của lô cũ được giữ nguyên.
Không tự nhập dữ liệu mẫu vào kho thực tế; mẫu RAM/SSD được chạy trong database thử.

API: GET/POST /api/parts; POST /api/parts/{id}/receipts;
GET /api/parts/{id}/movements. Các danh sách phân trang 50 dòng, page từ 0.
Body tạo: code, name, unit. Body nhập: quantity, unitPrice, note.

Kiểm thử: powershell -NoProfile -ExecutionPolicy Bypass -File .\backend\Test-Session26.ps1
Script dùng database riêng, cổng 18096, tự dọn sau khi kiểm tra.
Chống gửi lặp bằng request_id thuộc buổi 28; không bấm gửi lại nếu chưa rõ
giao dịch trước đã được ghi hay chưa, hãy kiểm tra chứng từ trước.

Kết quả: 8 nhóm API/SQL đạt; 37 unit test đạt, 9 integration test có điều kiện được bỏ qua; frontend TypeScript/build đạt. Chưa kiểm tra thao tác giao diện trực tiếp bằng trình duyệt.
