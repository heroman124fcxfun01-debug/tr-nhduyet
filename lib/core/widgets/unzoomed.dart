import 'package:flutter/material.dart';

import '../app_settings.dart';

/// Huỷ mức "Thu phóng ứng dụng" cho riêng phần bên trong: trang web được vẽ đúng cỡ thật của màn hình
/// (đủ chiều rộng như trình duyệt khác, chữ không bị nhoè vì phóng ảnh).
class Unzoomed extends StatelessWidget {
  const Unzoomed({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: AppSettings.instance,
      child: child,
      builder: (context, child) {
        // Luôn giữ cùng một cấu trúc (kể cả 100%) để đổi mức thu phóng không dựng lại trang web.
        final z = AppSettings.instance.zoom <= 0 ? 1.0 : AppSettings.instance.zoom;
        return LayoutBuilder(builder: (context, box) {
          final w = box.maxWidth, h = box.maxHeight;
          return OverflowBox(
            alignment: Alignment.topLeft,
            minWidth: w * z,
            maxWidth: w * z,
            minHeight: h * z,
            maxHeight: h * z,
            child: Transform.scale(scale: 1 / z, alignment: Alignment.topLeft, child: child),
          );
        });
      },
    );
  }
}
