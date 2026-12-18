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
  });

  final Widget child;
  final double radius;
  final EdgeInsetsGeometry? padding;
  final double? height;
  final double? width;
  final double blur;

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    final r = BorderRadius.circular(radius);
    return DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: r,
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: dark ? 0.35 : 0.16),
            blurRadius: 18,
            offset: const Offset(0, 6),
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: r,
        child: BackdropFilter(
          filter: ui.ImageFilter.blur(sigmaX: blur, sigmaY: blur),
          child: Container(
            height: height,
            width: width,
            padding: padding,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              borderRadius: r,
              gradient: LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: dark
                    ? [
                        Colors.white.withValues(alpha: 0.20),
                        Colors.white.withValues(alpha: 0.07),
                      ]
                    : [
                        Colors.white.withValues(alpha: 0.62),
                        Colors.white.withValues(alpha: 0.30),
                      ],
              ),
              border: Border.all(
                color: Colors.white.withValues(alpha: dark ? 0.28 : 0.75),
                width: 1,
              ),
            ),
            child: child,
          ),
        ),
      ),
    );
  }
}
