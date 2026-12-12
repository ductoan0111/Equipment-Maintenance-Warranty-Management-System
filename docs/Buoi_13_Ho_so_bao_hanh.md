# Buổi 13 — Hồ sơ bảo hành

## Cách sử dụng

Mở `http://127.0.0.1:5173/`, tìm PC-012 và bấm **Hồ sơ bảo hành**.
Phần chi tiết hiển thị nhà cung cấp, số phiếu, hạn bảo hành và trạng thái.
Nhập/sửa thông tin rồi bấm **Lưu bảo hành**; đóng và mở lại hoặc F5 để kiểm tra dữ liệu đã lưu.
Nhà cung cấp bắt buộc, tối đa 150 ký tự; số phiếu tùy chọn, tối đa 100 ký tự.
Ngày hết hạn có thể để trống. Lưu thất bại vẫn giữ nội dung đang nhập để thử lại.

Hồ sơ mẫu PC-012 trong môi trường dev: nhà cung cấp “Nhà cung cấp minh họa (dữ liệu mẫu)”,
số phiếu DEMO-PC012, ngày hết hạn 31/12/2030. Đây không phải thông tin bảo hành thật.
Migration mẫu chỉ thêm khi thiết bị chưa có hồ sơ; không ghi đè hồ sơ/ngày đã có.

## Quy tắc trạng thái

Ngày đối chiếu do backend tính theo múi giờ `Asia/Ho_Chi_Minh`.

| Điều kiện | API | Giao diện |
|---|---|---|
| Chưa có hồ sơ hoặc chưa có ngày hết hạn | UNKNOWN | Chưa có thông tin |
| Ngày đối chiếu nhỏ hơn hoặc bằng ngày hết hạn | ACTIVE | Còn hạn |
| Ngày đối chiếu lớn hơn ngày hết hạn | EXPIRED | Hết hạn |

Ví dụ ngày hết hạn 12/12/2026: trong ngày 12/12 vẫn còn hạn; từ ngày 13/12 thì hết hạn.
Trạng thái được tính lại mỗi khi đọc/lưu hồ sơ, không lưu cố định trong database.
Nếu để trang mở qua nửa đêm, mở lại hồ sơ để nhận trạng thái mới.

## API

`GET /api/assets/{id}/warranty`: đọc hồ sơ; thiết bị hợp lệ nhưng chưa có hồ sơ vẫn trả 200
với `hasProfile: false` và `status: UNKNOWN`.

`PUT /api/assets/{id}/warranty`: tạo hoặc cập nhật một hồ sơ cho thiết bị, trả 200.

```json
{
  "vendor": "Nhà cung cấp A",
  "referenceNumber": "BH-001",
  "endDate": "2027-12-31"
}
```

Phản hồi có `assetId`, `assetCode`, `hasProfile`, `vendor`, `referenceNumber`, `endDate`,
`status`, `evaluatedOn`. Thiết bị không tồn tại/đã xóa mềm trả 404; dữ liệu sai trả 400.
Trường hợp thiếu ngày gửi `endDate: null`. PUT thay thế các trường hồ sơ, nên trường
tùy chọn bị bỏ qua sẽ trở thành null.

## Dữ liệu và tương thích

V4 tạo bảng `maintenance.warranties`: UUID id, asset_id duy nhất và khóa ngoại RESTRICT,
vendor, reference_number, end_date. Một thiết bị có tối đa một hồ sơ hiện tại.
Ngày cũ từ `assets.warranty_end_date` được chuyển sang `warranties.end_date` trước khi
bỏ cột cũ, bao gồm ngày của thiết bị đã xóa mềm. Hồ sơ chuyển đổi chưa có thông tin
nhà cung cấp sẽ giữ vendor null; biểu mẫu cho phép bổ sung sau.

API thiết bị buổi 11 vẫn nhận/trả `warrantyEndDate`, nhưng đọc/ghi qua bảng warranties.
Sửa thiết bị không làm mất nhà cung cấp hoặc số phiếu. Theo quy tắc PUT cũ, bỏ
`warrantyEndDate` khi sửa thiết bị sẽ xóa giá trị ngày; cần gửi ngày hiện tại nếu muốn giữ.
Xóa mềm thiết bị giữ hồ sơ trong database nhưng không cho truy cập qua API thiết bị đang dùng.
Chưa triển khai nhiều lần gia hạn, lịch sử sửa hồ sơ, tài liệu đính kèm hoặc khóa phiên bản cập nhật.

SQL đối chiếu mới (cột ngày cũ ở bảng assets không còn):

```sql
SELECT a.code, w.vendor, w.reference_number, w.end_date,
       CASE WHEN w.end_date IS NULL THEN 'UNKNOWN'
            WHEN w.end_date >= (CURRENT_TIMESTAMP AT TIME ZONE 'Asia/Ho_Chi_Minh')::date
            THEN 'ACTIVE' ELSE 'EXPIRED' END AS warranty_status
FROM maintenance.assets a
LEFT JOIN maintenance.warranties w ON w.asset_id = a.id
WHERE a.deleted_at IS NULL
ORDER BY a.code;
```

## Chạy và kiểm thử

```powershell
docker compose up -d --wait
powershell -NoProfile -ExecutionPolicy Bypass -File .\backend\Start-Dev.ps1
```

Terminal khác chạy `cd frontend` rồi `npm.cmd run dev`.

```powershell
cd backend
.\mvnw.cmd package
powershell -NoProfile -ExecutionPolicy Bypass -File .\Test-Session13.ps1
```

Script dùng database tạm và cổng 18083, tự dọn khi xong; không sửa dữ liệu người dùng.
Ngày 12/12/2026: 3 kiểm thử JUnit đạt; 17 kiểm tra HTTP/SQL đạt, gồm chuyển dữ liệu cũ,
ngày Việt Nam, đúng ngày hết hạn, quá hạn, thiếu ngày/hồ sơ, lưu lại, dữ liệu sai,
API thiết bị tương thích và giữ hồ sơ khi xóa mềm. 24 kiểm tra buổi 11 và 30 kiểm tra buổi 12 đều đạt.
Frontend type-check/build đạt. Chrome kiểm tra biểu mẫu với backend/database thử:
hiển thị PC-012, lưu cả ba trạng thái, F5 giữ dữ liệu, trường bắt buộc và giữ form khi lỗi.
Đã xem bố cục desktop và điện thoại 390 px.

Import `docs/postman/Session13.postman_collection.json` để thực hành. Request đầu tạo
thiết bị thử riêng; chạy theo thứ tự. Các ngày mẫu được tính từ `evaluatedOn` của backend.
Request cuối xóa mềm thiết bị thử; hồ sơ thử vẫn còn trong SQL theo quy tắc giữ dữ liệu.
