function execute() {
    return Response.success([
        {title: "Phim Hàn", input: DOMAIN + "/kdrama", script: "list.js"},
        {title: "Phim Thái", input: DOMAIN + "/thaiseries", script: "list.js"},
        {title: "Show", input: DOMAIN + "/variety-show", script: "list.js"},
        {title: "Thiếu nhi", input: DOMAIN + "/kids", script: "list.js"},
        {title: "Tài liệu", input: DOMAIN + "/documentary", script: "list.js"}
    ]);
}
