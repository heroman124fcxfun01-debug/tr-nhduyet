// Chi tiết lấy từ API: tìm theo tên đường dẫn rồi chọn đúng phim.
var API = "https://api.tutien.com.vn";
var IMG = "https://x3.tutien.com.vn";
function getJson(u) {
    var r = fetch(u);
    if (!r.ok) return null;
    try { return r.json(); } catch (e) { return null; }
}
// API trả về mảng, hoặc {data:[...], totalPages} khi lọc thể loại.
function rows(j) {
    if (!j) return [];
    return Array.isArray(j) ? j : (j.data || []);
}
function toCard(m) {
    var cov = m.thumbnailUrl2 || m.thumbnailUrl1 || "";
    if (cov && cov.charAt(0) === "/") cov = IMG + cov;
    var st = (m.complete ? "Hoàn thành" : "Đang chiếu") + " · " + m.episodeCount + " tập";
    return {name: m.title, link: DOMAIN + "/phim/" + m.slug, cover: cov, description: st, host: DOMAIN};
}
function execute(url) {
    var m = url.match(/\/phim\/([a-z0-9-]+)/);
    if (!m) return null;
    var slug = m[1];
    var rs = rows(getJson(API + "/movies?search=" + encodeURIComponent(slug.replace(/-/g, " "))));
    var it = null;
    rs.forEach(function (x) { if (x.slug === slug) it = x; });
    if (!it) return Response.success({name: slug, cover: "", detail: "", description: "", host: DOMAIN});
    var c = toCard(it);
    var info = [];
    if (it.genre) info.push("Thể loại: " + it.genre.split(",").join(", "));
    info.push((it.complete ? "Hoàn thành" : "Đang chiếu") + ", " + it.episodeCount + " tập");
    if (it.scheduleTime) info.push("Lịch chiếu: " + it.scheduleTime);
    info.push("Lượt xem: " + it.views);
    return Response.success({name: it.title, cover: c.cover, detail: info.join("\n"), description: "", host: DOMAIN});
}
