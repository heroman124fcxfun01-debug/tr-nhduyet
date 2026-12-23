// Trang tập không có link video sẵn trong HTML (máy chủ "AHS HD", "HY HY" tải bằng script).
// Trả về type "embed": app chạy ẩn trang tập, bắt link video thật và phát trong app.
function execute(url) {
    return Response.success({url: url, type: "embed"});
}
