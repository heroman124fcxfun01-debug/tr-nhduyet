function execute(url) {
    var res = fetch(url);
    if (!res.ok) return null;
    var doc = res.html();
    var name = (doc.select("h1").first() ? doc.select("h1").first().text() : "").trim();
    var title = doc.select("meta[property=og:title]").attr("content");
    if (!name) name = title.replace(/\s*(Vietsub|Thuyết Minh).*/i, "").trim();
    var cover = doc.select("meta[property=og:image]").attr("content");
    var desc = doc.select("meta[property=og:description]").attr("content") || doc.select("meta[name=description]").attr("content");
    var genres = [];
    doc.select("a").forEach(function (a) {
        var h = a.attr("abs:href");
        if (/\/the-loai\/[^\/]+\.html$/.test(h)) {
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
