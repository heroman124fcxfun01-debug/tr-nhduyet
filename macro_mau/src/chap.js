// Trả về link phát: chuỗi, danh sách {name,url} theo chất lượng, hoặc {url, headers, type}.
function execute(url) {
    let res = fetch(url);
    if (!res.ok) return null;
    let html = res.text();
    let m = html.match(/https?:[^"'\s]+\.m3u8[^"'\s]*/);
    if (m) return Response.success({url: m[0], type: "hls", headers: {"Referer": DOMAIN + "/"}});
    return null;
}
