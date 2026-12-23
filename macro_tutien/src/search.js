// Tìm theo tên trong sitemap.
function loadSitemap() {
    var res = fetch(DOMAIN + "/sitemap.xml");
    if (!res.ok) return null;
    return res.text() || "";
}
function slugName(s) {
    return s.split("-").map(function (w) { return w ? w.charAt(0).toUpperCase() + w.slice(1) : w; }).join(" ");
}
// Trang dùng JavaScript nên không có danh sách trong HTML; lấy danh sách phim từ sitemap.
function seriesFromSitemap(xml) {
    var re = /<loc>\s*https?:\/\/[^\/<]+\/phim\/([a-z0-9-]+)(\/tap-[^<\s]*)?\s*<\/loc>(?:\s*<lastmod>([^<]*)<\/lastmod>)?/g;
    var m, map = {}, order = [];
    while ((m = re.exec(xml)) !== null) {
        var slug = m[1], d = m[3] || "";
        if (!map.hasOwnProperty(slug)) { map[slug] = d; order.push(slug); }
        else if (d > map[slug]) map[slug] = d;
    }
    order.sort(function (a, b) { return map[a] < map[b] ? 1 : (map[a] > map[b] ? -1 : 0); });
    return order;
}
function toCards(slugs) {
    return slugs.map(function (s) {
        return {name: slugName(s), link: DOMAIN + "/phim/" + s, cover: "", description: "", host: DOMAIN};
    });
}
var PAGE = 30;
function norm(s) {
    return s.toLowerCase().replace(/đ/g, "d").normalize("NFD").replace(/[\u0300-\u036f]/g, "").replace(/[^a-z0-9]+/g, "-").replace(/^-+|-+$/g, "");
}
function execute(key, page) {
    page = parseInt(page || "1");
    var xml = loadSitemap();
    if (!xml) return null;
    var k = norm(key);
    var hit = seriesFromSitemap(xml).filter(function (s) { return s.indexOf(k) >= 0; });
    var part = hit.slice((page - 1) * PAGE, page * PAGE);
    if (part.length === 0) return null;
    return Response.success(toCards(part), part.length === PAGE ? String(page + 1) : "");
}
