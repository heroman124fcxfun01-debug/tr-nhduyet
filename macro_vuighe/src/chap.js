// Trả về trang tập với type "embed": app chạy ẩn trang, bắt link video thật và phát trong app.
function execute(url) {
    return Response.success({url: url, type: "embed"});
}
