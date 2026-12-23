function execute() {
    var g = [["Tiên hiệp","tien-hiep-35"],["Hài hước","hai-huoc-3"],["Hành động","hanh-dong-2"],["Tình cảm","tinh-cam-4"],
        ["Giả tưởng","gia-tuong-8"],["Học đường","hoc-duong-9"],["Siêu nhiên","sieu-nhien-27"],["Drama","drama-25"],
        ["Shounen","shounen-16"],["Phiêu lưu","phieu-luu-28"],["Đời thường","doi-thuong-10"],["Viễn tưởng","vien-tuong-33"],
        ["Ecchi","ecchi-45"],["Seinen","seinen-26"],["Harem","harem-5"],["Bí ẩn","bi-an-6"],["Siêu năng lực","sieu-nang-luc-15"],
        ["Lịch sử","lich-su-14"],["Thể thao","the-thao-20"],["Shoujo","shoujo-18"],["Âm nhạc","am-nhac-21"],["Mecha","mecha-23"],
        ["Kinh dị","kinh-di-29"],["Huyền ảo","huyen-ao-39"],["Tâm lý","tam-ly-22"],["Quân đội","quan-doi-24"],["Trò chơi","tro-choi-12"],
        ["Kiếm hiệp","kiem-hiep-36"],["Võ thuật","vo-thuat-11"],["Dị giới","di-gioi-41"],["Thám tử","tham-tu-13"],
        ["Xuyên không","xuyen-khong-37"],["Trùng sinh","trung-sinh-38"]];
    var data = [];
    g.forEach(function (x) { data.push({title: x[0], input: DOMAIN + "/the-loai/" + x[1] + ".html", script: "list.js"}); });
    return Response.success(data);
}
