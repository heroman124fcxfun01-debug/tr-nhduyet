import 'dart:ui' as ui;

import 'package:flutter/material.dart';

/// Khối kính lỏng trong suốt kiểu iPhone: làm mờ nền phía sau, phủ lớp trắng
/// mỏng có vệt sáng ở mép trên. Lưu ý: nền là trang web (WebView) thì Android
/// có thể không làm mờ được, khi đó vẫn thấy lớp kính mờ trong suốt.
class GlassBox extends StatelessWidget {
  const GlassBox({
    super.key,
    required this.child,
    this.radius = 99,
    this.padding,
    this.height,
    this.width,
    this.blur = 22,
    this.tint,
  });

  final Widget child;
  final double radius;
  final EdgeInsetsGeometry? padding;
  final double? height;
  final double? width;

  /// 0 = không làm mờ nền (rẻ hơn, dùng cho các thẻ trong danh sách).
  final double blur;

  /// Màu nhấn nhẹ phủ lên kính (ví dụ ô đang chọn).
  final Color? tint;

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    final r = BorderRadius.circular(radius);
    return DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: r,
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: dark ? 0.3 : (blur > 0 ? 0.16 : 0.09)),
            blurRadius: blur > 0 ? 18 : 10,
            offset: Offset(0, blur > 0 ? 6 : 3),
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: r,
        child: blur > 0
            ? BackdropFilter(
                filter: ui.ImageFilter.blur(sigmaX: blur, sigmaY: blur),
                child: _body(dark, r),
              )
            : _body(dark, r),
      ),
    );
  }

  Widget _body(bool dark, BorderRadius r) {
    final base = dark
        ? [Colors.white.withValues(alpha: 0.20), Colors.white.withValues(alpha: 0.07)]
        : [Colors.white.withValues(alpha: 0.62), Colors.white.withValues(alpha: 0.30)];
    final t = tint;
    return Container(
      height: height,
      width: width,
      padding: padding,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        borderRadius: r,
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: t == null
              ? base
              : [t.withValues(alpha: 0.55), t.withValues(alpha: 0.25)],
        ),
        border: Border.all(
          color: Colors.white.withValues(alpha: dark ? 0.28 : 0.75),
          width: 1,
        ),
      ),
      child: child,
    );
  }
}

/// Nền có vài đốm màu mờ để lớp kính trong suốt nhìn ra là kính.
class GlassBackdrop extends StatelessWidget {
  const GlassBackdrop({super.key});

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    Widget blob(Color c, Alignment a, double size) => Align(
          alignment: a,
          child: Container(
            width: size,
            height: size,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              gradient: RadialGradient(colors: [
                c.withValues(alpha: dark ? 0.22 : 0.32),
                c.withValues(alpha: 0),
              ]),
            ),
          ),
        );
    return IgnorePointer(
      child: Stack(
        children: [
          blob(const Color(0xFF7FB5FF), const Alignment(-1.1, -0.7), 380),
          blob(const Color(0xFFFFB3D9), const Alignment(1.1, 0.5), 360),
        ],
      ),
    );
  }
}
