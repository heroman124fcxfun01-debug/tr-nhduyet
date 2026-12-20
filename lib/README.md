# Cấu trúc mã nguồn

Ba mục chính của app, mỗi mục một thư mục riêng, không import chéo ruột vào nhau
(chỉ dùng chung qua `core/`):

- `features/web/` — **Web**: trình duyệt (tab, thanh địa chỉ, chặn quảng cáo, tải xuống, quyền theo trang).
- `features/macro/` — **Macro**:
  - `macro_hub_screen.dart` — khung chung của Macro (thanh dock, chọn Tủ phim / Nguồn trang / YouTube).
  - `macro_mini.dart` — cửa sổ phát nổi dùng chung.
  - `library/` — **Tủ phim và Nguồn trang**: kho, nguồn VBook `.zip`, chi tiết phim, trình phát.
  - `youtube/` — **YouTube**: trang xem, thư viện bộ sưu tập, đồng bộ.
- `features/music/` — **Music** (chưa làm).
- `features/settings/` — màn cài đặt chung.
- `core/` — phần dùng chung: giao diện kính (`widgets/`, `theme/`), âm thanh nền, điều khiển video, đo khung hình.

Quy tắc khi sửa: lớp chồng nhau trong `Stack` phải có `key` cố định (thêm/bớt lớp mà không có khóa
sẽ làm dựng lại cả màn và hiệu ứng chạy hai lần).
