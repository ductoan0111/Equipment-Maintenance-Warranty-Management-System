# Buổi 30 — Nghiệm thu luồng sửa chữa

## Mục tiêu và kết quả

Đối chiếu kế hoạch 60 buổi, dòng buổi 30: chạy từ báo hỏng PC-012 đến đóng phiếu
sau khi thay RAM; hồi quy thiếu hàng/gửi lại; lưu mã phiếu, tồn trước/sau và lịch sử máy.

Đã chạy thành công 12 nhóm kiểm thử API/SQL bằng `backend/Test-Session30.ps1`.
Minh chứng máy đọc được lưu tại `docs/kiem-thu/Buoi_30_ket_qua.json`, gồm thời điểm
chạy, ID máy/phiếu/linh kiện/yêu cầu, chứng từ xuất, lịch sử trạng thái, lịch sử
thay thế, tổng chi phí và từng kiểm tra đạt.

Luồng: NEW → IN_PROGRESS → PENDING_CONFIRMATION → CLOSED.
Máy: ACTIVE → REPORTED → MAINTENANCE → ACTIVE.
Nhập 5 RAM giá 100.000 đồng/thanh, xuất 1, gửi lại vẫn chỉ có một lần xuất.
Tồn trước 5, tồn sau 4; chi phí linh kiện phiếu 100.000 đồng.

Thiếu hàng (xuất 6) trả 409 và không tạo chứng từ, nhật ký hay kết quả yêu cầu;
sai TECH trả 403. Đổi nội dung cùng mã trả 409. Chỉ người báo được đóng phiếu.
Sau đóng phiếu, gửi lại mã cũ trả kết quả cũ, nhưng yêu cầu xuất mới bị từ chối.
Lịch sử đủ CREATED, ASSIGNED, STARTED, RESTORED, CLOSED; dữ liệu thay RAM vẫn còn.

Các kiểm tra chạy trên database tạm độc lập, tự xóa sau chạy. Seed PC-012 vốn
REPORTED được đặt ACTIVE **chỉ trong database thử** trước khi báo hỏng; không sửa
PC-012 hay tồn RAMTEST trong database đang sử dụng. Các ID trong minh chứng là
ID thử, không dùng để tìm phiếu trong ứng dụng thật sau khi database thử được dọn.
Không phát hiện lỗi chặn luồng trong các trường hợp đã chạy; không thay đổi mã
nghiệp vụ buổi 29. Chưa nghiệm thu toàn bộ luồng bằng thao tác UI với tài khoản thật.

## Thực hành trên giao diện

1. ADMIN nhập 5 RAM và kiểm tra tồn. PC-012 phải đang hoạt động; nếu có phiếu cũ,
   xử lý đúng luồng và để người báo đóng phiếu, không sửa trạng thái trực tiếp bằng SQL.
2. USER → Báo hỏng và phiếu của tôi → chọn PC-012 → gửi mô tả lỗi RAM.
3. ADMIN → Phân công phiếu → giao TECH.
4. TECH → Phiếu được giao → Bắt đầu sửa nội bộ → Linh kiện và chi phí.
5. Chọn RAM, xuất 1 và ghi chú. Kiểm tra còn 4, có lịch sử chi phí 100.000 đồng.
6. TECH điền kết quả sửa, bấm Khôi phục hoạt động.
7. USER báo phiếu ban đầu xác nhận đóng. Đối chiếu phiếu đã đóng, máy hoạt động,
   lịch sử máy giữ lần thay RAM. Nếu máy có lịch sử cũ, tổng máy gồm cả các lần trước.

## Postman

Import `docs/postman/Session30.postman_collection.json` (21 request).
Trong Variables điền userEmail/userPassword, adminEmail/adminPassword,
techEmail/techPassword. Không cần tự nhập ticketId/partId/token: collection lấy
tự động từ các phản hồi. Giữ assetCode=PC-012, chạy Runner từ 01 đến 21.

Collection tạo linh kiện thử riêng mã 000-S30-…, nhập 5, xuất 1 rồi đóng phiếu.
Đây là thao tác thật trên baseUrl, nên không chạy đè phiếu đang xử lý. Bước 04
kiểm tra PC-012 ACTIVE trước khi thay đổi dữ liệu. Khi kiểm tra thất bại, Runner
dừng: xem lỗi và trạng thái đã thực hiện; không bấm lại bước 06 nhập kho vì sẽ
nhập thêm 5. Nếu danh mục hơn 50 dòng và không tìm thấy RAM, chỉnh partsPage,
tiếp tục từ bước kiểm tra tồn. Không chạy lại từ đầu khi phiếu trước còn mở.

Kỳ vọng: thiếu hàng 409 là đạt; xuất và gửi lại 201 với cùng chứng từ; tồn vẫn 4;
khôi phục/đóng phiếu 204; lịch sử đủ năm bước và chi phí phiếu mới 100.000 đồng.
Runner chạy tuần tự, không thay thế kiểm thử đồng thời buổi 28.

## Chạy hồi quy tự động

Mở Docker Desktop; ở thư mục gốc dự án:

```powershell
docker compose up -d --wait postgres
powershell -NoProfile -ExecutionPolicy Bypass -File .\backend\Test-Session30.ps1
```

Script dùng JAR trong backend/target; nếu mã backend thay đổi, chạy
`cd backend` rồi `./mvnw.cmd package` trước. Cổng kiểm thử 18100.
File JSON minh chứng được cập nhật sau khi toàn bộ 12 kiểm tra đạt; nếu lần chạy
mới lỗi thì file cũ vẫn thuộc lần thành công trước, cần đối chiếu executedAt.
Kiểm thử này dùng HTTP và SQL thật, không phải API giả lập. Collection Postman
đã kiểm tra cấu trúc JSON/cú pháp script; chưa chạy trực tiếp trong ứng dụng Postman.
