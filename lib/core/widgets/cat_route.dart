import 'package:flutter/material.dart';
import 'package:flutter/physics.dart';

import '../app_settings.dart';
import 'motion_snapshot.dart';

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
              child: MotionSnapshot(motions: [anim, secondary], child: child),
            ),
          ),
        ),
      );
    },
  );
}

/// Trang mới trượt từ dưới lên, trang cũ nhích lên theo. Lùi lại thì trượt ngược. Dùng cho các màn không có WebView.
Route<T> lumiaRoute<T>(WidgetBuilder builder) {
  if (AppSettings.instance.transStyle != 0) {
    return styledRoute<T>(builder, AppSettings.instance.transStyle);
  }
  return PageRouteBuilder<T>(
    transitionDuration: const Duration(milliseconds: 260),
    reverseTransitionDuration: const Duration(milliseconds: 220),
    pageBuilder: (context, _, __) => builder(context),
    transitionsBuilder: (context, anim, secondary, child) {
      final t = CurvedAnimation(
          parent: anim, curve: Curves.easeOutCubic, reverseCurve: Curves.easeInCubic);
      final out = CurvedAnimation(parent: secondary, curve: Curves.easeInOutCubic);
      return SlideTransition(
        position: Tween<Offset>(begin: Offset.zero, end: const Offset(0, -0.08)).animate(out),
        child: SlideTransition(
          position: Tween<Offset>(begin: const Offset(0, 1), end: Offset.zero).animate(t),
          child: MotionSnapshot(motions: [anim, secondary], child: child),
        ),
      );
    },
  );
}

/// Chuyển cảnh kéo rèm: màn mới đi một mạch từ dưới lên rồi dừng, không nảy ngược xuống.
/// Màn cũ nhích lên theo. Lùi lại thì trượt xuống gọn, không nảy.
Route<T> curtainRoute<T>(WidgetBuilder builder) {
  if (AppSettings.instance.transStyle != 0) {
    return styledRoute<T>(builder, AppSettings.instance.transStyle);
  }
  return PageRouteBuilder<T>(
    transitionDuration: const Duration(milliseconds: 360),
    reverseTransitionDuration: const Duration(milliseconds: 260),
    pageBuilder: (context, _, __) => builder(context),
    transitionsBuilder: (context, anim, secondary, child) {
      final rise = CurvedAnimation(
          parent: anim, curve: Curves.easeOutCubic, reverseCurve: Curves.easeInCubic);
      final fade = CurvedAnimation(
          parent: anim, curve: const Interval(0, 0.35, curve: Curves.easeOut));
      final back = CurvedAnimation(parent: secondary, curve: Curves.easeOutCubic);
      return SlideTransition(
        // Màn cũ nhích lên cùng chiều với màn mới.
        position: Tween<Offset>(begin: Offset.zero, end: const Offset(0, -0.02)).animate(back),
        child: SlideTransition(
          position: Tween<Offset>(begin: const Offset(0, 1), end: Offset.zero).animate(rise),
          child: FadeTransition(
            opacity: fade,
            child: MotionSnapshot(motions: [anim, secondary], child: child),
          ),
        ),
      );
    },
  );
}

/// Trang gồm nhiều thẻ (trang phim): nền chỉ mờ dần vào, còn từng thẻ tự đi từ dưới lên (RiseIn).
/// Không trượt cả trang nên các thẻ không bị "hiện nguyên cục".
Route<T> cardsRoute<T>(WidgetBuilder builder) {
  if (AppSettings.instance.transStyle != 0) {
    return styledRoute<T>(builder, AppSettings.instance.transStyle);
  }
  return PageRouteBuilder<T>(
    transitionDuration: const Duration(milliseconds: 220),
    reverseTransitionDuration: const Duration(milliseconds: 220),
    pageBuilder: (context, _, __) => builder(context),
    transitionsBuilder: (context, anim, secondary, child) {
      final t = CurvedAnimation(
          parent: anim, curve: Curves.easeOut, reverseCurve: Curves.easeInCubic);
      return FadeTransition(
        opacity: t,
        child: SlideTransition(
          position: Tween<Offset>(begin: const Offset(0, 0.04), end: Offset.zero).animate(t),
          child: child,
        ),
      );
    },
  );
}

/// Đường cong lò xo giảm chấn mạnh: đi mềm tới đích, không nảy ngược.
class _SpringCurve extends Curve {
  const _SpringCurve({this.damping = 30, this.stiffness = 210});
  final double damping;
  final double stiffness;

  @override
  double transformInternal(double t) {
    final sim = SpringSimulation(
        SpringDescription(mass: 1, stiffness: stiffness, damping: damping),
        0,
        1,
        0);
    // Thời gian mô phỏng ~0,9 giây ứng với cả đoạn animation.
    return sim.x(t * 0.9);
  }
}

/// Các kiểu chuyển cảnh chọn trong Cài đặt (1 lò xo, 2 trục chung, 3 lật 3D, 4 phóng sâu).
/// Mọi kiểu đều chỉ dùng dịch, xoay, phóng và mờ: không làm mờ nền nên không giật trên máy yếu.
Route<T> styledRoute<T>(WidgetBuilder builder, int style) {
  final dur = switch (style) {
    1 => 460,
    3 => 400,
    _ => 340,
  };
  return PageRouteBuilder<T>(
    transitionDuration: Duration(milliseconds: dur),
    reverseTransitionDuration: const Duration(milliseconds: 280),
    pageBuilder: (context, _, __) => builder(context),
    transitionsBuilder: (context, anim, secondary, child) {
      final page = MotionSnapshot(motions: [anim, secondary], child: child);
      final out = CurvedAnimation(parent: secondary, curve: Curves.easeInOutCubic);
      switch (style) {
        case 1: // Lò xo: bật lên mềm từ dưới; đóng thì trượt hẳn xuống khỏi màn hình.
          const spring = _SpringCurve();
          return ScaleTransition(
            scale: Tween<double>(begin: 1, end: 0.95).animate(out),
            child: AnimatedBuilder(
              animation: anim,
              child: page,
              builder: (context, c) {
                final v = anim.value;
                final double dy, scale, opacity;
                if (anim.status == AnimationStatus.reverse) {
                  final q = Curves.easeInOutCubic.transform(1 - v);
                  dy = q;
                  scale = 1 - 0.08 * q;
                  opacity = 1;
                } else {
                  final k = spring.transform(v);
                  dy = 0.14 * (1 - k);
                  scale = 0.88 + 0.12 * k;
                  opacity = (v / 0.3).clamp(0.0, 1.0).toDouble();
                }
                return Opacity(
                  opacity: opacity,
                  child: FractionalTranslation(
                    translation: Offset(0, dy),
                    child: Transform.scale(scale: scale, child: c),
                  ),
                );
              },
            ),
          );
        case 2: // Trục chung: trang mới trượt lên một đoạn ngắn và hiện dần, trang cũ mờ đi.
          final k = CurvedAnimation(
              parent: anim,
              curve: Curves.easeOutCubic,
              reverseCurve: Curves.easeInCubic);
          final f = CurvedAnimation(
              parent: anim, curve: const Interval(0.15, 1, curve: Curves.easeOut));
          return FadeTransition(
            opacity: Tween<double>(begin: 1, end: 0.0).animate(
                CurvedAnimation(parent: secondary, curve: const Interval(0, 0.6))),
            child: SlideTransition(
              position: Tween<Offset>(begin: Offset.zero, end: const Offset(0, -0.08))
                  .animate(out),
              child: FadeTransition(
                opacity: f,
                child: SlideTransition(
                  position: Tween<Offset>(
                          begin: const Offset(0, 0.12), end: Offset.zero)
                      .animate(k),
                  child: page,
                ),
              ),
            ),
          );
        case 3: // Lật 3D: trang mới dựng lên quanh cạnh đáy như lật thẻ.
          final k = CurvedAnimation(
              parent: anim,
              curve: Curves.easeOutCubic,
              reverseCurve: Curves.easeInCubic);
          return AnimatedBuilder(
            animation: k,
            child: page,
            builder: (context, c) {
              final t = 1 - k.value;
              return Opacity(
                opacity: (1 - t * 1.4).clamp(0.0, 1.0).toDouble(),
                child: Transform(
                  alignment: Alignment.bottomCenter,
                  transform: Matrix4.identity()
                    ..setEntry(3, 2, 0.0012)
                    ..rotateX(-0.9 * t),
                  child: c,
                ),
              );
            },
          );
        default: // 4. Phóng sâu: trang mới từ xa lao tới, trang cũ lùi sâu ra sau.
          final k = CurvedAnimation(
              parent: anim,
              curve: Curves.easeOutQuart,
              reverseCurve: Curves.easeInCubic);
          return ScaleTransition(
            scale: Tween<double>(begin: 1, end: 0.86).animate(out),
            child: FadeTransition(
              opacity: Tween<double>(begin: 1, end: 0.5).animate(out),
              child: FadeTransition(
                opacity: k,
                child: ScaleTransition(
                  scale: Tween<double>(begin: 1.18, end: 1).animate(k),
                  child: page,
                ),
              ),
            ),
          );
      }
    },
  );
}
