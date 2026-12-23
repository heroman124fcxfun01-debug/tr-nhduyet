function execute() {
    return Response.success([
        {title: "Mới cập nhật", input: "new", script: "list.js"},
        {title: "Xem nhiều / đánh giá cao", input: "pop", script: "list.js"}
    ]);
}
