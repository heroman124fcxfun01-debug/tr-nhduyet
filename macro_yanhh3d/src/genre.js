function execute() {
    var g = [["Tu Tiên", "tu-tien"], ["Hiện Đại", "hien-dai"], ["Kiếm Hiệp", "kiem-hiep"],
             ["Cổ Trang", "co-trang"], ["Đô Thị", "do-thi"], ["Trùng Sinh", "trung-sinh"],
             ["Hài Hước", "hai-huoc"], ["Tiên Hiệp", "tien-hiep"], ["Xuyên Không", "xuyen-khong"]];
    var data = [];
    g.forEach(function (x) {
        data.push({title: x[0], input: DOMAIN + "/" + x[1], script: "list.js"});
    });
    return Response.success(data);
}
