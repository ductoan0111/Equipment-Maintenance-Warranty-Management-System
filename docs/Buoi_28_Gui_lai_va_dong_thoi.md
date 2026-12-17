# Buổi 28 — Gửi lại và cập nhật đồng thời

POST /api/tickets/{ticketId}/parts bắt buộc thêm requestId (UUID).
Tạo một UUID cho mỗi lần xuất mới. Khi gửi lại do mất kết nối, giữ nguyên
requestId và toàn bộ body. Không tạo UUID mới cho một lần gửi lại.

```json
{"requestId":"UUID yêu cầu","partId":"UUID linh kiện","quantity":1,"note":"Thay RAM"}
```

Cùng requestId, cùng người và nội dung: trả lại cùng id, movementId, đơn giá
và remainingStock đã lưu, không trừ kho thêm. remainingStock khi gửi lại là
kết quả lịch sử, không phải tồn hiện tại. Cùng mã nhưng đổi nội dung trả 409.
JWT và quyền TECH được giao vẫn được kiểm tra khi gửi lại. Yêu cầu thành công
trước đó có thể được xem lại sau khi phiếu khôi phục nếu quyền vẫn còn.

Migration V15 tạo issue_requests với khóa chính request_id, lưu đầu vào và kết
quả trong cùng transaction với trừ tồn/chứng từ/nhật ký. Khóa advisory PostgreSQL
theo requestId được giữ đến hết transaction; sau đó khóa phiếu rồi khóa linh kiện.
Hai request khác mã tranh món cuối được tuần tự hóa ở dòng tồn; chỉ một thành công.
Giao dịch thất bại không lưu requestId, có thể thử lại cùng mã sau khi khắc phục.

Chạy: powershell -NoProfile -ExecutionPolicy Bypass -File .\backend\Test-Session28.ps1
Script dùng database riêng và cổng 18098, gửi HTTP đồng thời bằng HttpClient.
Kiểm tra gửi trùng đồng thời, gửi lại tuần tự, đổi nội dung, sai quyền, thiếu mã,
hai TECH với hai phiếu cùng lấy RAM cuối, tồn không âm và gửi lại sau khôi phục.
Buổi này bổ sung backend và kiểm thử; form xuất kho tiếp tục ở buổi 29.
