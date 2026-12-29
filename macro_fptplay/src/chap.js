// Phim bản quyền: app chỉ mở đúng trang xem và trình phát của FPT Play,
// không lấy link video.
function execute(url) {
    return Response.success({url: url, type: "official"});
}
