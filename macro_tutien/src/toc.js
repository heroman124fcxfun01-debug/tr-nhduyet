// Tập lấy từ sitemap: /phim/slug/tap-N. Tập 1 (hoặc tập 0) đứng đầu.
function execute(url) {
    var m0 = url.match(/\/phim\/([a-z0-9-]+)/);
    if (!m0) return null;
    var slug = m0[1];
    var data = [], seen = {};
    var res = fetch(DOMAIN + "/sitemap.xml");
    var xml = res.ok ? (res.text() || "") : "";
    var re = new RegExp("<loc>\\s*https?://[^/<]+/phim/" + slug + "/tap-([0-9a-z.-]+)\\s*</loc>", "gi");
    var m;
    while ((m = re.exec(xml)) !== null) {
        var u = DOMAIN + "/phim/" + slug + "/tap-" + m[1];
        if (seen[u]) continue;
        seen[u] = true;
        data.push({name: "Tập " + m[1], url: u, host: DOMAIN, n: parseFloat(m[1]) || 0});
    }
    if (data.length === 0) {
        var r2 = fetch(url);
        if (r2.ok) r2.html().select("a").forEach(function (a) {
            var h = a.attr("abs:href");
            var mm = h.match(/\/tap-([0-9a-z.-]+)\/?$/i);
            if (!mm || seen[h]) return;
            seen[h] = true;
            data.push({name: "Tập " + mm[1], url: h, host: DOMAIN, n: parseFloat(mm[1]) || 0});
        });
    }
    if (data.length === 0) return null;
    data.sort(function (x, y) { return x.n - y.n; });
    data.forEach(function (d) { delete d.n; });
    return Response.success(data);
}
