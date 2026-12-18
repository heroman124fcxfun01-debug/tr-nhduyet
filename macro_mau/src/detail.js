function execute(url) {
    let res = fetch(url);
    if (!res.ok) return null;
    let doc = res.html();
    return Response.success({
        name: doc.select("h1").text(),
        cover: doc.select(".poster img").attr("src"),
        author: doc.select(".meta").text(),
        description: doc.select(".description").html(),
        host: DOMAIN
    });
}
