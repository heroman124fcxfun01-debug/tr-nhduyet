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

## macro/youtube_kara (YouTube + lời bài hát)
Giao diện tìm kiếm/trang chủ tự vẽ bằng Flutter: `kara_feed.dart` mở một WebView ẩn tới m.youtube.com và gọi
lệnh nội bộ của trang để lấy danh sách; `kara_screen.dart` vẽ danh sách; `kara_player.dart` phát bằng trang xem
YouTube thật (chỉ giữ khung video), điều khiển và lời do Flutter vẽ; `kara_lyrics.dart` lấy lời ở lrclib.net.
Vào từ menu ⋯ của mục YouTube. Không có Kotlin, không cần đăng nhập.

## macro/youtube/yt_tools.dart (tải video, lồng tiếng)
- Vuốt xuống trên khung video (trang xem) → thu nhỏ thành cửa sổ nổi (`_swipeJs` trong youtube_view.dart gọi `ytMin`).
- Tải video: lấy link bằng youtube_explode_dart (kiểu androidVr/ios), tải vào mục Tải xuống chung (`DownloadCenter.startStream`).
- Lồng tiếng: lấy phụ đề (tự dịch sang tiếng Việt nếu cần), đọc bằng giọng TTS của máy theo giây của video, tiếng gốc nhỏ lại.

## macro/youtube/yt_player.dart (trình phát YouTube nổi)
Bấm video trong trang YouTube → mở `YtPlayer` (WebView riêng, trang xem YouTube thật) nổi trên cả app.
Kéo xuống trên khung video → cửa sổ thu nhỏ đi theo ngón tay (video phát liền, không tải lại), trang YouTube phía sau lướt tiếp.
Bấm cửa sổ nhỏ → mở lớn lại. Nút Back khi đang mở lớn = thu nhỏ (`YtPlayer.onBack`, gọi từ `Shell._onBack`).
Thanh trên có lồng tiếng, tải video, đóng. Đặt trong `main.dart` cạnh `MacroMiniHost`.

Ghi chú học từ cách làm của app KaraTool (chỉ học cách làm, code tự viết): khung video thu nhỏ dùng CSS đặt `.player-container` cố định
(không ép thẻ video); phụ đề lồng tiếng lấy ngay trong trang (cookie của trang), thử địa chỉ phụ đề trước rồi mới nhờ chính trình phát tải.

Dock mới: `DockId` (YouTube, Nhạc, Duyệt web, Tủ phim, Cài đặt) trong `core/widgets/floating_nav.dart`; bấm mục thì mở dock phụ (công cụ của mục) thay chỗ dock chính,
dock chính thu thành một nút bên phải; nút nhỏ bên trái dock chính mở lại dock phụ. Trang đổi mục trượt bằng `core/widgets/slide_stack.dart`.
Trang chủ (trang tab trống của Web, `web/start_page.dart`): thẻ YouTube xem gần nhất, tủ phim xem tiếp, ô tìm kiếm, yêu thích nhỏ.


## music (thư viện riêng + 5 nền tảng)
Không có Kotlin. Phát bằng `video_player` (ExoPlayer, phát được tệp âm thanh), nghe nền mượn thông báo của `core/bg_audio.dart`
(`BgAudio.external` / `showExternal` / `stopExternal`; trang web phát tiếng thì `onWebAudio` làm nhạc nhường chỗ).
- `music_models.dart` — `Track` (mọi nguồn quy về một kiểu), `MusicPlaylist`, danh sách nguồn (`kMusicSrcs`).
- `music_store.dart` — `MusicStore`: bài đã biết, thư viện riêng (`saved`), danh sách phát, tải xuống; lưu JSON `music_library.json`.
  Tải dùng lại `DownloadCenter` (thư mục con `Nhạc`); chỉ bài YouTube và link âm thanh trực tiếp mới tải được (`Track.canDownload`).
- `music_yt.dart` — YouTube: tìm, lấy link âm thanh, đọc danh sách phát, ghép bài chỉ có thông tin với bản YouTube.
- `music_player.dart` — `MusicPlayer`: hàng đợi, ngẫu nhiên/lặp, phát nền. Bài Spotify/Zing/SoundCloud/Deezer chỉ là thông tin:
  khi phát, app tìm bản YouTube tương ứng (lưu vào `Track.matchId`).
- `music_platforms.dart` — `kMusicPlatforms` (YouTube Music, Spotify, Zing MP3, SoundCloud, Deezer) và `PlatformPage`: trang web của
  nền tảng trong app (người dùng tự đăng nhập), nút Đồng bộ chạy JS (`_listJs`, `_scrapeJs`) đọc link danh sách phát và các bài rồi
  đưa vào thư viện. Cách đọc dựa vào mẫu link (`trackHref`, `artistHref`) hoặc bộ chọn CSS nên trang đổi cấu trúc thì chỉnh ở đây.
- `music_widgets.dart` — dòng bài hát, nút lưu / tải, thanh phát nhỏ, màn đang phát. `music_screen.dart` — màn chính.
