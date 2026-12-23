function execute() {
    var g = ["Tiên Hiệp", "Huyền Huyễn", "Kiếm Hiệp", "Cổ Trang", "Hài Hước", "Xuyên Không", "Trùng Sinh", "Đô Thị", "Linh Dị", "Khoa Huyễn", "Ngôn Tình"];
    var data = [];
    g.forEach(function (x) { data.push({title: x, input: "genre:" + x, script: "list.js"}); });
    return Response.success(data);
}
