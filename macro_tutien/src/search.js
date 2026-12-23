// Tìm kiếm qua API: /movies?search=từ+khóa (tìm được cả không dấu)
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
function execute(key, page) {
    page = parseInt(page || "1");
    var rs = rows(getJson(API + "/movies?search=" + encodeURIComponent(key) + "&page=" + page));
    if (rs.length === 0) return null;
    return Response.success(rs.map(toCard), String(page + 1));
}
