// Trình phát của trang nằm trong iframe, không có link mp4/m3u8 sẵn trong HTML.
// Script trả về trang tập phim với type "embed": app sẽ chạy ẩn trang này trong
// một WebView không hiện ra, bắt link video thật (m3u8/mp4), rồi phát bằng trình
// phát riêng trong giao diện của app. Nếu không bắt được mới mở trang gốc.
// Các lựa chọn 4K / 2K / 1080p / máy chủ (VIETSUB, Thuyết minh, V1, V2) app tự
// đọc từ trang và hiện ở ô phát phim.
function execute(url) {
    return Response.success({url: url, type: "embed"});
}
