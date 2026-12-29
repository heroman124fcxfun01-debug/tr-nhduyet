import 'package:flutter/material.dart';

import '../../../core/widgets/neo_components.dart';

/// Hộp "!" giải thích định dạng nguồn phim (macro).
Future<void> showMacroInfoDialog(BuildContext context) {
  return showNeoFloatingDialog<void>(
    context: context,
    builder: (ctx) => ConstrainedBox(
      constraints:
          BoxConstraints(maxHeight: MediaQuery.of(ctx).size.height * 0.8),
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(18),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            const Text('Macro phim là gì?',
                style: TextStyle(fontSize: 17, fontWeight: FontWeight.w900)),
            const SizedBox(height: 10),
            const Text(
              'Macro là một gói .zip nhỏ chỉ cách đọc một trang phim: lấy danh '
              'sách phim, danh sách tập và link phát. Cubix không kèm sẵn nguồn '
              'nào; bạn tự thêm nguồn mình tin tưởng.',
              style: TextStyle(height: 1.4),
            ),
            const SizedBox(height: 12),
            const Text('Cách thêm nguồn',
                style: TextStyle(fontWeight: FontWeight.w800)),
            const SizedBox(height: 4),
            const Text(
              '• Bánh răng > "Thêm nguồn từ link": dán link GitHub của kho '
              '(hoặc link tệp plugin.json). Kho hiện ở thẻ Kho tiện ích.\n'
              '• Bánh răng > "Nhập macro": chọn một hay nhiều tệp .zip có sẵn trên máy (giữ lâu để chọn thêm).',
              style: TextStyle(height: 1.45),
            ),
            const SizedBox(height: 12),
            const Text('Cấu trúc gói .zip',
                style: TextStyle(fontWeight: FontWeight.w800)),
            const SizedBox(height: 4),
            const Text(
              '• plugin.json: metadata (name, author, version, source, type) '
              'và script (khai báo tên tệp).\n'
              '• type phải là "movie" hoặc "video".\n'
              '• home / genre: trả về các mục {title, input, script}.\n'
              '• Script danh sách và search: trả về [{name, link, cover, '
              'description}], trang kế tiếp ở data2.\n'
              '• detail: thông tin phim. toc: danh sách tập [{name, url}].\n'
              '• chap: link phát của tập (mp4, m3u8 hoặc trang nhúng).',
              style: TextStyle(height: 1.45),
            ),
            const SizedBox(height: 12),
            const Text('Lưu ý',
                style: TextStyle(fontWeight: FontWeight.w800)),
            const SizedBox(height: 4),
            const Text(
              'Nguồn nào bị đánh dấu đỏ là lần quét gần nhất không dùng được. '
              'Phim đang xem dở vẫn nằm trong Tủ phim, mở lại nguồn sau khi '
              'sửa là xem tiếp được.',
              style: TextStyle(height: 1.45),
            ),
            const SizedBox(height: 14),
            Align(
              alignment: Alignment.centerRight,
              child: NeoPrimaryButton(
                text: 'Đã hiểu',
                height: 38,
                onTap: () => Navigator.of(ctx).pop(),
              ),
            ),
          ],
        ),
      ),
    ),
  );
}
