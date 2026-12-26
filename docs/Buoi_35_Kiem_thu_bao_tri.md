# Buổi 35 — Kiểm thử bảo trì và bàn giao

## Đối chiếu yêu cầu Excel

Yêu cầu: tạo checklist mẫu bàn giao và bộ ca theo ngày giả lập; so sánh phiếu sự cố do người báo với phiếu định kỳ do job tạo trong lịch sử thiết bị. Nghiệm thu: từ một thiết bị xem được cả hai loại công việc, có demo nhắc hạn và checklist đã hoàn thành.

Đã bổ sung:

- **Danh mục → Lịch sử công việc** trên mỗi thiết bị. Hiển thị cùng một danh sách có phân trang, phân biệt nguồn tạo, trạng thái, người phụ trách và thời điểm.
- Phiếu sự cố có người báo, kết quả sửa và danh sách sự kiện xử lý; phiếu định kỳ có ngày bảo trì và checklist snapshot đã thực hiện.
- API `GET /api/assets/{assetId}/work-history?page=0&size=10`. ADMIN xem toàn bộ; TECH xem công việc được giao và phiếu sự cố mình báo; USER chỉ xem phiếu sự cố mình báo. Giới hạn quyền được áp dụng trước khi đếm và phân trang. Thiết bị đã xóa/không tồn tại trả 404, không đăng nhập trả 401.
- Mẫu checklist tái sử dụng: `docs/mau/Checklist_ban_giao_bao_tri.json` (chu kỳ 30 ngày, hai mục bắt buộc và một mục tùy chọn). Mẫu này là dữ liệu để tạo kế hoạch; mỗi phiếu vẫn lưu bản sao độc lập.
- Kiểm thử ngày giả lập, API/SQL và trình duyệt thật; Postman gồm 26 bước thực hành.

Không thêm migration; lịch sử đọc dữ liệu phiếu và checklist hiện có. Hoàn tất bảo trì không tự chuyển trạng thái thiết bị hoặc đóng phiếu sự cố: hai loại công việc có quy trình riêng.

## Luồng thực hành trên web

1. Đăng nhập ADMIN hoặc TECH có phiếu được giao.
2. Vào **Danh mục**, tìm thiết bị → **Lịch sử công việc**.
3. Đối chiếu thẻ **Sự cố do người báo** với **Bảo trì định kỳ do job tạo**. Mở **Các bước xử lý sự cố** để xem diễn biến; đọc checklist phía dưới phiếu bảo trì để biết mục nào đã làm.
4. Vào **Hộp thư** để xem nhắc hạn. Nếu lịch ở tuần khác, chọn đúng tuần trong **Lịch bảo trì**.
5. Tải lại trang, đăng nhập lại và mở lịch sử để xác nhận dữ liệu vẫn được lưu.

Nếu thiết bị chưa có đủ hai loại phiếu, dùng Postman buổi 35 để chuẩn bị mẫu riêng. Dữ liệu kiểm thử tự động nằm trong database tạm và được xóa sau test, không xuất hiện trên ứng dụng chính.

## Demo Postman bàn giao

Import `docs/postman/Session35.postman_collection.json`. Điền `userEmail/userPassword`, `adminEmail/adminPassword`, `techEmail/techPassword`, `roomCode` (mặc định LAB-A), `baseUrl`.

Chạy 01–26 theo thứ tự:

1. Đăng nhập ba vai trò, tạo **thiết bị riêng mã S35-…** ở trạng thái ACTIVE. Không dùng PC-012 nên không phụ thuộc việc máy đó đang báo hỏng hay đã có phiếu.
2. Tạo kế hoạch mẫu đến hạn sau 3 ngày; quét nhắc hạn theo ngày hiện tại và giao thông báo cho TECH.
3. Chạy job theo ngày đến hạn giả lập rồi chạy lại; xác nhận chỉ một work order của kế hoạch.
4. Thử hoàn tất khi thiếu mục bắt buộc (409); tick hai mục bắt buộc và hoàn tất (204), bỏ qua mục SSD tùy chọn.
5. USER báo sự cố cùng thiết bị; ADMIN phân công; TECH bắt đầu sửa và khôi phục; USER đóng phiếu.
6. ADMIN/TECH xem hai loại công việc; USER chỉ thấy phiếu sự cố của mình. Biến `assetCode` cho biết thiết bị nào cần tìm trên web.

Collection tạo dữ liệu thật và giữ lại để trình bày bàn giao. Mỗi lần chạy toàn bộ tạo thiết bị/kế hoạch mới. API job xử lý **tất cả kế hoạch đến hạn tại ngày giả lập**, không chỉ thiết bị mẫu; dùng môi trường thử khi không muốn đẩy lịch các kế hoạch khác. Không đổi đồng hồ máy/DB. Tham số `asOf` chỉ giả lập ngày xét lịch; created_at/completed_at vẫn ghi thời gian thực.

## Bộ ca theo ngày giả lập

| Ca | Thiết lập / ngày chạy | Kết quả mong đợi |
| --- | --- | --- |
| Ngoài cửa sổ nhắc | Hạn 29/02/2032, chạy 25/02 | Chưa có nhắc hạn |
| Bắt đầu nhắc | Chạy 26/02 (D−3) | Một job nhắc cho TECH |
| Quét lại | Chạy 27/02 | Không nhắc trùng kỳ |
| Chưa đến hạn | Job sinh phiếu chạy 28/02 | Không có phiếu |
| Đúng hạn năm nhuận | Job chạy 29/02 hai lần | Một phiếu, kỳ sau 30/03 |
| Chưa có ngày / tắt | Ngày null hoặc active=false | Không sinh phiếu |
| Checklist bắt buộc | Hoàn tất khi chưa tick | API trả 409, trạng thái giữ nguyên |
| Hoàn tất bàn giao | Tick hai mục bắt buộc | COMPLETED, có timestamp; mục tùy chọn có thể chưa làm |
| Quá hạn nhiều kỳ | Hạn 01/01, chu kỳ 30, chạy 15/03/2032 | Một phiếu hạn cũ, kỳ tiếp 31/03 |
| Qua năm | Hạn 31/12/2032, chu kỳ 1 | Kỳ tiếp 01/01/2033 |
| Nguồn công việc | Cùng thiết bị có sự cố và bảo trì | Phân biệt INCIDENT/CLOSED với PREVENTIVE/COMPLETED |
| Mẫu thay đổi | Sửa checklist mẫu sau khi làm | Checklist lịch sử giữ nội dung cũ |
| Quyền truy cập | ADMIN/TECH/USER/TECH khác | Chỉ thấy đúng phạm vi, kể cả tổng số và phân trang |

## Checklist nghiệm thu bàn giao

- [ ] Chọn đúng thiết bị, TECH và ngày bảo trì.
- [ ] Mẫu có hai mục bắt buộc, một mục tùy chọn; mô tả rõ nội dung cần làm.
- [ ] Nhắc hạn xuất hiện đúng hộp thư TECH, không lặp cho cùng kỳ.
- [ ] Phiếu định kỳ chỉ tạo một lần cho cùng kế hoạch/ngày.
- [ ] Hoàn tất thiếu mục bắt buộc bị từ chối; checklist đủ được lưu COMPLETED.
- [ ] Phiếu sự cố có người báo và các bước CREATED → ASSIGNED → STARTED → RESTORED → CLOSED.
- [ ] Từ thiết bị xem được cả hai loại công việc và kết quả sau refresh.
- [ ] USER/TECH khác không xem được dữ liệu ngoài quyền.
- [ ] Ghi lại mã thiết bị, mã phiếu, người kiểm tra và thời điểm nghiệm thu thực tế; không xuất mật khẩu/token.

Các ô để trống dành cho người bàn giao kiểm tra trực tiếp; kết quả tự động nằm trong minh chứng bên dưới.

## Kiểm thử tái lập và kết quả

```powershell
cd backend
.\mvnw.cmd package
cd ..
powershell -NoProfile -ExecutionPolicy Bypass -File .\backend\Test-Session35.ps1
```

Script dùng database tạm, backend 18105 và tắt hai scheduler để kiểm soát ngày bằng API. Tài khoản/dữ liệu thử được tự dọn. Thêm `-WithUi` để chạy bài Chrome/Playwright thật (`frontend/tests/session35.mjs`), Vite cổng 15175 với `API_PROXY_TARGET=http://127.0.0.1:18105`. Nếu giao diện chính đang chạy, Vite thử cần `--bypass-lock` cùng cổng riêng. Đặt `PLAYWRIGHT_MODULE` nếu module không nằm trong dự án.

Ngày 25/12/2026: **16 nhóm API/SQL/giao diện thật đạt**, gồm hai demo yêu cầu. Maven package: 46 kiểm thử đạt, 9 kiểm thử tích hợp có điều kiện bỏ qua; PostgreSQL được kiểm thử riêng qua script. Frontend type-check/build thành công. Postman được kiểm tra JSON/cú pháp script, chưa chạy trong ứng dụng Postman.

Minh chứng: `docs/kiem-thu/Buoi_35_ket_qua.json`, ảnh `docs/kiem-thu/Buoi_35_giao_dien.png`. Ảnh minh họa dữ liệu database tạm; không phải dữ liệu của tài khoản thực tập chính.
