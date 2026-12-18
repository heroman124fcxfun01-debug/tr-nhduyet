function execute(key, page) {
    if (!page) page = "1";
    let res = fetch(DOMAIN + "/tim-kiem?q=" + encodeURIComponent(key) + "&page=" + page);
    if (!res.ok) return null;
    let doc = res.html();
    let data = [];
    doc.select(".movie-item").forEach(e => {
        data.push({
            name: e.select(".title").text(),
            link: e.select("a").attr("href"),
            cover: e.select("img").attr("src"),
            description: e.select(".episode").text(),
            host: DOMAIN
        });
    });
    let next = doc.select("a.next").size() > 0 ? String(parseInt(page) + 1) : "";
    return Response.success(data, next);
}
