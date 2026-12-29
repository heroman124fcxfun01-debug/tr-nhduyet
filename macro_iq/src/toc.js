// Danh sách tập lấy từ các link /play/ trên trang phim. Phim dài chia tab
// "1-24", "25-40"...: bấm từng tab bằng trình duyệt ẩn. Bỏ các đoạn xem trước.
function execute(url) {
    var res = fetch(url);
    if (!res.ok) return null;
    var doc = res.html();
    var album = (url.match(/\/album\/([a-z0-9-]+)/i) || [])[1] || "";
    var stem = album.replace(/-[a-z0-9]{8,}$/i, "").replace(/-(19|20)\d\d$/, "");
    var numbered = {}, others = [], seen = {};

    function collect(d) {
        d.select('a[href*="/play/"]').forEach(function (a) {
            var h = a.attr("href");
            var m = h.match(/\/play\/([a-z0-9-]+)/i);
            if (!m || m[1] === "best-episode" || m[1].indexOf(stem) !== 0) return;
            var full = DOMAIN + "/play/" + m[1] + "?lang=" + LANG;
            var n = m[1].match(/-episode-(\d+)-[a-z0-9]+$/i);
            if (n) {
                numbered[+n[1]] = full;
            } else if (!seen[full]) {
                seen[full] = true;
                others.push({name: a.text().trim(), url: full});
            }
        });
    }

    collect(doc);
    var tabs = [];
    doc.select("li, span, div, a, button").forEach(function (e) {
        var t = e.ownText();
        if (/^\d{1,4}-\d{1,4}$/.test(t) && tabs.indexOf(t) < 0) tabs.push(t);
    });
    if (tabs.length > 1) {
        var b = Engine.newBrowser();
        try {
            b.launch(url, 12000);
            tabs.slice(1, 8).forEach(function (t) {
                collect(b.callJs("Array.from(document.querySelectorAll('li,span,div,a,button'))"
                    + ".forEach(function(e){if(!e.children.length&&e.textContent.trim()==='" + t
                    + "')e.click();})", 1200));
            });
        } finally {
            b.close();
        }
    }

    var data = Object.keys(numbered).map(Number).sort(function (x, y) { return x - y; })
        .map(function (n) { return {name: "Tập " + n, url: numbered[n], host: DOMAIN}; });
    if (!data.length) {
        data = others.map(function (o, i) {
            var name = others.length === 1 ? "Xem phim" : (o.name || "Phần " + (i + 1));
            return {name: name, url: o.url, host: DOMAIN};
        });
    }
    if (!data.length) return null;
    return Response.success(data);
}
