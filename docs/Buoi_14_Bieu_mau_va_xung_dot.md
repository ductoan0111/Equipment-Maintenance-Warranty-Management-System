# Buổi 14 — Biểu mẫu và xung đột cập nhật

## Mục tiêu

Chỉnh sửa thiết bị trên Vue, kiểm tra trường bắt buộc, dùng `version` và JPA
optimistic locking để ngăn một bản chỉnh sửa cũ ghi đè dữ liệu mới.

## Cách thực hành

1. Mở Docker Desktop. Từ thư mục dự án chạy `docker compose up -d --wait`.
2. Chạy backend: `powershell -NoProfile -ExecutionPolicy Bypass -File .\backend\Start-Dev.ps1`.
3. Mở terminal khác, chạy `cd frontend` rồi `npm.cmd run dev`.
4. Mở http://127.0.0.1:5173 ở hai tab. Tại mỗi tab, bấm **Chỉnh sửa** cùng một thiết bị trước khi lưu bất kỳ tab nào.
5. Tab A đổi tên và bấm **Lưu thay đổi**: lưu thành công.
6. Tab B đổi tên khác và lưu: API trả **409**, hiện hướng dẫn tải lại, nội dung đang nhập vẫn còn. Tên đã lưu ở A không bị thay đổi.
7. Ghi lại phần muốn sửa, bấm **Tải lại dữ liệu mới** ở B. Nút này thay thế nội dung đang nhập bằng bản mới trên máy chủ. Sửa tiếp rồi lưu sẽ thành công.

Mã, tên, phòng, trạng thái bắt buộc. Mã tối đa 30 ký tự, tên 150, số sê-ri 100.
Phòng phải tồn tại; mã không được trùng. Ngày bảo hành và số sê-ri được để trống.
Lỗi mạng/máy chủ giữ lại dữ liệu đang nhập. Nếu mất kết nối khi lưu, hãy tải lại để
kiểm tra kết quả vì máy chủ có thể đã xử lý yêu cầu.

## Cơ chế lưu

- Migration **V6** thêm `assets.version` (ban đầu 0) và `updated_at`, giữ nguyên dữ liệu hiện có.
- GET danh sách/chi tiết trả `version`. PUT `/api/assets/{id}` phải gửi version của bản vừa đọc; thiếu/null/âm trả 400.
- Service so sánh version; bản cũ trả 409 trước khi sửa. `@Version` kiểm tra tiếp ở câu UPDATE trong transaction, bảo vệ cả hai yêu cầu đến đồng thời.
- Lưu thành công trả version mới. Không tự tăng version ở trình duyệt hoặc tự gửi lại yêu cầu 409.
- Lưu ngày bảo hành cũng cập nhật revision thiết bị, ngăn biểu mẫu thiết bị cũ ghi đè ngày bảo hành mới.
- POST tạo mới không yêu cầu version. Xóa mềm vẫn giữ bản ghi; sửa thiết bị đã xóa trả 404.
- 409 cũng có thể do mã thiết bị trùng: đọc thông báo cụ thể, tải lại rồi chọn mã khác.

Ví dụ body PUT (thay version bằng giá trị GET hiện tại):

```json
{
  "code": "PC-012",
  "name": "Máy tính Dell OptiPlex",
  "roomCode": "LAB-A",
  "status": "REPORTED",
  "serialNumber": null,
  "warrantyEndDate": "2030-12-31",
  "version": 0
}
```

## SQL đối chiếu

```sql
SELECT a.code, a.name, a.version, a.updated_at, r.code AS room_code,
       a.status, w.end_date AS warranty_end_date
FROM maintenance.assets a
JOIN maintenance.rooms r ON r.id = a.room_id
LEFT JOIN maintenance.warranties w ON w.asset_id = a.id
WHERE a.code = 'PC-012' AND a.deleted_at IS NULL;
```

Sau A lưu, version tăng. Sau B bị từ chối, tên và version giữ nguyên.

## Kiểm thử

Từ thư mục gốc:

```powershell
cd backend
.\mvnw.cmd package
cd ..
powershell -NoProfile -ExecutionPolicy Bypass -File .\backend\Test-Session14.ps1
```

Script tạo PostgreSQL tạm, thử bản cũ, lưu đồng thời, trường bắt buộc,
version không hợp lệ, bản ghi đã xóa, thay đổi bảo hành và SQL giữ nguyên bản thắng.
Database tạm được xóa khi kết thúc; không sửa dữ liệu thực hành hiện có.

Import [Postman buổi 14](postman/Session14.postman_collection.json), chạy 01–08
theo thứ tự. Bộ này tạo thiết bị thử riêng và xóa mềm ở bước cuối.
Postman buổi 11 đã được cập nhật để gửi version trong yêu cầu sửa; nếu đã import
bản cũ, cần import lại. Các client PUT tự viết cũng cần lấy version từ GET.
