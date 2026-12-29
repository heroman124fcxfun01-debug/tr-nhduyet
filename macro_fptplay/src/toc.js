// Danh sách tập của FPT Play do trang tự dựng, nên app mở thẳng trang phim
// để bạn chọn tập bằng giao diện của FPT Play.
function execute(url) {
    return Response.success([{name: "Xem trên FPT Play", url: url, host: DOMAIN}]);
}
