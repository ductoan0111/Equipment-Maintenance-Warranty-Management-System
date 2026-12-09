# Frontend — Vue và kết nối API buổi 10

Vue 3 và TypeScript, khởi tạo bằng create-vue 3.24.0.

## Chạy ứng dụng

Chạy PostgreSQL và backend trước theo README ở thư mục gốc. Mở terminal khác tại thư mục frontend.

```powershell
npm.cmd install
npm.cmd run dev
```

Mở địa chỉ localhost được Vite in ra.

## Kiểm tra

```powershell
npm.cmd run type-check
npm.cmd run build
```

## Nội dung thực hành

- App.vue dùng ref lưu ô tìm mã, phòng và trạng thái đang chọn.
- v-model liên kết dữ liệu nhập với ref.
- computed lọc danh sách khi người dùng nhập hoặc đổi bộ lọc.
- AssetList.vue nhận danh sách qua props có kiểu Asset[] và dùng v-for hiển thị từng máy.
- types/asset.ts định nghĩa interface Asset và union type AssetStatus.
- Danh sách lấy bằng fetch('/api/assets'), không còn dữ liệu mẫu viết trong Vue.
- Vite chuyển tiếp /api tới http://127.0.0.1:8080. Nếu thay đổi vite.config.ts, khởi động lại Vite.
- ACTIVE/REPORTED/MAINTENANCE được đổi thành nhãn tiếng Việt. roomCode ánh xạ sang trường room của giao diện.
- Có trạng thái tải, database rỗng, lỗi và nút thử lại. Mỗi yêu cầu có giới hạn chờ 15 giây.
- Nút Tải lại lấy dữ liệu mới nhưng giữ bộ lọc; Đặt lại chỉ xóa bộ lọc.
- Bản build triển khai cần web server chuyển tiếp /api tới backend; proxy Vite ở đây dùng khi phát triển.

## Các tình huống tự kiểm

| Thao tác | Kết quả kỳ vọng |
| --- | --- |
| Mở trang | 6 máy |
| Gõ PC-012 | Một máy PC-012 |
| Gõ pc-012, có khoảng trắng đầu/cuối | Một máy PC-012 |
| Chọn LAB-B, tìm kiếm trống | PC-013 và PC-014 |
| LAB-B và Hoạt động | PC-014 |
| Gõ mã không tồn tại | Thông báo không tìm thấy thiết bị |
| Nhấn Đặt lại | 6 máy, các bộ lọc trống |

Tìm kiếm theo một phần mã, kết hợp đồng thời các bộ lọc phòng và trạng thái.

Các con số trên ứng với dữ liệu dev ban đầu. Kiểm tra thêm: tắt backend rồi Tải lại phải hiện lỗi; bật lại và Thử lại phải lấy lại danh sách. Đổi tên thiết bị trong database rồi Tải lại phải thấy tên mới. Phản hồi API items=[] phải hiện “Chưa có thiết bị trong hệ thống”, khác trường hợp bộ lọc không khớp.

Tài liệu chính thức https://vuejs.org/guide/quick-start.html
