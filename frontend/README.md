# Frontend — Buổi 5

Vue 3 và TypeScript, khởi tạo bằng create-vue 3.24.0.

## Chạy ứng dụng

Mở terminal tại thư mục frontend.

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
- Dữ liệu mẫu gồm 6 máy ở LAB-A, LAB-B và LAB-C.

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

Tài liệu chính thức https://vuejs.org/guide/quick-start.html
