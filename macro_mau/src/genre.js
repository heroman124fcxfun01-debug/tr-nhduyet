function execute() {
    return Response.success([
        {title: "Phim lẻ", input: DOMAIN + "/phim-le", script: "list.js"},
        {title: "Phim bộ", input: DOMAIN + "/phim-bo", script: "list.js"}
    ]);
}
