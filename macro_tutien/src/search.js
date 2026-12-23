// Tìm kiếm (chưa kiểm chứng được địa chỉ tìm kiếm của trang): /tim-kiem?q=từ+khóa
function parseCards(doc) {
    var data = [], seen = {};
    doc.select("a").forEach(function (a) {
        var href = a.attr("abs:href");
        if (!/^https?:\/\/[^\/]+\/phim\/[a-z0-9-]+\/?$/.test(href) || seen[href]) return;
        var img = a.select("img");
        if (img.size() === 0) img = a.parent().select("img");
        var name = (a.attr("title") || (img.size() ? img.attr("alt") : "") || a.text() || "").trim();
        if (!name) return;
        var cover = img.size() ? (img.attr("data-src") || img.attr("abs:src") || img.attr("src")) : "";
        if (/^data:/.test(cover)) cover = "";
        seen[href] = true;
        data.push({name: name, link: href, cover: cover, description: "", host: DOMAIN});
    });
    return data;
}
function execute(key, page) {
    page = parseInt(page || "1");
    var u = DOMAIN + "/tim-kiem?q=" + encodeURIComponent(key) + (page > 1 ? "&page=" + page : "");
    var res = fetch(u);
    if (!res.ok) return null;
    var data = parseCards(res.html());
    if (data.length === 0) return null;
    return Response.success(data, String(page + 1));
}
