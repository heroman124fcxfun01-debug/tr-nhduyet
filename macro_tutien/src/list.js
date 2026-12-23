// Danh sách từ API của trang (api.tutien.com.vn). Input: pop | new | genre:Tên thể loại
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
function execute(input, page) {
    page = parseInt(page || "1");
    var data = [];
    if (/^new/.test(input)) {
        // API chưa có sắp xếp theo ngày: gom các trang rồi sắp theo ngày cập nhật.
        var all = [];
        for (var p = 1; p <= 12; p++) {
            var part = rows(getJson(API + "/movies?page=" + p));
            if (part.length === 0) break;
            all = all.concat(part);
        }
        all.sort(function (a, b) { return a.updatedAt < b.updatedAt ? 1 : (a.updatedAt > b.updatedAt ? -1 : 0); });
        var sl = all.slice((page - 1) * 30, page * 30);
        if (sl.length === 0) return null;
        data = sl.map(toCard);
        return Response.success(data, sl.length === 30 ? String(page + 1) : "");
    }
    var u = API + "/movies?page=" + page;
    var m = input.match(/^genre:(.+)$/);
    if (m) u += "&genre=" + encodeURIComponent(m[1]);
    var rs = rows(getJson(u));
    if (rs.length === 0) return null;
    data = rs.map(toCard);
    return Response.success(data, String(page + 1));
}
