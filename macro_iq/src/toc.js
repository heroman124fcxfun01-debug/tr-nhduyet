// Trang iq.com để sẵn dữ liệu trong thẻ __NEXT_DATA__ nên đọc thẳng được.
function state(url) {
    var res = fetch(url);
    if (!res.ok) return null;
    var raw = res.html().select("script#__NEXT_DATA__").wholeText();
    if (!raw) return null;
    return JSON.parse(raw).props.initialState;
}
function https(u) {
    u = String(u || "");
    if (u.indexOf("//") === 0) return "https:" + u;
    return u.replace(/^http:/, "https:");
}
// Ảnh bìa dọc: iQIYI đặt cỡ ảnh ở đuôi tên tệp.
function portrait(u) {
    return u ? https(u).replace(/\.(jpg|jpeg|png|webp)$/i, "_260_360.$1") : "";
}
function albumLink(u) {
    var m = String(u || "").match(/\/album\/([a-z0-9-]+)/i);
    return m ? DOMAIN + "/album/" + m[1] + "?lang=" + LANG : "";
}
function searchUrl(key) {
    return DOMAIN + "/search?query=" + encodeURIComponent(key) + "&lang=" + LANG;
}
function plain(t) {
    return String(t || "").replace(/<[^>]*>/g, "").trim();
}

// Trang phim chỉ dựng sẵn một tab tập (ví dụ 1-24). Thiếu thì lấy đủ danh sách
// ở trang tìm kiếm của chính iQIYI. Đoạn xem trước bị bỏ.
function play(suffix) {
    var s = String(suffix || "");
    if (s.indexOf("/play/") >= 0) s = s.split("/play/")[1];
    return s ? DOMAIN + "/play/" + s : "";
}

function execute(url) {
    var st = state(url);
    var a = st && st.album;
    var v = a && a.videoAlbumInfo;
    if (!v) return null;
    var eps = {}, names = {}, full = {};

    function put(e, name) {
        var link = play(e.playLocSuffix || e.albumPlayUrl || e.url);
        var n = Number(e.order);
        if (!link || !(n >= 0)) return;
        // Cùng số tập có cả bản xem trước: ưu tiên link ghi rõ "tap-N"/"episode-N".
        var exact = new RegExp("-(tap|episode)-" + n + "-").test(link);
        if (eps[n] && (full[n] || !exact)) return;
        eps[n] = link;
        full[n] = exact;
        names[n] = name || "";
    }

    var cache = a.cacheAlbumList || {};
    Object.keys(cache).forEach(function (k) {
        (cache[k] || []).forEach(function (e) {
            if (e.contentType === 1) put(e, e.subTitle);
        });
    });

    var total = Number(v.maxOrder) || 0;
    if (total > 1 && Object.keys(eps).length < total) {
        var more = state(searchUrl(v.name));
        var videos = (more && more.search && more.search.result && more.search.result.videos) || [];
        videos.forEach(function (s) {
            if (String(s.albumId) !== String(v.albumId)) return;
            (s.episodeList || []).forEach(function (e) {
                if (!e.episodeType && Number(e.order) <= total) put(e, "");
            });
        });
    }

    var orders = Object.keys(eps).map(Number).sort(function (x, y) { return x - y; });
    var series = v.chnId === 2 || v.chnId === 4;
    var miss = []; for (var i = 1; i <= total; i++) if (!eps[i]) miss.push(i);
    console.log("CW toc total=" + total + " have=" + orders.length + " miss=" + miss.join(",") + " cache=" + Object.keys(cache).join(","));
    if (miss.length) {
        var mm = state(searchUrl(v.name));
        ((mm && mm.search && mm.search.result && mm.search.result.videos) || []).slice(0, 3).forEach(function (s) {
            var l = s.episodeList || [];
            console.log("CW toc video album=" + s.albumId + "/" + v.albumId + " eps=" + l.length);
            l.forEach(function (e) { if (String(s.albumId) === String(v.albumId) && miss.indexOf(Number(e.order)) >= 0) console.log("CW toc entry " + JSON.stringify(e).slice(0, 500)); });
        });
    }
    var data = orders.map(function (n) {
        var name = orders.length === 1 ? "Xem phim" : (series || !names[n] ? "Tập " + n : names[n]);
        return {name: name, url: eps[n], host: DOMAIN};
    });
    if (!data.length) {
        var only = play(v.playLocSuffix || v.playUrl);
        if (only) data.push({name: "Xem phim", url: only, host: DOMAIN});
    }
    if (!data.length) return null;
    return Response.success(data);
}
