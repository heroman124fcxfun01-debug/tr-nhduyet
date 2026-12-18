// Trang phim liệt kê tập mới nhất trước; đảo lại cho Tập 1 đứng đầu.
function execute(url) {
    var res = fetch(url);
    if (!res.ok) return null;
    var doc = res.html();
    var data = [], seen = {};
    doc.select("a").forEach(function (a) {
        var h = a.attr("abs:href");
        if (!/\/tap-[a-z0-9-]+\.html$/i.test(h) || seen[h]) return;
        var t = a.text().trim();
        if (!/^(Tập|Tap)\s*\d/i.test(t)) return;
        seen[h] = true;
        data.push({name: t, url: h, host: DOMAIN});
    });
    if (data.length === 0) return null;
    data.reverse();
    return Response.success(data);
}
