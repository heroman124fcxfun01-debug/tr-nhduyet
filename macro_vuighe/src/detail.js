function execute(url) {
    var res = fetch(url);
    if (!res.ok) return null;
    var doc = res.html();
    var h1 = doc.select("h1").first();
    var name = h1 ? h1.text().trim() : "";
    var title = doc.select("meta[property=og:title]").attr("content") || doc.select("title").text();
    if (!name) name = title.replace(/^Xem Phim\s*/i, "").replace(/\s*Tập.*$/i, "").replace(/\s*\|.*$/, "").trim();
    var cover = doc.select("meta[property=og:image]").attr("content");
    var desc = doc.select("meta[property=og:description]").attr("content") || doc.select("meta[name=description]").attr("content");
    var genres = [];
    doc.select("a").forEach(function (a) {
        var h = a.attr("abs:href");
        if (/^https?:\/\/[^\/]+\/(anime-[a-z-]+|doi-thuong|am-nhac|co-trang|than-thoai|hinh-su|chien-tranh|kinh-dien)\/?$/.test(h)) {
            var t = a.text().trim();
            if (t && genres.indexOf(t) < 0) genres.push(t);
        }
    });
    return Response.success({
        name: name, cover: cover,
        detail: genres.length ? "Thể loại: " + genres.join(", ") : "",
        description: desc, host: DOMAIN
    });
}
