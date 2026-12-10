# Buổi 12 — Danh sách và bộ lọc

## Kết quả thực hiện

API truy vấn và phân trang tại PostgreSQL; frontend gửi các điều kiện lọc lên API,
không lọc cục bộ trên một trang dữ liệu. Giao diện hiển thị khoảng bản ghi đang xem,
tổng số thiết bị khớp bộ lọc, số trang, nút Trang trước/Trang sau và số dòng mỗi trang.

Ba tiêu chí của kế hoạch:

1. Đổi mã tìm kiếm, phòng, trạng thái, sắp xếp hoặc số dòng sẽ trở về trang đầu.
2. Bộ lọc và trang hiện tại nằm trên URL; tải lại, mở URL ở tab khác hoặc dùng
   nút Back/Forward đều khôi phục trạng thái đó.
3. Hai trang liên tiếp không trùng ID khi dữ liệu không thay đổi. API luôn thêm ID
   làm tiêu chí phụ khi nhiều thiết bị có cùng tên, phòng hoặc trạng thái.

## Giao diện

Mở `http://127.0.0.1:5173/`. Mặc định giao diện dùng 5 dòng/trang để có thể thử
chuyển trang với 6 thiết bị mẫu. Chọn Trang sau để xem thiết bị còn lại.
Đổi phòng sang LAB-B rồi chọn trạng thái Hoạt động: dữ liệu mẫu trả PC-014.
Tải lại trang bằng F5: bộ lọc vẫn được giữ. Nút Đặt lại xóa bộ lọc, đưa sắp xếp về
mã tăng dần và về trang đầu; giữ lựa chọn số dòng mỗi trang.

Ví dụ URL có thể lưu hoặc chia sẻ trong môi trường chạy trên máy:

```text
http://127.0.0.1:5173/?room=LAB-B&status=ACTIVE&page=0&size=5&sort=code,asc
```

Frontend hủy yêu cầu cũ khi đổi điều kiện và chỉ nhận kết quả của yêu cầu mới nhất.
Trang vượt phạm vi do URL cũ hoặc dữ liệu bị xóa sẽ tự chuyển về trang cuối hợp lệ.
Danh sách phòng lấy từ `/api/rooms`, gồm cả phòng chưa có thiết bị. Không suy ra
danh sách phòng từ các thiết bị ở trang hiện tại. Trạng thái tải, lỗi/thử lại và
không có kết quả được giữ; trên màn hình nhỏ bảng có thể cuộn ngang.

## API danh sách

`GET /api/assets` nhận các query sau:

| Query | Mặc định | Ý nghĩa |
|---|---|---|
| `code` | rỗng | Tìm một phần mã, bỏ khoảng trắng hai đầu, không phân biệt hoa/thường |
| `room` | rỗng | Lọc đúng mã phòng, ví dụ LAB-B |
| `status` | rỗng | ACTIVE, REPORTED hoặc MAINTENANCE |
| `page` | 0 | Chỉ số trang bắt đầu từ 0; giao diện hiển thị bắt đầu từ 1 |
| `size` | 20 | Số dòng mỗi trang, từ 1 đến 100 |
| `sort` | code,asc | code/name/roomCode/status, kèm asc hoặc desc |

Ví dụ: `/api/assets?code=PC&room=LAB-A&page=0&size=2&sort=code,asc`.
Phản hồi với dữ liệu mẫu gồm:

```json
{
  "items": ["các đối tượng thiết bị của trang hiện tại"],
  "page": 0,
  "size": 2,
  "totalElements": 3,
  "totalPages": 2
}
```

`items` thực tế là các đối tượng với ID, mã, tên, phòng, trạng thái, ngày bảo hành
và serial như buổi 11. `totalElements` đếm tất cả bản ghi khớp điều kiện,
không chỉ đếm số dòng trên trang hiện tại. Trang vượt phạm vi trả `items: []`
và giữ nguyên tổng; khi không có kết quả thì `totalPages` bằng 0.

API từ chối query sai bằng HTTP 400: trang âm, kích thước ngoài 1–100, kiểu dữ liệu
sai, trạng thái hoặc trường/chiều sắp xếp không hợp lệ. Ký tự `%` và `_` trong mã
được tìm như ký tự thật, không trở thành wildcard SQL. Mọi truy vấn và số đếm đều
loại dòng `deleted_at IS NOT NULL`.

Buổi này không thêm migration hoặc đổi dữ liệu mẫu. Phân trang offset có thể dịch
chuyển nếu có người thêm/xóa/sửa dữ liệu giữa hai lần gọi; tiêu chí ID phụ chỉ đảm
bảo thứ tự ổn định trên cùng một tập dữ liệu, không tạo snapshot giữa các request.

## Kiểm thử và đối chiếu SQL

```powershell
cd backend
.\mvnw.cmd package
powershell -NoProfile -ExecutionPolicy Bypass -File .\Test-Session12.ps1
```

Script tự tạo database PostgreSQL riêng, dùng cổng 18082, chạy 30 kiểm tra rồi dừng
JAR và xóa database thử. Không thay đổi `maintenance_dev`.
Để kiểm tra CRUD vẫn hoạt động: chạy lại `Test-Session11.ps1` sau khi build.

SQL tương ứng trang đầu, mỗi trang 2 thiết bị:

```sql
SELECT a.id, a.code, a.name, r.code AS room_code, a.status
FROM maintenance.assets a JOIN maintenance.rooms r ON r.id = a.room_id
WHERE a.deleted_at IS NULL
ORDER BY a.code, a.id
LIMIT 2 OFFSET 0;
```

Trang sau thay `OFFSET 0` bằng `OFFSET 2`. Đếm thiết bị khớp bộ lọc:

```sql
SELECT count(*)
FROM maintenance.assets a JOIN maintenance.rooms r ON r.id = a.room_id
WHERE a.deleted_at IS NULL AND r.code = 'LAB-B' AND a.status = 'ACTIVE';
```

Import `docs/postman/Session12.postman_collection.json`; các request chỉ đọc dữ liệu.
Chạy 01 rồi 02 để kiểm tra ID giữa hai trang. Dữ liệu nên giữ nguyên khi đối chiếu.

Ngày 10/12/2026: Maven package và Vue type-check/build đạt; 30 kiểm tra HTTP/SQL đạt.
Kiểm thử Chrome xác nhận chuyển trang, đổi lọc về trang đầu, lọc kết hợp, F5 giữ bộ
lọc, Back khôi phục URL, tìm mã có khoảng trắng, kết quả rỗng, trang vượt phạm vi
và phản hồi cũ khi thay bộ lọc nhanh. Đã xem giao diện desktop và điện thoại 390 px.
Kiểm thử hồi quy buổi 11 đạt 24/24; bài buổi 9 đối chiếu 6 thiết bị với SQL đạt.
Script buổi 9 được cập nhật để duyệt đủ các trang và đọc JSON/đầu ra SQL bằng UTF-8
trên Windows PowerShell 5.1, tránh so sánh sai các tên tiếng Việt.
