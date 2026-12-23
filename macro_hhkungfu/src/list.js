// Danh sách phim. Trang kế: thêm /page/N vào đường dẫn.
var SKIP = /^(category|page|moi-cap-nhat|top-xem-nhieu|hoan-thanh|lich-chieu|lich-su|bookmark|dang-ky|dang-nhap|watch-[a-z0-9-]+|wp-content|wp-json|tag|feed|author)$/;
function parseCards(doc) {
    var data = [], seen = {};
    doc.select("a").forEach(function (a) {
        var href = a.attr("abs:href");
        var m = href.match(/^https?:\/\/[^\/]+\/([a-z0-9-]+)\/?$/);
        if (!m || SKIP.test(m[1]) || seen[href]) return;
        var img = a.select("img");
        if (img.size() === 0) img = a.parent().select("img");
        var name = (a.attr("title") || (img.size() ? img.attr("alt") : "") || "").trim();
        if (!name) return;
        var cover = img.size() ? (img.attr("data-src") || img.attr("data-lazy-src") || img.attr("data-original") || img.attr("abs:src") || img.attr("src")) : "";
        if (/^data:/.test(cover)) cover = "";
        var info = a.text().replace(name, "").replace(/\s+/g, " ").trim();
        if (info.length > 100) info = info.substring(0, 100);
        seen[href] = true;
        data.push({name: name, link: href, cover: cover, description: info, host: DOMAIN});
    });
    return data;
}
function execute(url, page) {
    page = parseInt(page || "1");
    var u = url.replace(/\/+$/, "");
    if (page > 1) u = u + "/page/" + page;
    var res = fetch(u);
    if (!res.ok) return null;
    var data = parseCards(res.html());
    if (data.length === 0) return null;
    return Response.success(data, String(page + 1));
}
