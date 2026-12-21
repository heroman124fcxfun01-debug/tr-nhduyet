# Cấu trúc mã nguồn

Ba mục chính của app, mỗi mục một thư mục riêng. Còn vài chỗ dùng chung giữa Web và Macro
(`web/web_state.dart`, `web/adblock.dart` được Macro dùng; `macro/library/macro_store.dart` được Web dùng để sao lưu):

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

## macro/youtube_native (bản thử)
YouTube không qua WebView: `yt_native_service.dart` lấy dữ liệu bằng gói `youtube_explode_dart`
(tìm kiếm, gợi ý, luồng phát), `yt_native_screen.dart` là danh sách tìm kiếm, `yt_native_player.dart`
phát bằng `video_player`. Vào từ menu ⋯ của mục YouTube → "YouTube bản thử (mới)". Chạy song song với
mục YouTube cũ, chưa thay thế. Không có Kotlin.
