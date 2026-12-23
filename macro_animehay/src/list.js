// Danh sách phim. Trang kế: thêm /trang-N.html vào cuối đường dẫn.
function parseCards(doc) {
    var data = [], seen = {};
    doc.select("a").forEach(function (a) {
        var href = a.attr("abs:href");
        if (!/\/thong-tin-phim\/[^\/]+\.html$/.test(href) || seen[href]) return;
        var box = a.parent();
        var img = a.select("img");
        if (img.size() === 0) img = box.select("img");
        var name = (a.attr("title") || (img.size() ? img.attr("alt") : "") || a.text() || "").trim();
        if (!name) return;
        var cover = img.size() ? (img.attr("data-src") || img.attr("data-lazy-src") || img.attr("data-original") || img.attr("abs:src") || img.attr("src")) : "";
        if (/^data:/.test(cover)) cover = "";
        var info = box.text().replace(name, "").replace(/\s+/g, " ").trim();
        seen[href] = true;
        data.push({name: name, link: href, cover: cover, description: info, host: DOMAIN});
    });
    return data;
}
function execute(url, page) {
    page = parseInt(page || "1");
    var u = url.replace(/\/+$/, "");
    if (page > 1) {
        if (/\.html$/.test(u)) u = u + "/trang-" + page + ".html";
        else u = u + "/trang-" + page + ".html";
    }
    var res = fetch(u);
    if (!res.ok) return null;
    var data = parseCards(res.html());
    if (data.length === 0) return null;
    return Response.success(data, String(page + 1));
}
