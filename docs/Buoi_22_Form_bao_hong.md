# Buổi 22 — Form báo hỏng

## Kết quả

Đã có API `POST /api/tickets`, API phân trang `GET /api/tickets/mine` và trang
Vue **Báo hỏng và phiếu của tôi**. Người dùng tìm thiết bị ACTIVE theo mã, chọn
mức ưu tiên, nhập mô tả và gửi. Thành công trả HTTP 201 cùng mã phiếu UUID,
hạn SLA và trạng thái NEW; web hiển thị mã để tra lại trong danh sách cá nhân.

Người báo lấy từ JWT, không lấy từ JSON hoặc tham số URL. Mọi vai trò được tạo
phiếu và chỉ xem phiếu do chính mình báo. Mô tả bắt buộc, tối đa 4.000 ký tự;
ưu tiên NORMAL/HIGH; thiết bị phải tồn tại, chưa xóa mềm và đang ACTIVE.

Tạo phiếu, ghi sự kiện CREATED và đổi thiết bị sang REPORTED cùng transaction.
Khóa hàng thiết bị trong giao dịch giúp hai yêu cầu cùng lúc không cùng vượt
qua kiểm tra ACTIVE. Version thiết bị tăng để biểu mẫu chỉnh sửa cũ nhận 409.
SLA giữ quy tắc mẫu của buổi 21: HIGH 4 giờ, NORMAL 24 giờ liên tục.

## Thực hành trên web

Tại thư mục gốc:

```powershell
docker compose up -d --wait
powershell -NoProfile -ExecutionPolicy Bypass -File .\backend\Start-Dev.ps1
```

Terminal khác:

```powershell
cd frontend
npm.cmd run dev -- --host 127.0.0.1 --port 5173 --strictPort
```

1. Mở http://127.0.0.1:5173, đăng nhập tài khoản đã tạo.
2. Chọn **Báo hỏng và phiếu của tôi** trên thanh điều hướng.
3. Tìm mã, chọn thiết bị đang hoạt động, điền mô tả, chọn ưu tiên và gửi.
4. Ghi nhận mã phiếu; xem trạng thái và hạn xử lý trong **Phiếu của tôi**.
5. Bấm **Tải lại danh sách**: mã phiếu vẫn giữ nguyên. Nếu F5 cả trang, cần
   đăng nhập lại vì JWT đang lưu trong bộ nhớ theo thiết kế buổi 18; sau đó
   mở lại menu phiếu sẽ thấy dữ liệu đã lưu trong PostgreSQL.

Danh sách thiết bị hiển thị tối đa 50 kết quả; nhập mã cụ thể để tìm khi có
nhiều thiết bị. Phiếu cá nhân phân trang 10 dòng. Chưa có tải ảnh (buổi 23)
hoặc thao tác phân công/chuyển trạng thái (buổi 24–25).

## Postman

Import `docs/postman/Session22.postman_collection.json`. Điền Variables:
`baseUrl=http://127.0.0.1:8080`, email và password. Chạy các request 01–07.
Collection lấy token và lưu ticketId tự động. Bước 02 chọn thiết bị ACTIVE đầu
tiên; nên chuẩn bị thiết bị thử riêng, hoặc đặt assetId thủ công và bỏ bước 02.
Bước 04 tạo phiếu thật và đổi trạng thái thiết bị; bước 06 trả 409 là đúng.
Không export mật khẩu/token đã điền lên GitHub.

## Kiểm thử đã thực hiện

- Frontend: TypeScript và Vite build thành công.
- Backend: 37 unit test đạt. Chạy lại bộ buổi 21: 12 SLA và 9 kiểm thử
  PostgreSQL đều đạt sau khi bổ sung thay đổi trạng thái thiết bị.
- `Test-Session22.ps1`: 14 nhóm kiểm tra HTTP/SQL đạt, gồm xác thực, người báo
  từ JWT, hai hạn SLA, sự kiện, trạng thái/version, gửi lặp, tải lại, cách ly
  dữ liệu tài khoản, đầu vào sai, thiết bị thiếu/đã xóa/đang bảo trì và phân trang.
- Chrome tự động ở kích thước 390 × 844: gửi thành công, hiển thị mã phiếu,
  không tràn ngang, reload/đăng nhập lại vẫn thấy mã, đăng xuất xóa dữ liệu khỏi
  giao diện. Đã xem bố cục desktop 1366 px. Đây là giả lập kích thước điện thoại,
  chưa phải kiểm tra trên thiết bị điện thoại vật lý.

Chạy kiểm tra HTTP/SQL từ thư mục gốc (sau khi đóng gói backend):

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File .\backend\Test-Session22.ps1
```

Script dùng cổng 18092 và database riêng, dọn database sau kiểm tra. Kiểm thử
trình duyệt được thực hiện bổ sung trong phiên phát triển; không nằm trong
lệnh mặc định trên. Dữ liệu thử không được chèn vào database thực tập.

## Đối chiếu SQL

```sql
SELECT t.id, a.code, u.email AS reporter, t.description, t.priority,
       t.status, t.created_at, t.due_at, a.status AS asset_status
FROM maintenance.tickets t
JOIN maintenance.assets a ON a.id=t.asset_id
JOIN maintenance.users u ON u.id=t.reporter_id
ORDER BY t.created_at DESC;
```

Đối chiếu id trả về trên web/Postman với id trong SQL. Không cần sửa trực tiếp
database để gửi phiếu; dùng form hoặc API để chạy đầy đủ kiểm tra nghiệp vụ.
