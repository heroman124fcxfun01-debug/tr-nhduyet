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

/// Chuyển trang trượt ngang: trang mới trượt từ cạnh phải vào, trang cũ lùi nhẹ sang trái.
/// Lùi lại thì trượt ngược. Dùng cho các màn không có WebView.
Route<T> lumiaRoute<T>(WidgetBuilder builder) {
  return PageRouteBuilder<T>(
    transitionDuration: const Duration(milliseconds: 260),
    reverseTransitionDuration: const Duration(milliseconds: 220),
    pageBuilder: (context, _, __) => builder(context),
    transitionsBuilder: (context, anim, secondary, child) {
      final t = CurvedAnimation(
          parent: anim, curve: Curves.easeOutCubic, reverseCurve: Curves.easeInCubic);
      final out = CurvedAnimation(parent: secondary, curve: Curves.easeInOutCubic);
      return SlideTransition(
        position: Tween<Offset>(begin: Offset.zero, end: const Offset(-0.22, 0)).animate(out),
        child: SlideTransition(
          position: Tween<Offset>(begin: const Offset(1, 0), end: Offset.zero).animate(t),
          child: RepaintBoundary(child: child),
        ),
      );
    },
  );
}
