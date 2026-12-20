import 'package:flutter/material.dart';

/// Chuyển cảnh mượt: màn mới mờ dần hiện ra, nhích từ dưới lên và phóng nhẹ; lúc quay lại thì ngược lại.
/// Màn cũ lùi nhẹ ra sau, không đứng im.
Route<T> catRoute<T>(WidgetBuilder builder) {
  return PageRouteBuilder<T>(
    transitionDuration: const Duration(milliseconds: 360),
    reverseTransitionDuration: const Duration(milliseconds: 300),
    pageBuilder: (context, _, __) => builder(context),
    transitionsBuilder: (context, anim, secondary, child) {
      final curved = CurvedAnimation(
          parent: anim, curve: Curves.easeOutCubic, reverseCurve: Curves.easeInCubic);
      final back = CurvedAnimation(parent: secondary, curve: Curves.easeOutCubic);
      return FadeTransition(
        opacity: curved,
        child: SlideTransition(
          position:
              Tween<Offset>(begin: const Offset(0, 0.05), end: Offset.zero).animate(curved),
          child: ScaleTransition(
            scale: Tween<double>(begin: 0.94, end: 1).animate(curved),
            child: ScaleTransition(
              scale: Tween<double>(begin: 1, end: 0.97).animate(back),
              child: RepaintBoundary(child: child),
            ),
          ),
        ),
      );
    },
  );
}

/// Chuyển trang kiểu Lumia (Windows Phone "turnstile"): trang mới quay quanh mép trái như cánh cửa
/// mở vào, vừa quay vừa hiện rõ dần; trang cũ mờ đi và lùi nhẹ. Lùi lại thì quay ngược.
/// Dùng cho các màn không có WebView (WebView bên trong không quay 3D được đẹp).
Route<T> lumiaRoute<T>(WidgetBuilder builder) {
  return PageRouteBuilder<T>(
    transitionDuration: const Duration(milliseconds: 340),
    reverseTransitionDuration: const Duration(milliseconds: 280),
    pageBuilder: (context, _, __) => builder(context),
    transitionsBuilder: (context, anim, secondary, child) {
      final t = CurvedAnimation(
          parent: anim, curve: Curves.easeOutCubic, reverseCurve: Curves.easeInCubic);
      final out = CurvedAnimation(parent: secondary, curve: Curves.easeInOutCubic);
      return AnimatedBuilder(
        animation: Listenable.merge([t, out]),
        child: RepaintBoundary(child: child),
        builder: (context, c) {
          // Góc quay quanh mép trái: 0 là phẳng, lớn là nghiêng ra xa.
          final angle = (1 - t.value) * 1.1;
          final m = Matrix4.identity()
            ..setEntry(3, 2, 0.0012)
            ..rotateY(angle);
          // Trang này đang bị trang khác phủ lên: lùi nhẹ và mờ đi.
          final covered = out.value;
          return Opacity(
            opacity: (1 - covered * 0.85).clamp(0.0, 1.0),
            child: Transform.scale(
              scale: 1 - covered * 0.04,
              child: Transform(
                alignment: Alignment.centerLeft,
                transform: m,
                child: Opacity(
                  opacity: Curves.easeOut.transform((t.value / 0.7).clamp(0.0, 1.0)),
                  child: c,
                ),
              ),
            ),
          );
        },
      );
    },
  );
}
