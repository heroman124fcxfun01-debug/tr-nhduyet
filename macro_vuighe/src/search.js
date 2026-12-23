// Tìm kiếm WordPress: /?s=từ+khóa, trang sau /page/2/?s=từ+khóa
function parseCards(doc) {
    var data = [], seen = {};
    doc.select("a").forEach(function (a) {
        var href = a.attr("abs:href");
        var m = href.match(/^https?:\/\/[^\/]+\/([a-z0-9-]+)\/?$/);
        if (!m || seen[href]) return;
        if (/^(anime-bo|anime-le|anime|donghua|cartoon|hoat-hinh-trung-quoc|country|page|tag|category|author|feed|wp-content|wp-json)$/.test(m[1])) return;
        var img = a.select("img");
        if (img.size() === 0) return;
        var cover = img.attr("data-src") || img.attr("data-lazy-src") || img.attr("data-original") || img.attr("abs:src") || img.attr("src");
        if (/^data:/.test(cover)) cover = "";
        if (cover && cover.indexOf("wp-content/uploads") < 0) return;
        var name = (img.attr("alt") || a.attr("title") || "").trim();
        if (!name) {
            var h = a.parent().select("h2 a, h3 a, h2, h3").first();
            name = h ? h.text().trim() : "";
        }
        if (!name) return;
        var info = a.parent().text().replace(name, "").replace(/\s+/g, " ").trim();
        if (info.length > 120) info = info.substring(0, 120);
        seen[href] = true;
        data.push({name: name, link: href, cover: cover, description: info, host: DOMAIN});
    });
    return data;
}
function execute(key, page) {
    page = parseInt(page || "1");
    var u = DOMAIN + (page > 1 ? "/page/" + page + "/" : "/") + "?s=" + encodeURIComponent(key);
    var res = fetch(u);
    if (!res.ok) return null;
    var data = parseCards(res.html());
    if (data.length === 0) return null;
    return Response.success(data, String(page + 1));
}
