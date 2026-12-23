function execute() {
    return Response.success([{title: "Tất cả phim", input: DOMAIN + "/moi-cap-nhat", script: "list.js"}]);
}
