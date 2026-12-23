function execute() {
    return Response.success([
        {title: "Anime bộ", input: DOMAIN + "/anime-bo/", script: "list.js"},
        {title: "Anime lẻ - Chiếu rạp", input: DOMAIN + "/anime-le/", script: "list.js"},
        {title: "Hoạt hình Trung Quốc", input: DOMAIN + "/hoat-hinh-trung-quoc/", script: "list.js"},
        {title: "Anime", input: DOMAIN + "/anime/", script: "list.js"},
        {title: "Donghua", input: DOMAIN + "/donghua/", script: "list.js"},
        {title: "Cartoon", input: DOMAIN + "/cartoon/", script: "list.js"}
    ]);
}
