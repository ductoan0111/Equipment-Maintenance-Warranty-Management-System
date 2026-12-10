# Buổi 11 — CRUD và dữ liệu hợp lệ

## Nội dung đã triển khai

API thêm, sửa và xóa mềm thiết bị, dùng `AssetRequest` riêng để nhận dữ liệu đầu vào.
`id` do server sinh; người gọi không được đặt thời điểm xóa. DTO trả về giữ các trường
của buổi 9–10 và bổ sung `serialNumber`.

| Phương thức | URL | Kết quả |
|---|---|---|
| GET | `/api/assets` | 200, danh sách thiết bị chưa xóa |
| GET | `/api/assets/{id}` | 200, chi tiết thiết bị chưa xóa |
| POST | `/api/assets` | 201, thiết bị mới và header Location |
| PUT | `/api/assets/{id}` | 200, thay thế dữ liệu thiết bị |
| DELETE | `/api/assets/{id}` | 204, xóa mềm |

Ví dụ body cho POST/PUT:

```json
{
  "code": "PC-016",
  "name": "Máy tính phòng D",
  "roomCode": "LAB-D",
  "serialNumber": "SN-016",
  "warrantyEndDate": "2027-12-31",
  "status": "ACTIVE"
}
```

`code`, `name`, `roomCode`, `status` bắt buộc, không được toàn khoảng trắng.
Giới hạn độ dài tương ứng là 30, 150, 20 và trạng thái thuộc
`ACTIVE`, `REPORTED`, `MAINTENANCE`. `serialNumber` tùy chọn, tối đa 100 ký tự;
ngày bảo hành tùy chọn, định dạng `yyyy-MM-dd`. Chuỗi được bỏ khoảng trắng hai đầu.
Phòng phải tồn tại. Mã phân biệt hoa/thường theo ràng buộc PostgreSQL hiện có.
PUT yêu cầu gửi đủ trường bắt buộc; bỏ trường tùy chọn sẽ đặt trường đó thành null.

Mã trùng trả **409**, kể cả khi mã thuộc thiết bị đã xóa mềm. Ràng buộc UNIQUE
ở PostgreSQL vẫn bảo vệ trường hợp hai yêu cầu đồng thời tạo cùng mã.
Dữ liệu sai trả **400**; ID không tồn tại hoặc thiết bị đã xóa trả **404**.
Lỗi validation có `message` và `fields`; lỗi nghiệp vụ có `message`.

## Xóa mềm và lịch sử

Migration `V3__asset_soft_delete.sql` thêm `deleted_at` vào `maintenance.assets`.
DELETE chỉ ghi thời điểm xóa, không xóa dòng, không đổi ID, mã, phòng hoặc các trường
nghiệp vụ. Khóa ngoại và liên kết lịch sử được giữ. Danh sách và API chi tiết chỉ đọc
các dòng `deleted_at IS NULL`. Buổi này chưa tạo hệ thống nhật ký thay đổi hoặc API khôi phục.

Xem dữ liệu, kể cả thiết bị đã xóa:

```sql
SELECT a.id, a.code, a.name, r.code AS room_code, a.status, a.deleted_at
FROM maintenance.assets a
JOIN maintenance.rooms r ON r.id = a.room_id
ORDER BY a.code;
```

Đối chiếu danh sách đang dùng:

```sql
SELECT code, name, status
FROM maintenance.assets
WHERE deleted_at IS NULL
ORDER BY code;
```

## Chạy và kiểm tra

Tại thư mục gốc, mở Docker Desktop rồi chạy:

```powershell
docker compose up -d --wait
powershell -NoProfile -ExecutionPolicy Bypass -File .\backend\Start-Dev.ps1
```

Import `docs/postman/Session11.postman_collection.json` vào Postman. `baseUrl`
mặc định là `http://127.0.0.1:8080`. Chạy 9 request theo thứ tự; request đầu tạo
mã thử ngẫu nhiên và lưu `assetId`. Bản ghi thử sẽ được xóa mềm ở request 6,
do đó vẫn còn trong SQL. Không dùng mã thiết bị thật để thử xóa.

Giao diện buổi 10 tiếp tục hiển thị danh sách từ API. Sau khi thao tác trong Postman,
bấm **Tải lại** trên giao diện để xem kết quả. Biểu mẫu thêm/sửa trên Vue nằm ngoài
phạm vi API của buổi 11.

Kiểm thử tự động:

```powershell
cd backend
.\mvnw.cmd package
powershell -NoProfile -ExecutionPolicy Bypass -File .\Test-Session11.ps1
```

Script tạo database PostgreSQL riêng, chạy JAR trên cổng 18081, rồi dừng tiến trình
và xóa database thử. Không thay đổi dữ liệu `maintenance_dev`. Có thể chọn cổng khác
bằng `-Port 18082` nếu cổng mặc định bận. Log trong `backend/target/session11-check`.

Ngày 10/12/2026: Maven package thành công, 24 kiểm tra HTTP/SQL đều đạt:
tạo mới, chuẩn hóa khoảng trắng, đọc trường tùy chọn, mã trùng, dữ liệu thiếu/sai,
sửa hợp lệ, rollback khi sửa sai, xóa mềm, giữ bản ghi và FK lịch sử, giữ mã đã xóa,
404 với thiết bị đã xóa/không tồn tại, UUID sai và migration V3.
Bảng liên kết lịch sử trong bài kiểm thử chỉ nằm ở database thử.
