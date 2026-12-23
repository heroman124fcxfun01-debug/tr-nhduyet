function execute() {
    var g = [["Tu Tiên","tu-tien"],["Luyện Cấp","luyen-cap"],["Trùng Sinh","trung-sinh"],["Kiếm Hiệp","kiem-hiep"],
             ["Xuyên Không","xuyen-khong"],["Hài Hước","hai-huoc"],["Hiện Đại","hien-dai"],["OVA","ova"]];
    var data = [];
    g.forEach(function (x) { data.push({title: x[0], input: DOMAIN + "/category/" + x[1], script: "list.js"}); });
    return Response.success(data);
}
