// Link tập: /xem-phim/ten-tap-N-id.html. Sắp xếp để Tập 1 đứng đầu.
function execute(url) {
    var res = fetch(url);
    if (!res.ok) return null;
    var doc = res.html();
    var data = [], seen = {};
    doc.select("a").forEach(function (a) {
        var h = a.attr("abs:href");
        var m = h.match(/\/xem-phim\/.+-tap-([0-9a-z.]+)-\d+\.html$/i);
        if (!m || seen[h]) return;
        seen[h] = true;
        data.push({name: "Tập " + m[1], url: h, host: DOMAIN, n: parseFloat(m[1]) || 0});
    });
    if (data.length === 0) return null;
    data.sort(function (x, y) { return x.n - y.n; });
    data.forEach(function (d) { delete d.n; });
    return Response.success(data);
}
