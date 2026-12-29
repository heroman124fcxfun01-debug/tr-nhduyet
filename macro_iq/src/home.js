function execute() {
    return Response.success([
        {title: "Đề cử", input: DOMAIN + "/", script: "list.js"},
        {title: "Phim bộ", input: DOMAIN + "/drama", script: "list.js"},
        {title: "Phim lẻ", input: DOMAIN + "/movie", script: "list.js"},
        {title: "Lồng tiếng Việt", input: DOMAIN + "/vietnam_dub", script: "list.js"},
        {title: "Hoạt hình", input: DOMAIN + "/anime", script: "list.js"},
        {title: "Thịnh hành", input: DOMAIN + "/ranking", script: "list.js"}
    ]);
}
