function execute() {
    return Response.success([
        {title: "Đề cử", input: DOMAIN + "/", script: "list.js"},
        {title: "Phim lẻ", input: DOMAIN + "/trang/phim_le", script: "list.js"},
        {title: "Phim bộ", input: DOMAIN + "/trang/series", script: "list.js"},
        {title: "Phim Việt", input: DOMAIN + "/block/category_vod/5575464417dc1321ee858668", script: "list.js"},
        {title: "Anime", input: DOMAIN + "/trang/anime", script: "list.js"},
        {title: "Thiếu nhi", input: DOMAIN + "/trang/children", script: "list.js"},
        {title: "Giải trí", input: DOMAIN + "/trang/entertainment", script: "list.js"}
    ]);
}
