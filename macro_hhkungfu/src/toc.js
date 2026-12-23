// Link tập: /watch-slug/tap-N-sv1.html (sv1 = Vietsub, sv2 = Thuyết minh). Tập 1 đứng đầu.
function execute(url) {
    var res = fetch(url);
    if (!res.ok) return null;
    var doc = res.html();
    var sub = [], dub = [], seen = {};
    doc.select("a").forEach(function (a) {
        var h = a.attr("abs:href");
        var m = h.match(/\/watch-[a-z0-9-]+\/tap-([0-9a-z.-]+?)-sv(\d+)\.html$/i);
        if (!m || seen[h]) return;
        seen[h] = true;
        var n = parseFloat(m[1]) || 0;
        if (m[2] === "1") sub.push({name: "Tập " + m[1], url: h, host: DOMAIN, n: n});
        else dub.push({name: "Tập " + m[1] + " (Thuyết minh)", url: h, host: DOMAIN, n: n});
    });
    var by = function (x, y) { return x.n - y.n; };
    sub.sort(by); dub.sort(by);
    var data = sub.concat(dub);
    if (data.length === 0) return null;
    data.forEach(function (d) { delete d.n; });
    return Response.success(data);
}
