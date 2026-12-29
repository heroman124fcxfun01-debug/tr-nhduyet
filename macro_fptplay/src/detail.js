// Trang phim được dựng sẵn trên máy chủ nên đọc thẳng được.
function execute(url) {
    var res = fetch(url);
    if (!res.ok) return null;
    var doc = res.html();
    function meta(n) {
        return doc.select('meta[property="' + n + '"]').attr("content") ||
            doc.select('meta[name="' + n + '"]').attr("content");
    }
    var title = meta("og:title");
    return Response.success({
        name: title.split("|")[0].trim() || doc.select("h1").first().text().trim(),
        cover: meta("og:image"),
        detail: "FPT Play · " + (title.split("|")[1] || "chọn tập trên trang").trim(),
        description: meta("og:description") || meta("description"),
        host: DOMAIN
    });
}
