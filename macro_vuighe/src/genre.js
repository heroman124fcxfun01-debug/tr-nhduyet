function execute() {
    var g = [["Hành động","anime-hanh-dong"],["Phiêu lưu","anime-phieu-luu"],["Viễn tưởng","anime-vien-tuong"],["Hài hước","anime-hai-huoc"],
        ["Khoa học","anime-khoa-hoc"],["Học đường","anime-hoc-duong"],["Đời thường","doi-thuong"],["Chính kịch","anime-chinh-kich"],
        ["Tâm lý","anime-tam-ly"],["Lãng mạn","anime-lang-man"],["Tình cảm","anime-tinh-cam"],["Gia đình","anime-gia-dinh"],
        ["Âm nhạc","am-nhac"],["Thể thao","anime-the-thao"],["Cổ trang","co-trang"],["Thần thoại","than-thoai"],["Võ thuật","anime-vo-thuat"],
        ["Hình sự","hinh-su"],["Chiến tranh","chien-tranh"],["Kinh điển","kinh-dien"],["Kinh dị","anime-kinh-di"],["Bí ẩn","anime-bi-an"],
        ["Nhật Bản","country/nhat-ban"],["Trung Quốc","country/trung-quoc"],["Âu Mỹ","country/au-my"]];
    var data = [];
    g.forEach(function (x) { data.push({title: x[0], input: DOMAIN + "/" + x[1] + "/", script: "list.js"}); });
    return Response.success(data);
}
