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

function execute(url) {
    var st = state(url);
    var v = st && st.album && st.album.videoAlbumInfo;
    if (!v || !v.name) return null;
    var info = [v.year, v.maxOrder > 1 ? v.maxOrder + " tập" : "",
        "tập VIP cần đăng nhập và mua gói trên trang"].filter(Boolean).join(" · ");
    return Response.success({
        name: v.name,
        cover: https(v.albumPic260) || portrait(v.albumPic),
        detail: info,
        description: v.desc || "",
        host: DOMAIN
    });
}
