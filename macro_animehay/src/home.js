function execute() {
    return Response.success([
        {title: "Mới cập nhật", input: DOMAIN + "/phim-moi-cap-nhap", script: "list.js"},
        {title: "Anime", input: DOMAIN + "/anime", script: "list.js"},
        {title: "Hoạt hình Trung Quốc", input: DOMAIN + "/hoat-hinh-trung-quoc", script: "list.js"},
        {title: "Phim AI", input: DOMAIN + "/phim-ai", script: "list.js"}
    ]);
}
