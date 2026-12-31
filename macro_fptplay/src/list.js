// Trang phim của FPT Play có dạng /xem-video/<tên>-<mã 24 ký tự>.
var TITLE = /\/xem-video\/[a-z0-9%-]*?-?([a-f0-9]{24})(?:[\/?#]|$)/i;
var BADGE = /^(xem ngay|xem thêm|mới|vip|hot|free|miễn phí|độc quyền|phim|phim bộ|phim lẻ|tvod|\d+|tập \d+.*|.*\d+ tập|top\s*\d*)$/i;

function imageIn(el) {
    var found = "";
    var re = /(?:https?:)?\/\/[^\s"'()]*fptplay[^\s"'()]*?\.(?:jpg|jpeg|png|webp)(?:\?[^\s"'()]*)?/i;
    function look(x) {
        if (found) return;
        ["src", "data-src", "data-original", "srcset", "style"].forEach(function (n) {
            if (found) return;
            var m = x.attr(n).match(re);
            if (m && !/\/images\/(logo|play|payment)/i.test(m[0])) found = m[0];
        });
    }
    look(el);
    el.select("img, source, [style], [data-src]").forEach(look);
    return found.indexOf("//") === 0 ? "https:" + found : found;
}

function coverOf(a, id) {
    var box = a;
    for (var i = 0; i < 4; i++) {
        var c = imageIn(box);
        if (c) return c;
        var up = box.parent();
        if (!up.size()) break;
        var other = false;
        up.select('a[href*="/xem-video/"]').forEach(function (x) {
            var m = x.attr("href").match(TITLE);
            if (m && m[1] !== id) other = true;
        });
        if (other) break;
        box = up;
    }
    return "";
}

function collect(doc, bag) {
    doc.select('a[href*="/xem-video/"]').forEach(function (a) {
        var href = a.attr("href");
        var m = href.match(TITLE);
        if (!m) return;
        var id = m[1], e = bag.map[id];
        if (!e) {
            var path = href.replace(/^(https?:)?\/\/[^\/]+/i, "").split(/[?#]/)[0];
            e = bag.map[id] = {name: "", cover: "", link: DOMAIN + path};
            bag.order.push(id);
        }
        if (!e.name) {
            var texts = [a.attr("title"), a.select("h3").text(), a.select("img").attr("alt"), a.ownText()];
            a.select("*").forEach(function (x) { texts.push(x.ownText()); });
            for (var i = 0; i < texts.length && !e.name; i++) {
                var t = String(texts[i] || "").replace(/\s+/g, " ").trim();
                if (t && !BADGE.test(t)) e.name = t;
            }
        }
        if (!e.cover) e.cover = coverOf(a, id);
    });
}

function cards(bag) {
    return bag.order.map(function (k) {
        var e = bag.map[k];
        var slug = (e.link.match(/\/xem-video\/(.*?)-?[a-f0-9]{24}/i) || [])[1] || "";
        return {name: e.name || slug.replace(/-/g, " "), link: e.link, cover: e.cover,
            description: "", host: DOMAIN};
    });
}

// Trang danh mục của FPT Play tự dựng phim bằng JavaScript nên nhờ app mở rồi đọc.
function read(url, html) {
    if (!html) return Response.browse(url, 'a[href*="/xem-video/"]');
    var bag = {map: {}, order: []};
    collect(Html.parse(html, url), bag);
    var els = Html.parse(html, url).select('a[href*="/xem-video/"]');
    console.log("CW fpt a=" + els.size() + " cards=" + bag.order.length + " " + JSON.stringify(cards(bag).slice(0, 3)));
    [1, 7].forEach(function (i) { if (els.size() > i) console.log("CW fpt box" + i + "=" + String(els.get(i).parent().outerHtml()).replace(/\s+/g, " ").slice(0, 1400)); });
    if (!bag.order.length) {
        return Response.error("FPT Play không trả về danh sách phim. Trang này chỉ phục vụ trong Việt Nam, "
            + "bạn thử lại hoặc mở fptplay.vn bằng mục Web.");
    }
    return Response.success(cards(bag));
}

function execute(url, page, html) {
    return read(url, html);
}
