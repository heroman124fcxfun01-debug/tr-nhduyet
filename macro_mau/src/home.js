function execute() {
    return Response.success([
        {title: "Mới cập nhật", input: DOMAIN + "/phim-moi", script: "list.js"}
    ]);
}
