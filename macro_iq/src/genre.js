function execute() {
    return Response.success([
        {title: "Phim Hàn", input: DOMAIN + "/kdrama", script: "list.js"},
        {title: "Phim Thái", input: DOMAIN + "/thaiseries", script: "list.js"},
        {title: "Thiếu nhi", input: DOMAIN + "/film-library?chnid=15", script: "list.js"},
        {title: "Tài liệu", input: DOMAIN + "/film-library?chnid=3", script: "list.js"}
    ]);
}
