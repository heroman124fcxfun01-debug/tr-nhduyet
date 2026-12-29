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

function execute(key) {
    var st = state(searchUrl(key));
    if (!st) return null;
    var result = (st.search && st.search.result) || {};
    var data = [], seen = {};
    function add(v) {
        var link = albumLink(v.albumUrl || v.url);
        if (!link || seen[link]) return;
        seen[link] = true;
        var mark = v.marks && v.marks.left_bottom && v.marks.left_bottom.text;
        data.push({name: plain(v.name), link: link, cover: portrait(v.albumPic),
            description: mark || String(v.publishYear || v.year || ""), host: DOMAIN});
    }
    ((result.intentEpg && result.intentEpg.intentList) || []).forEach(add);
    (result.videos || []).forEach(add);
    if (!data.length) return null;
    return Response.success(data);
}
