# Backlog mốc tháng 1

Ngày rà soát: 14/12/2026. Đây là các giới hạn/việc chưa triển khai, không phải
khẳng định lỗi phát sinh trong các luồng đã kiểm thử.

| Mã | Ưu tiên | Việc còn lại | Tiêu chí hoàn thành |
| --- | --- | --- | --- |
| B01 | Cao trước triển khai thật | Giới hạn tần suất đăng nhập/yêu cầu đặt lại mật khẩu; giảm khả năng suy đoán tài khoản qua thời gian phản hồi | Có kiểm thử ngưỡng và phản hồi nhất quán |
| B02 | Cao trước triển khai thật | SMTP thật, hàng đợi gửi thư, theo dõi lỗi và dọn mã hết hạn | Thử lại gửi thư an toàn, không lộ mã trong log |
| B03 | Trung bình | Giao diện quản trị tài khoản, cấp vai trò và giao phòng | Không cần SQL thủ công; chỉ ADMIN được cấp quyền |
| B04 | Trung bình | Làm rõ phiên lâu dài/refresh token và thu hồi khi đăng xuất | Thiết kế và test vòng đời token; hiện token chỉ lưu trong bộ nhớ và F5 phải đăng nhập lại |
| B05 | Trung bình | Đồng bộ vai trò trên menu sau khi quản trị đổi quyền | Menu phản ánh quyền mới; backend hiện đã áp dụng ngay |
| B06 | Trung bình | Ẩn/khóa nút sửa ngoài phạm vi phòng của TECH | Web giải thích rõ quyền phòng; hiện backend trả 403 khi lưu trái quyền |
| B07 | Theo kế hoạch tiếp theo | Phiếu bảo trì, phân công kỹ thuật viên và quy trình trạng thái | Thực hiện theo các buổi kế tiếp; hiện phạm vi TECH dựa trên rooms.manager_id |
| B08 | Trung bình | Hoàn thiện UI thêm/xóa thiết bị | Có xác nhận xóa mềm và kiểm tra quyền; hiện thực hiện qua API/Postman |
| B09 | Trước triển khai thật | Cấu hình môi trường triển khai, HTTPS, quản lý bí mật và sao lưu định kỳ | Chạy được ngoài máy phát triển với kiểm tra khôi phục dữ liệu |

Các kiểm thử mốc tháng 1 chỉ chứng minh phạm vi danh mục, auth và bảo hành đã có;
không đại diện cho toàn bộ hệ thống 12 tuần đã hoàn thành.
