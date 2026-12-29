function execute() {
    return Response.success([
        {title: "Đề cử", input: DOMAIN + "/", script: "list.js"},
        {title: "Phim bộ", input: DOMAIN + "/film-library?chnid=2", script: "list.js"},
        {title: "Phim lẻ", input: DOMAIN + "/film-library?chnid=1", script: "list.js"},
        {title: "Hoạt hình", input: DOMAIN + "/film-library?chnid=4", script: "list.js"},
        {title: "Show", input: DOMAIN + "/film-library?chnid=6", script: "list.js"},
        {title: "Lồng tiếng Việt", input: DOMAIN + "/vietnam_dub", script: "list.js"}
    ]);
}
