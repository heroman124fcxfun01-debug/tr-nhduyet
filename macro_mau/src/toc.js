function execute(url) {
    let res = fetch(url);
    if (!res.ok) return null;
    let doc = res.html();
    let data = [];
    doc.select(".episodes a").forEach(e => {
        data.push({name: e.text(), url: e.attr("href"), host: DOMAIN});
    });
    return Response.success(data);
}
