// Tìm kiếm WordPress: /?s=từ+khóa, trang sau là /page/2/?s=từ+khóa

function parseCards(doc) {
    var data = [], seen = {};
    doc.select("a").forEach(function (a) {
        var href = a.attr("abs:href");
        var m = href.match(/^https?:\/\/[^\/]+\/([a-z0-9-]+)\/([a-z0-9-]+)\/?$/);
        if (!m) return;
        if (/^(wp-content|wp-json|tag|page|category|author|feed)$/.test(m[1])) return;
        if (seen[href]) return;
        var box = a.parent();
        var img = box.select("img");
        if (img.size() === 0) img = a.select("img");
        if (img.size() === 0) return;
        var name = (img.attr("alt") || a.attr("title") || a.text() || "").trim();
        if (!name) return;
        var cover = img.attr("data-src") || img.attr("data-lazy-src") || img.attr("data-original") || img.attr("src");
        if (/^data:/.test(cover)) cover = img.attr("data-src") || "";
        var info = box.text().replace(name, "").replace(/SUB\+TM/g, "").replace(/\s+/g, " ").trim();
        seen[href] = true;
        data.push({name: name, link: href, cover: cover, description: info, host: DOMAIN});
    });
    return data;
}
function execute(key, page) {
    page = parseInt(page || "1");
    var q = "?s=" + encodeURIComponent(key);
    var u = DOMAIN + (page > 1 ? "/page/" + page + "/" : "/") + q;
    var res = fetch(u);
    if (!res.ok) return null;
    var data = parseCards(res.html());
    if (data.length === 0) return null;
    return Response.success(data, String(page + 1));
}
