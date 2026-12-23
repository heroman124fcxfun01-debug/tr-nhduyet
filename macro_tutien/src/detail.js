// Trang tutien.com.vn chỉ có khung rỗng (không có tên, ảnh, mô tả trong HTML).
// Thử lấy tên, ảnh bìa, mô tả từ hhkungfu.ee (cùng đường dẫn phim); không có thì dùng tên từ đường dẫn.
function execute(url) {
    var m = url.match(/\/phim\/([a-z0-9-]+)/);
    var slug = m ? m[1] : "";
    var name = slug.split("-").map(function (w) { return w ? w.charAt(0).toUpperCase() + w.slice(1) : w; }).join(" ");
    var cover = "", desc = "";
    try {
        var r = fetch("https://hhkungfu.ee/" + slug);
        if (r.ok) {
            var d = r.html();
            var t = d.select("meta[property=og:title]").attr("content") || "";
            t = t.replace(/\s*[-|].*$/, "").trim();
            if (t) name = t;
            cover = d.select("meta[property=og:image]").attr("content") || "";
            desc = d.select("meta[property=og:description]").attr("content") || d.select("meta[name=description]").attr("content") || "";
        }
    } catch (e) {}
    return Response.success({name: name, cover: cover, detail: "", description: desc, host: DOMAIN});
}
