// Mỗi phim trên iq.com là một (hoặc vài) link /album/<tên>-<năm>-<mã>.
var BADGE = /^(drama|movie|anime|variety show|kids|documentary|iqiyi only|original|express|vip|top\s*\d*|new|reserve|watch now|more|english subtitle|\d+|updated? to .*|.*\bepisodes?|phim bộ|phim lẻ|phim|hoạt hình|show|cập nhật.*|.*\d+ tập|tập \d+|sắp chiếu|đặt lịch|xem ngay|độc quyền|phụ đề.*)$/i;

function albumKey(href) {
    var m = String(href).match(/\/album\/([a-z0-9-]+)/i);
    return m ? m[1] : "";
}

function cleanName(t) {
    return String(t || "")
        .replace(/^(watch the latest|watch|xem phim mới nhất|xem phim|xem)\s+/i, "")
        .replace(/\s*(\(\d{4}\))?\s*(online\b|trực tuyến\b|vietsub\b).*$/i, "")
        .trim();
}

function slugName(key) {
    return key.replace(/-[a-z0-9]{8,}$/i, "").replace(/-(19|20)\d\d$/, "").replace(/-/g, " ")
        .replace(/\b[a-z]/g, function (c) { return c.toUpperCase(); });
}

function imageIn(el) {
    var found = "";
    var re = /(?:https?:)?\/\/[a-z0-9.-]*(?:iqiyipic|qiyipic)\.com\/image\/[^\s"'()]+?\.(?:jpg|jpeg|png|webp)/i;
    function look(x) {
        if (found) return;
        ["src", "data-src", "data-original", "srcset", "data-bg", "style"].forEach(function (n) {
            if (found) return;
            var m = x.attr(n).match(re);
            if (m) found = m[0];
        });
    }
    look(el);
    el.select("img, source, [style], [data-src], [data-bg]").forEach(look);
    return found.indexOf("//") === 0 ? "https:" + found : found;
}

// Ảnh nằm trong link, hoặc trong khung bao chỉ chứa đúng một phim.
function coverOf(a, key) {
    var box = a;
    for (var i = 0; i < 4; i++) {
        var c = imageIn(box);
        if (c) return c;
        var up = box.parent();
        if (!up.size()) break;
        var other = false;
        up.select('a[href*="/album/"]').forEach(function (x) {
            if (albumKey(x.attr("href")) !== key) other = true;
        });
        if (other) break;
        box = up;
    }
    return "";
}

function namesOf(a) {
    var texts = [];
    function add(t) {
        t = String(t || "").replace(/\s+/g, " ").trim();
        if (t && !BADGE.test(t)) texts.push(t);
    }
    add(a.ownText());
    a.select("*").forEach(function (x) { add(x.ownText()); });
    return texts;
}

function collect(doc, bag) {
    doc.select('a[href*="/album/"]').forEach(function (a) {
        var key = albumKey(a.attr("href"));
        // Ô "Tìm kiếm hot" nằm sẵn trên mọi trang (cả trang lỗi), không phải phim của mục.
        if (!key || /hotSearch/i.test(a.attr("class"))) return;
        var e = bag.map[key];
        if (!e) {
            e = bag.map[key] = {key: key, text: "", alt: "", cover: "", info: ""};
            bag.order.push(key);
        }
        var names = namesOf(a);
        if (!e.text && names.length) e.text = cleanName(names[names.length - 1]);
        if (!e.alt) e.alt = cleanName(a.attr("title") || a.select("img").attr("alt"));
        if (!e.cover) e.cover = coverOf(a, key);
        if (!e.info) {
            var m = a.text().match(/(updated to \d+|\d+ episodes|cập nhật[^|]{0,12}\d+|\d+ tập)/i);
            if (m) e.info = m[1];
        }
    });
}

function cards(bag) {
    return bag.order.map(function (k) {
        var e = bag.map[k];
        return {
            name: e.text || e.alt || slugName(k),
            link: DOMAIN + "/album/" + k + "?lang=" + LANG,
            cover: e.cover,
            description: e.info,
            host: DOMAIN
        };
    });
}

// Trang bộ sưu tập có sẵn danh sách nên tải thẳng (nhanh). Các trang danh mục
// khác tự dựng phim bằng JavaScript nên nhờ app mở rồi đọc.
function execute(url, page, html) {
    var u = url + (url.indexOf("?") < 0 ? "?" : "&") + "lang=" + LANG;
    if (!html && url.indexOf("/collection/") >= 0) {
        var res = fetch(u);
        if (res.ok) html = res.text();
    }
    if (!html) return Response.browse(u, 'a[href*="/album/"]');
    var bag = {map: {}, order: []};
    collect(Html.parse(html, u), bag);
    var els = Html.parse(html, u).select('a[href*="/album/"]');
    console.log("CW iq a=" + els.size() + " cards=" + bag.order.length + " " + JSON.stringify(cards(bag).slice(0, 3)));
    [1, 7].forEach(function (i) { if (els.size() > i) console.log("CW iq box" + i + "=" + String(els.get(i).parent().outerHtml()).replace(/\s+/g, " ").slice(0, 1400)); });
    if (!bag.order.length) return Response.error("iQIYI chưa trả về danh sách phim, bạn thử lại sau.");
    return Response.success(cards(bag));
}
