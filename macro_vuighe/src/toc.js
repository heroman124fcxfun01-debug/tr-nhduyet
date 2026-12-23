// Link tập: /slug/tap-N/?server=vietsub (hoặc lồng tiếng). Tập 1 đứng đầu, Vietsub trước.
function execute(url) {
    var res = fetch(url);
    if (!res.ok) return null;
    var doc = res.html();
    var sub = [], dub = [], seen = {};
    doc.select("a").forEach(function (a) {
        var h = a.attr("abs:href");
        var m = h.match(/\/tap-([0-9a-z.-]+)\/?(\?server=([a-z-]+))?$/i);
        if (!m || seen[h]) return;
        var t = a.text().trim();
        if (!/^(Tập|Tap)\s*\d/i.test(t)) return;
        seen[h] = true;
        var srv = m[3] || "";
        var n = parseFloat(m[1]) || 0;
        if (srv && srv !== "vietsub") dub.push({name: t + " (Lồng tiếng)", url: h, host: DOMAIN, n: n});
        else sub.push({name: t, url: h, host: DOMAIN, n: n});
    });
    var by = function (x, y) { return x.n - y.n; };
    sub.sort(by); dub.sort(by);
    var data = sub.concat(dub);
    if (data.length === 0) return null;
    data.forEach(function (d) { delete d.n; });
    return Response.success(data);
}
