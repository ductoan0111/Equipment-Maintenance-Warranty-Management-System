# Buổi 23 — Ảnh đính kèm phiếu sự cố

## Cách dùng

Đăng nhập web, mở **Báo hỏng và phiếu của tôi**. Tạo phiếu nếu chưa có, sau đó
trong phiếu chọn **Thêm ảnh**. Chấp nhận PNG/JPEG tối đa 5 MB, tối đa 10 ảnh
mỗi phiếu. Chọn **Xem danh sách ảnh**, rồi **Mở ảnh** để xem nội dung.

Ảnh phải có nội dung hợp lệ, tối đa 20 triệu điểm ảnh. Backend kiểm tra kích
thước trước khi giải mã và ghi lại ảnh để bỏ metadata/nội dung chèn thêm.
Tên tệp lưu do server sinh bằng UUID; tên gốc không được dùng làm đường dẫn.

## API và quyền

- POST `/api/tickets/{ticketId}/attachments`: multipart/form-data, trường `file`;
  thành công 201 với id ảnh, loại ảnh và số byte.
- GET cùng đường dẫn: danh sách metadata, không trả đường dẫn kho lưu trữ.
- GET `/api/tickets/{ticketId}/attachments/{id}`: nội dung ảnh, kiểm tra quyền
  mỗi lần đọc; phản hồi `Cache-Control: no-store`, `nosniff`.

Người báo, ADMIN hoặc TECH được giao chính phiếu đó có quyền tải/xem ảnh.
USER khác và TECH chưa được giao bị 403; chưa đăng nhập nhận 401. Ở buổi 23
chưa có giao diện phân công (buổi 24). Frontend lấy ảnh bằng Bearer JWT rồi
hiển thị blob; kho ảnh không được mở công khai như tài nguyên tĩnh.

Ảnh sai loại/nội dung trả 400, quá 5 MB trả 413 kèm thông báo rõ. Danh sách và
nội dung ảnh đều kiểm tra quyền phiếu, kể cả khi biết UUID ảnh.

## Lưu trữ và khởi động

Migration V10 tạo `maintenance.ticket_attachments`: khóa tệp, loại nội dung,
dung lượng, người tải, thời điểm và liên kết phiếu. Byte ảnh nằm trên đĩa.

Chạy backend bằng `backend/Start-Dev.ps1`: thư mục mặc định là
`backend/data/ticket-images`. Có thể dùng `ATTACHMENT_ROOT` để đặt đường dẫn
tuyệt đối. Thư mục dữ liệu đã được bỏ qua trong Git.

Chế độ Docker có profile `app` và bind volume:
`./backend/data/ticket-images:/data/uploads`. Sau khi đóng gói JAR và dừng
backend Java đang dùng cổng 8080, chạy tại thư mục gốc:

```powershell
docker compose --profile app up -d backend
docker compose restart backend
```

Ảnh nằm ngoài vòng đời tiến trình/container, nên restart không làm mất ảnh.
Hai chế độ dùng chung thư mục host khi chạy đúng hướng dẫn. Sao lưu đồng thời
database và thư mục ảnh. Không xóa thư mục ảnh khi muốn giữ dữ liệu.

## Kiểm thử

Ngày 15/12/2026: 37 unit test backend đạt; frontend TypeScript/Vite build thành
công. Bộ buổi 23 đạt 16 kiểm tra HTTP, kiểm tra byte ảnh sau restart và đăng
nhập lại. Chrome giả lập 390 × 844 đã tải thêm ảnh, mở ảnh bằng JWT và kiểm tra
không tràn ngang. Backend Docker đã khởi động, áp dụng V10 và xác nhận bind
volume `/data/uploads`. Chưa thử trên điện thoại vật lý.

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File .\backend\Test-Session23.ps1
```

Script yêu cầu Node.js và JAR đã đóng gói, dùng PostgreSQL riêng, cổng 18093 và
kho ảnh riêng trong `backend/target`. Kiểm tra PNG hợp lệ, danh sách, người
ngoài phiếu, thiếu đăng nhập, giả ảnh HTML, quá 5 MB, id ảnh sai; restart
backend, đăng nhập lại rồi so sánh chính xác byte ảnh. Database thử được dọn
sau khi kết thúc; tệp thử chỉ nằm trong target, không đưa vào Git.

Postman: đăng nhập lấy JWT, tạo phiếu theo collection buổi 22; tạo request POST
tới đường dẫn attachments, Body → form-data → `file` chọn kiểu File và ảnh.
GET danh sách lấy id rồi GET nội dung; thử token tài khoản khác để thấy 403.

Giới hạn hiện tại: chưa có chức năng xóa ảnh, quét malware chuyên dụng hoặc
tác vụ dọn tệp mồ côi sau khi hệ điều hành dừng đột ngột. Khi transaction
rollback bình thường, tệp vừa ghi được xóa tự động.
