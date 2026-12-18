# Cubix

Ứng dụng Android viết bằng Flutter, giao diện nổi khối (neo-brutalist) cùng kiểu Booknew.
Thanh dock dưới cùng có 3 mục:

- **Web**: trình duyệt nhiều tab, chặn quảng cáo kiểu Brave (luật chặn theo tên miền + ẩn phần tử quảng cáo,
  chặn popup và tự chuyển trang, có thể tắt riêng từng trang, cập nhật thêm danh sách tên miền từ mạng).
- **Macro**: thư viện phim. Tủ phim (số tập, tiến độ xem, yêu thích), Kho tiện ích (thêm kho từ link GitHub),
  Nguồn của tôi (ghim, quản lý, kiểm tra nguồn), nhập macro `.zip`. Trình phát mp4/HLS có nhớ vị trí xem.
- **Music**: để trống.

## Trạng thái

Mã nguồn **chưa được biên dịch hay chạy thử** (môi trường viết không có Flutter SDK). Lần build đầu tiên trên
GitHub Actions có thể báo lỗi biên dịch cần sửa. Xem `flutter analyze` trong bước "Kiểm tra mã Dart".

## Kotlin

Chỉ có 2 tệp Kotlin, nằm trong `android_native/`, đều đánh dấu `[KOTLIN-IOS-1]`:
`ExtRuntime.kt` (chạy script JS của nguồn phim, cần `fetch` đồng bộ) và `MainActivity.kt` (đăng ký kênh).
Chi tiết để viết lại cho iOS ở `android_native/GHI_CHU_IOS.md`.

## Build APK

Workflow `.github/workflows/build-apk.yml` chỉ chạy khi bấm tay (Actions > Build Cubix APK > Run workflow).
APK nằm ở mục Artifacts của lần chạy.

## Nguồn phim mẫu

`macro_yanhh3d/` (và `macro_yanhh3d.zip`) là macro cho yanhh3d.ee; `macro_mau/` là gói mẫu (nén `plugin.json` + thư mục `src/` thành `.zip` rồi dùng "Nhập macro").
Đây chỉ là khung minh họa, selector phải sửa theo trang thật.
