# Buổi 29 — Giao diện sửa chữa và chi phí linh kiện

Theo kế hoạch: chọn linh kiện, số lượng, ghi chú gắn với phiếu được giao;
tính số lượng × đơn giá lúc xuất và hiển thị theo thiết bị. Mẫu nghiệm thu:
một máy có hai phiếu thay linh kiện, đủ hai lần thay và tổng tiền đúng.

## Thao tác trên web

1. ADMIN nhập kho tại **Linh kiện và tồn kho**. Đơn vị điền “thanh”, “cái”…
2. USER báo hỏng; ADMIN giao phiếu cho TECH.
3. TECH đăng nhập → **Phiếu được giao** → **Bắt đầu sửa nội bộ**.
4. Bấm **Linh kiện và chi phí — mã máy**, chọn linh kiện, số lượng, ghi chú.
5. Bấm **Xuất linh kiện cho phiếu này**. Tồn và lịch sử chi phí được tải lại.
6. Khôi phục thiết bị và để người báo xác nhận đóng phiếu. Tạo phiếu thứ hai
   trên cùng thiết bị, giao TECH rồi bắt đầu sửa và thay linh kiện lần nữa.
7. Xem bảng chi phí: mỗi lần xuất có mã phiếu, số lượng, giá lúc xuất,
   thành tiền, thời điểm và ghi chú. Tổng là chi phí linh kiện, không gồm công sửa.

Ví dụ: phiếu một xuất 1 × 100.000; phiếu hai xuất 2 × 200.000 → 500.000 VND.
Đổi giá nhập sau đó không đổi giá xuất đã ghi. Các phiếu đã đóng vẫn nằm trong lịch sử.
ADMIN xem toàn bộ phiếu của máy. TECH chỉ xem tổng và lịch sử các phiếu của máy
được giao cho mình; giao diện ghi rõ phạm vi, không lộ phiếu của TECH khác.

Nút xuất bị khóa khi đang gửi, số lượng không nguyên/dương hoặc vượt tồn đang hiển thị.
Backend kiểm tra lại tồn thực tế. Sau thành công form được xóa để tránh bấm nhầm lần nữa.
Nếu mất kết nối, giữ nguyên trang và bấm **Gửi lại cùng lần xuất**. Form giữ
requestId và nội dung cũ; không trừ kho thêm. Yêu cầu chờ chỉ giữ trong bộ nhớ trang,
không khôi phục sau reload/đăng xuất: nếu đã rời trang, kiểm tra chứng từ trước khi xuất mới.

## API và Postman

- API xuất và lịch sử phiếu giữ nguyên buổi 27–28.
- GET `/api/tickets/{ticketId}/parts/asset-costs`: tổng và từng dòng chi phí của máy,
  scope ALL cho ADMIN hoặc ASSIGNED cho TECH, dùng BigDecimal ở backend.
- Import `docs/postman/Session29.postman_collection.json`, điền techEmail,
  techPassword, ticketId và partCode. Chạy 01–09. Bước 03 xuất thật 1 linh kiện.
- Bước 09 kiểm tra tổng dòng; có thể điền expectedAssetTotal để so với mẫu.
  Để thử phiếu khác, đổi ticketId, xóa requestId và chạy lượt mới. Không đổi
  requestId khi chỉ gửi lại yêu cầu cũ. Không lưu mật khẩu/token vào Git.

## Kiểm thử

`powershell -NoProfile -ExecutionPolicy Bypass -File .\backend\Test-Session29.ps1`

Script dùng database riêng, cổng 18099 và tự dọn: hai phiếu cùng máy, hai giá nhập,
gửi lại không tạo thêm dòng, tổng 500.000, tồn đúng, giới hạn quyền và phiếu không tồn tại.

`frontend/tests/session29.mjs` chạy Playwright với API giả lập trên Vite preview
(mặc định http://127.0.0.1:15173, có thể đặt UI_BASE_URL). Cần Playwright và Chrome;
có thể đặt PLAYWRIGHT_MODULE trỏ package đã có. Kiểm tra số lượng vượt tồn,
mất kết nối/gửi lại cùng mã, tổng hai phiếu, xóa form và chiều rộng mobile 390px.
API giả lập không tác động dữ liệu thật. Frontend build dùng `npm.cmd --prefix frontend run build`.

Kết quả: 8 nhóm API/SQL đạt; kiểm thử giao diện giả lập đạt; frontend type-check
và build đạt; backend package đạt với 37 unit test, 9 integration test có điều
kiện được bỏ qua (API/SQL được kiểm tra riêng bằng script ở trên).
