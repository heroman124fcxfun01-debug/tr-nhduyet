// Trình phát của trang nằm trong iframe có chống mở công cụ nhà phát triển,
// không lấy được link mp4/m3u8 trực tiếp. Trả về chính trang tập phim để app
// mở trong khung WebView đã chặn quảng cáo.
function execute(url) {
    return Response.success({url: url, type: "embed"});
}
