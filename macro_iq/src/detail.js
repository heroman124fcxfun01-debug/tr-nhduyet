// Trang phim được dựng sẵn trên máy chủ nên đọc thẳng được.
function execute(url) {
    var res = fetch(url);
    if (!res.ok) return null;
    var doc = res.html();
    function meta(n) {
        return doc.select('meta[property="' + n + '"]').attr("content") ||
            doc.select('meta[name="' + n + '"]').attr("content");
    }
    var name = doc.select("h1").first().text().trim() ||
        meta("og:title").replace(/\s*(\(\d{4}\))?\s*(online\b|trực tuyến\b|\|).*$/i, "").trim();
    return Response.success({
        name: name,
        cover: meta("og:image"),
        detail: "iQIYI · tập VIP cần đăng nhập và mua gói trên trang",
        description: meta("og:description") || meta("description"),
        host: DOMAIN
    });
}
