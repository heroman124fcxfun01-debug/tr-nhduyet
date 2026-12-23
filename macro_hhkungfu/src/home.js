function execute() {
    return Response.success([
        {title: "Mới cập nhật", input: DOMAIN + "/moi-cap-nhat", script: "list.js"},
        {title: "Xem nhiều", input: DOMAIN + "/top-xem-nhieu", script: "list.js"},
        {title: "Hoàn thành", input: DOMAIN + "/hoan-thanh", script: "list.js"}
    ]);
}
