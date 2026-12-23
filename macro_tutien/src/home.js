function execute() {
    return Response.success([{title: "Tất cả phim (mới cập nhật trước)", input: DOMAIN + "/moi-cap-nhat", script: "list.js"}]);
}
