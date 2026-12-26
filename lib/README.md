# Cấu trúc mã nguồn

Ba mục chính của app, mỗi mục một thư mục riêng. Còn vài chỗ dùng chung giữa Web và Macro
(`web/web_state.dart`, `web/adblock.dart` được Macro dùng; `macro/library/macro_store.dart` được Web dùng để sao lưu):

- `features/web/` — **Web**: trình duyệt (tab, thanh địa chỉ, chặn quảng cáo, tải xuống, quyền theo trang).
- `features/macro/` — **Macro**:
  - `macro_hub_screen.dart` — khung chung của Macro (thanh dock, chọn Tủ phim / Nguồn trang / YouTube).
  - `macro_mini.dart` — cửa sổ phát nổi dùng chung.
  - `library/` — **Tủ phim và Nguồn trang**: kho, nguồn VBook `.zip`, chi tiết phim, trình phát.
  - `youtube/` — **YouTube**: trang xem, thư viện bộ sưu tập, đồng bộ.
- `features/music/` — **Music**: thư viện riêng + 5 mục nền tảng (xem mục "music" bên dưới).
- `features/settings/` — màn cài đặt chung.
- `core/` — phần dùng chung: giao diện kính (`widgets/`, `theme/`), âm thanh nền, điều khiển video, đo khung hình.

Quy tắc khi sửa: lớp chồng nhau trong `Stack` phải có `key` cố định (thêm/bớt lớp mà không có khóa
sẽ làm dựng lại cả màn và hiệu ứng chạy hai lần).

## macro/youtube (mục YouTube)
`yt_native.dart` là giao diện (trang chủ, tìm kiếm, trang xem, thư viện tài khoản), `yt_native_player.dart`
giữ trạng thái; luồng video lấy và phát bằng Kotlin (NewPipeExtractor + Media3, [KOTLIN-IOS-8], [KOTLIN-IOS-9]).
`yt_channel.dart` + `yt_channel_api.dart`: trang kênh và danh sách phát, đọc InnerTube `WEB` với tư cách khách
(**không phải API chính thức**). `yt_library_page.dart` + `yt_library.dart`: bộ sưu tập riêng, video đã tải,
đồng bộ (`yt_sync.dart`, `yt_bg.dart` chạy trong trang youtube.com ẩn của `yt_account.dart`), Karaoke.
`yt_tools.dart`: lưu vào bộ, tải video (youtube_explode_dart) và lồng tiếng. `yt_player.dart`: khung phát web
nổi, nay chỉ dùng cho lồng tiếng vì cần phụ đề lấy ngay trong trang. Bình luận, thả like: nút "Mở trên web".

## macro/youtube_kara (YouTube + lời bài hát)
Giao diện tìm kiếm/trang chủ tự vẽ bằng Flutter: `kara_feed.dart` mở một WebView ẩn tới m.youtube.com và gọi
lệnh nội bộ của trang để lấy danh sách; `kara_screen.dart` vẽ danh sách; `kara_player.dart` phát bằng trang xem
YouTube thật (chỉ giữ khung video), điều khiển và lời do Flutter vẽ; `kara_lyrics.dart` lấy lời ở lrclib.net.
Vào từ trang Thư viện của mục YouTube. Không có Kotlin, không cần đăng nhập.

Dock mới: `DockId` (YouTube, Nhạc, Duyệt web, Tủ phim, Cài đặt) trong `core/widgets/floating_nav.dart`; bấm mục thì mở dock phụ (công cụ của mục) thay chỗ dock chính,
dock chính thu thành một nút bên phải; nút nhỏ bên trái dock chính mở lại dock phụ. Trang đổi mục trượt bằng `core/widgets/slide_stack.dart`.
Trang chủ (trang tab trống của Web, `web/start_page.dart`): thẻ video YouTube xem gần nhất, tủ phim xem tiếp, ô tìm kiếm, yêu thích nhỏ.


## music (YouTube Music + nhạc trên máy)
YouTube Music là chính: `ytm/` gọi thẳng InnerTube `WEB_REMIX` (**không phải API chính thức**), phát tiếng bằng
trình phát Media3 chung với mục YouTube (Kotlin `[KOTLIN-IOS-9]`), đồng bộ thư viện / thích / playlist với
tài khoản. Nhạc trên máy (thư viện riêng) vẫn như cũ, nghe nền mượn thông báo của `core/bg_audio.dart`.
- `ytm/ytm_client.dart`, `ytm_parser.dart`, `ytm_models.dart`, `ytm_sign.dart`: gọi và đọc InnerTube.
- `ytm/ytm_session.dart`: cookie đăng nhập (mã hoá, flutter_secure_storage).
- `ytm/ytm_store.dart`: thư viện tài khoản, bài đã thích; `ytm/ytm_player.dart`: hàng đợi và phát.
- `ytm/ytm_views.dart` (trang), `ytm_widgets.dart` (mảnh chung), `ytm_now_playing.dart`, `ytm_nav.dart`.
- `music_models.dart`: `Track`, `MusicPlaylist`, danh sách nguồn.
- `music_store.dart`: thư viện riêng, danh sách phát, nghe gần đây, tải xuống; lưu `music_library.json`.
- `music_yt.dart`: YouTube cho mục Thư viện và màn YouTube tự vẽ (youtube_explode, **không phải API chính thức**).
- `music_player.dart`: hàng đợi chung. Deezer phát đoạn thử 30 giây; YouTube Music / Spotify / SoundCloud
  phát trong trình phát nhúng (`embed`, `EmbedBridge`).
- `online/platform_api.dart`: chỉ gọi API chính thức (Deezer không cần khóa; YouTube Data API, Spotify Web API,
  SoundCloud API cần khóa người dùng nhập) và oEmbed cho link dán vào.
- `online/embed_player.dart`: trình phát chính thức trong WebView. Trang chứa đặt gốc `https://com.cubix.cubix`
  (YouTube bắt buộc Referer). YouTube tạm dừng khi rời mục Music hoặc app xuống nền.
- Trang web nhạc (Zing, NCT, Spotify, YouTube Music web) đã bỏ; trình phát nhúng chỉ còn cho bài đã lưu từ trước.
- Tải về: chỉ link âm thanh trực tiếp, tìm kiếm YouTube, "Tải về máy" của bài YouTube Music, và bài SoundCloud
  có `downloadable`.

## Độ mượt
Đối tượng báo thay đổi liên tục (trình phát, kho nhạc) thì dùng `core/widgets/select.dart` thay cho
`ListenableBuilder` để chỉ vẽ lại khi giá trị cần dùng đổi. `DownloadCenter` báo tối đa 5 lần mỗi giây.
Ảnh mạng nên đặt `cacheWidth` / `cacheHeight` theo cỡ hiển thị.
