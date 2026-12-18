function execute() {
    return Response.success([
        {title: "Mới cập nhật", input: DOMAIN + "/yanhh3d-moi-cap-nhat", script: "list.js"},
        {title: "Top xem nhiều", input: DOMAIN + "/top-yanhh3d-xem-nhieu", script: "list.js"},
        {title: "Đã hoàn thành", input: DOMAIN + "/yanhh3d-hoan-thanh", script: "list.js"}
    ]);
}
