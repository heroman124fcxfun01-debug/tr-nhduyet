// Chỉ giữ các trang bộ sưu tập: iQIYI dựng sẵn danh sách nên tải được ổn định.
function execute() {
    return Response.success([
        {title: "Nên xem", input: DOMAIN + "/collection/must-watch-dramas-2dgq8xvm9ri", script: "list.js"},
        {title: "Tuyển chọn", input: DOMAIN + "/collection/drama-selection-1s9l6zxtohq", script: "list.js"}
    ]);
}
