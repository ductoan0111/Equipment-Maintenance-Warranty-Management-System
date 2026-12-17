# Buổi 27 — Xuất linh kiện trong giao dịch

TECH được giao phiếu đang IN_PROGRESS có thể xuất linh kiện để sửa nội bộ.
POST /api/tickets/{ticketId}/parts, Bearer token của TECH, JSON:

```json
{"partId":"UUID linh kiện","quantity":1,"note":"Thay RAM hỏng"}
```

Thành công trả 201 với id nhật ký, movementId, remainingStock và unitPrice.
GET cùng đường dẫn xem nhật ký thay thế (ADMIN, TECH được giao hoặc người báo).
Thiếu hàng/sai trạng thái trả 409, sai quyền 403, số lượng sai 400, ID không có 404.

Tạo linh kiện và nhập 5 RAM qua giao diện buổi 26. Tạo phiếu, phân công TECH,
bắt đầu sửa như buổi 24. Gửi API xuất 1: tồn còn 4, có chứng từ OUT và nhật ký.
Gửi xuất 6: bị từ chối, tồn vẫn 4, không thêm chứng từ hoặc nhật ký.
Form xuất linh kiện trên web thuộc buổi 29; buổi này thực hành qua API/script.

Service khóa phiếu rồi khóa linh kiện bằng FOR UPDATE. Trừ tồn, ghi chứng từ
OUT và part_replacements nằm trong cùng transaction. Lỗi ở bất kỳ bước nào
hoàn tác toàn bộ. Không thay đổi trạng thái phiếu hoặc hạn SLA khi xuất.

Đơn giá xuất lấy từ lần nhập mới nhất tại thời điểm xuất, được lưu trên chứng từ
OUT. Đây là quy ước giá nhập gần nhất, không phải FIFO hay bình quân gia quyền.
Client không quyết định đơn giá. Nhật ký liên kết phiếu với chứng từ duy nhất.
Migration V14 tạo part_replacements. Chống gửi lại bằng request_id thuộc buổi 28.

Kiểm thử: powershell -NoProfile -ExecutionPolicy Bypass -File .\backend\Test-Session27.ps1
Database thử riêng, cổng 18097 và tự dọn. Bao gồm chèn lỗi có chủ đích ở bước
ghi nhật ký để xác nhận tồn và chứng từ đều rollback; không tác động database chính.

Kết quả: 7 nhóm API/SQL đạt (bao gồm rollback cưỡng bức), 37 unit test đạt; 9 integration test có điều kiện bỏ qua. Backend build thành công. Buổi 27 không bổ sung giao diện xuất kho.
