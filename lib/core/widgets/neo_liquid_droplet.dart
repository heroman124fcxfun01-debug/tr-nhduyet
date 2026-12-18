import 'dart:math' as math;
import 'package:flutter/material.dart';
import '../theme/app_theme.dart';

/// 3D Sculpted Crystal Water-Droplet Pill ported from `NeoLiquidGlassDropletPill`.
/// Renders multi-layer soft lift shadow, refractive dome body, inner meniscus bevel,
/// glint dot, and crisp Fresnel rim.
class NeoLiquidGlassDropletPill extends StatelessWidget {
  const NeoLiquidGlassDropletPill({
    super.key,
    this.borderWidth = 1.65,
    this.shadowOffset = 1.2,
    this.stretchX = 1.0,
    this.squishY = 1.0,
    this.radius,
    this.child,
  });

  final double borderWidth;
  final double shadowOffset;
  final double stretchX;
  final double squishY;

  /// Bo góc; để trống là viên thuốc tròn hết cỡ.
  final double? radius;
  final Widget? child;

  @override
  Widget build(BuildContext context) {
    final isDark = context.neo.isDark;
    return Transform(
      alignment: Alignment.center,
      transform: Matrix4.diagonal3Values(stretchX, squishY, 1.0),
      child: CustomPaint(
        painter: _LiquidDropletPainter(
          isDark: isDark,
          borderWidth: math.max(borderWidth, 1.55),
          shadowOffset: shadowOffset,
          corner: radius,
        ),
        child: child,
      ),
    );
  }
}

class _LiquidDropletPainter extends CustomPainter {
  _LiquidDropletPainter({
    required this.isDark,
    required this.borderWidth,
    required this.shadowOffset,
    this.corner,
  });

  final double? corner;
  final bool isDark;
  final double borderWidth;
  final double shadowOffset;

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;
    if (w <= 1 || h <= 1) return;

    final cr = math.min(corner ?? double.infinity, math.min(w, h) / 2.0);
    final radius = Radius.circular(cr);
    final rect = Offset.zero & size;
    final rrect = RRect.fromRectAndRadius(rect, radius);

    // 1. Multi-layer soft 3D lift & contact shadow
    final extra = math.max(0.0, shadowOffset);
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        rect.shift(Offset(0.6 + extra * 0.3, 3.0 + extra * 0.5)),
        radius,
      ),
      Paint()..color = isDark ? const Color(0x5E000000) : const Color(0x28181410),
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        rect.shift(Offset(0.3, 1.5 + extra * 0.25)),
        radius,
      ),
      Paint()..color = isDark ? const Color(0x78000000) : const Color(0x3E181410),
    );

    canvas.save();
    canvas.clipRRect(rrect);

    // 2. Convex refractive lens body
    final bodyPaint = Paint()
      ..shader = LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        stops: const [0.0, 0.25, 0.57, 0.83, 1.0],
        colors: isDark
            ? const [
                Color(0x64FFFFFF),
                Color(0x28DCE2EC),
                Color(0x460D1017),
                Color(0x58141822),
                Color(0x52E2E8F0),
              ]
            : const [
                Color(0xF2FFFFFF),
                Color(0x9EFDFBF7),
                Color(0x5EE2DCD2),
                Color(0x96ABA295),
                Color(0xDCEEE8DE),
              ],
      ).createShader(rect);
    canvas.drawRRect(rrect, bodyPaint);

    // 3. Radial dome highlight
    final domePaint = Paint()
      ..shader = RadialGradient(
        center: const Alignment(-0.24, -0.52),
        radius: 0.78,
        stops: const [0.0, 0.47, 1.0],
        colors: isDark
            ? [
                Colors.white.withValues(alpha: 0.32),
                Colors.white.withValues(alpha: 0.08),
                Colors.transparent,
              ]
            : [
                Colors.white.withValues(alpha: 0.78),
                Colors.white.withValues(alpha: 0.20),
                Colors.transparent,
              ],
      ).createShader(rect);
    canvas.drawRRect(rrect, domePaint);

    // 4. Inner 3D meniscus bevel
    final bevelStroke = math.min(3.0, h * 0.14);
    final bevelInset = bevelStroke * 0.55;
    final bevelRect = rect.deflate(bevelInset);
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        bevelRect,
        Radius.circular(math.max(1.0, cr - bevelInset)),
      ),
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = bevelStroke
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          stops: const [0.0, 0.43, 0.82, 1.0],
          colors: isDark
              ? [
                  Colors.white.withValues(alpha: 0.42),
                  const Color(0x36000000),
                  const Color(0x64000000),
                  Colors.white.withValues(alpha: 0.28),
                ]
              : [
                  Colors.white.withValues(alpha: 0.88),
                  const Color(0x281C1917),
                  const Color(0x4E1C1917),
                  Colors.white.withValues(alpha: 0.62),
                ],
        ).createShader(rect),
    );

    // 5. Chấm sáng nhỏ (không vẽ vệt ngang trên/dưới).
    final glintR = (math.min(w, h) * 0.068).clamp(1.5, 2.8);
    canvas.drawCircle(
      Offset(
        math.max(cr * 0.62, glintR * 2.2),
        (h * 0.22).clamp(4.0, 10.0),
      ),
      glintR,
      Paint()..color = Colors.white.withValues(alpha: isDark ? 0.85 : 0.98),
    );

    // 6. Inner Fresnel rim + crisp outer border
    const innerStroke = 1.15;
    final innerInset = borderWidth + innerStroke * 0.35;
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        rect.deflate(innerInset),
        Radius.circular(math.max(1.0, cr - innerInset)),
      ),
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = innerStroke
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          stops: const [0.0, 0.45, 0.85, 1.0],
          colors: [
            Colors.white.withValues(alpha: isDark ? 0.80 : 0.98),
            Colors.white.withValues(alpha: isDark ? 0.18 : 0.28),
            isDark ? const Color(0x40000000) : const Color(0x361C1917),
            Colors.white.withValues(alpha: isDark ? 0.56 : 0.84),
          ],
        ).createShader(rect),
    );

    final halfOuter = borderWidth / 2.0;
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        rect.deflate(halfOuter),
        Radius.circular(math.max(1.0, cr - halfOuter)),
      ),
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = borderWidth
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          stops: const [0.0, 0.50, 1.0],
          colors: isDark
              ? const [
                  Color(0xE8F1F5F9),
                  Color(0xA694A3B8),
                  Color(0xDCE2E8F0),
                ]
              : const [
                  Color(0xC82E2924),
                  Color(0xDE1E1B18),
                  Color(0xF512100E),
                ],
        ).createShader(rect),
    );

    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant _LiquidDropletPainter oldDelegate) {
    return oldDelegate.isDark != isDark ||
        oldDelegate.borderWidth != borderWidth ||
        oldDelegate.shadowOffset != shadowOffset ||
      oldDelegate.corner != corner;
  }
}
