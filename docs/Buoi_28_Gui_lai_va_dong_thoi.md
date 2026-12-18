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

## Thực hành Postman

Import `docs/postman/Session28.postman_collection.json`. Trong Variables của
collection, điền `techEmail`, `techPassword`, `ticketId`; `partCode` mặc định
RAMTEST. Phiếu phải đang IN_PROGRESS và giao đúng TECH đăng nhập; kho còn ít
nhất 1 linh kiện. Có thể chuẩn bị phiếu và nhập kho trên web.

Chạy 01 đến 08 theo thứ tự: đăng nhập, lấy ID/tồn kho, xuất 1, gửi lại, thử
đổi nội dung cùng mã (409), thiếu mã (400), kiểm tra tồn và nhật ký.
Bước 03 xuất hàng thật. Nếu tồn ban đầu 5 thì cuối luồng phải còn 4.
Danh sách linh kiện phân trang 50 dòng; nếu không tìm thấy mã, đổi `partsPage`
và chạy lại bước 02. Không chạy bước 03 khi bước 02 chưa đạt.

`requestId` tự tạo khi trống và giữ nguyên cho lần gửi lại. Không dùng
`{{$guid}}` trực tiếp trong body để thử gửi trùng vì mỗi Send sẽ tạo mã khác.
Muốn bắt đầu một lượt thử mới, xóa giá trị `requestId` rồi chạy lại từ 01.
Giữ nguyên ticketId, partCode và partId trong một lượt; không để Environment
ghi đè các biến cùng tên của collection. Không nhập/xuất thêm từ nơi khác
trong lúc kiểm tra tồn. Không lưu mật khẩu/token vào file đem commit.

Collection này kiểm tra gửi lại tuần tự. Collection Runner chạy tuần tự
không chứng minh được an toàn khi hai yêu cầu đồng thời; dùng
`Test-Session28.ps1` ở trên để kiểm tra trường hợp đó trên database riêng.
