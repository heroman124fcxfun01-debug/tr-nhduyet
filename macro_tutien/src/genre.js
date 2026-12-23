function execute() {
    var g = [["Huyền huyễn","huyen-huyen"],["Tiên hiệp","tien-hiep"],["Kiếm hiệp","kiem-hiep"]];
    var data = [];
    g.forEach(function (x) { data.push({title: x[0], input: DOMAIN + "/the-loai/" + x[1], script: "list.js"}); });
    return Response.success(data);
}
