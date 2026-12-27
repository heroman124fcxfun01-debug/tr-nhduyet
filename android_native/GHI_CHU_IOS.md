# Mã Kotlin cần làm lại khi lên iOS

Toàn bộ mã Kotlin của app nằm trong thư mục này. Tìm mọi chỗ (cả bên Dart):

    grep -rn "KOTLIN-IOS" lib android_native .github

| Nhãn | Việc | Tệp Kotlin | Kênh và lệnh | Nơi Dart gọi | Trên iOS nếu chưa viết Swift |
|---|---|---|---|---|---|
| KOTLIN-IOS-1 | Chạy nguồn phim (macro) kiểu VBook, tải trước trang; chặn tiện ích đụng cookie trang tài khoản (Google, YouTube...) | MainActivity.kt, ExtRuntime.kt | `cubix/ext`: `run`, `prefetch` | lib/features/macro/macro_store.dart | **Nguồn phim không chạy được**, phải viết Swift |
| KOTLIN-IOS-8 | Tìm video, lấy luồng YouTube bằng NewPipeExtractor; danh sách luồng để tải, phụ đề, bình luận | YtExtract.kt | `cubix/newpipe`: search, more, suggest, trending, prefetch, streams, subtitles, comments, moreComments, replies | lib/features/macro/youtube/yt_native_player.dart, yt_tools.dart, yt_subs.dart, yt_comments.dart | Thư viện Java, iOS không chạy được: phải dùng cách khác |
| KOTLIN-IOS-9 | Trình phát YouTube và Nhạc riêng (Media3): phát nền, thông báo (mục Nhạc có nút bài trước / bài sau), vẽ hình vào Texture | YtPlayer.kt | `cubix/ytplayer`: open (kèm music, title, artist, art), play, pause, seek, speed, volume, stop; `cubix/ytplayer/events` (có cả lệnh next / prev) | lib/core/native_player.dart, lib/features/macro/youtube/yt_native_player.dart, lib/features/music/ytm/ytm_player.dart | Viết lại bằng AVPlayer + MPNowPlayingInfoCenter; tải luồng gửi đúng kiểu NewPipe (POST, range/rn, User-Agent theo trình) |
| KOTLIN-IOS-2 | Đọc tổng byte đã tải để hiện tốc độ mạng | NetSpeed.kt (đăng ký trong MainActivity.kt) | `cubix/net`: `rx` | lib/core/net_speed.dart | Không hiện tốc độ (chấm tốc độ tự ẩn), có thể viết Swift đọc `getifaddrs` |
| KOTLIN-IOS-5 | Đồng bộ YouTube chạy nền: dịch vụ hiện thông báo, giữ app sống khi xuống nền | SyncBg.kt | `cubix/syncbg`: show(text), stop | không có | iOS không có dịch vụ nền tương đương: chỉ đồng bộ khi mở app (hoặc BGAppRefreshTask) |
| KOTLIN-IOS-4 | Xin tần số quét cao nhất của màn hình (90/120Hz) | MainActivity.kt | không có kênh | không có (tự chạy khi mở app) | Bật bằng `CADisableMinimumFrameDurationOnPhone` trong Info.plist, không cần Swift |
| KOTLIN-IOS-6 | Hình trong hình: thu cả cửa sổ app thành khung nhỏ nổi | MainActivity.kt | `cubix/pip`: enter, background (iOS không cần); gọi ngược `changed` | lib/features/web/web_screen.dart (_pip), lib/features/macro/youtube/yt_native_player.dart | Dùng `allowsPictureInPictureMediaPlayback` của WKWebView, không cần Swift |
| KOTLIN-IOS-7 | Chặn chụp màn hình và ẩn khung xem gần đây khi mở tab riêng tư | MainActivity.kt | `cubix/secure`: set(bool) | lib/core/secure_screen.dart | Phủ lớp mờ lên cửa sổ khi app mất focus (AppDelegate.swift, applicationWillResignActive) |

Chạy ngầm (KOTLIN-IOS-3, 5, 9): chỉ giữ khi đang phát. Tạm dừng quá 3 phút
thì dịch vụ tự tắt; vuốt tắt hoặc đóng app là tắt ngay. Đồng bộ chỉ chạy nền
30 giây. Bản iOS giữ đúng quy tắc này.

Ghi chú: script nguồn gọi `fetch` đồng bộ. Android làm được nhờ cầu
`JavascriptInterface` của WebView. Trên WKWebView không có cầu đồng bộ tương
đương; hướng có thể thử (chưa kiểm chứng) là dùng `prompt()` và xử lý trong
`WKUIDelegate`.

Trình duyệt Web, chặn quảng cáo và trình phát phim đều viết bằng Dart/Flutter,
không dính Kotlin.

## Quy ước khi thêm mã Kotlin

- Chỉ viết khi Flutter không làm được, và báo cho chủ dự án mỗi lần viết.
- Đặt trong `android_native/`, bọc bằng `//region [KOTLIN-IOS-n] ...` và
  `//endregion`, ghi `// [KOTLIN-IOS-n]` ở chỗ Dart gọi.
- Thêm một dòng vào bảng trên; tệp mới thì thêm lệnh `cp` trong workflow.
