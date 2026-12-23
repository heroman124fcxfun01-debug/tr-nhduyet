function execute() {
    return Response.success([
        {title: "Mới cập nhật", input: DOMAIN + "/moi-cap-nhat", script: "list.js"},
        {title: "Huyền huyễn", input: DOMAIN + "/the-loai/huyen-huyen", script: "list.js"},
        {title: "Tiên hiệp", input: DOMAIN + "/the-loai/tien-hiep", script: "list.js"},
        {title: "Kiếm hiệp", input: DOMAIN + "/the-loai/kiem-hiep", script: "list.js"}
    ]);
}
