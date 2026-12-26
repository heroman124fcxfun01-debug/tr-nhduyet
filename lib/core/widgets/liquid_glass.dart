import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../theme/lux.dart';

/// Bóng mềm chỉ ở phía ngoài mặt kính: không lọt vào trong làm đục lớp kính trong suốt.
void paintOuterShadow(
  Canvas canvas,
  RRect face, {
  required Color color,
  double sigma = 10,
  Offset offset = Offset.zero,
}) {
  canvas.drawRRect(
    face.shift(offset),
    Paint()
      ..color = color
      ..maskFilter = MaskFilter.blur(BlurStyle.normal, sigma),
  );
}

/// Mép kính lỏng: vành tối cực mảnh ở ngoài cùng, ánh sáng mềm chạy dọc mép trong
/// (như bề dày tấm kính) và đường viền sắc sáng ở góc trên trái, dưới phải.
void paintGlassEdge(
  Canvas canvas,
  Rect rect,
  double radius, {
  required bool dark,
  double strength = 1,
  double width = 1.2,
  bool thread = true,
}) {
  if (rect.isEmpty) return;
  final r = math.min(radius, rect.shortestSide / 2);
  final face = RRect.fromRectAndRadius(rect, Radius.circular(r));
  double a(double v) => (v * strength).clamp(0.0, 1.0).toDouble();

  // Vành tối mảnh: kính vẫn tách khỏi nền sáng.
  canvas.drawRRect(
    face.deflate(0.4),
    Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 0.8
      ..color = (dark ? Colors.black : const Color(0xFF1B2540))
          .withValues(alpha: dark ? 0.42 : 0.13),
  );

  // Sợi vàng mảnh nằm ngay trong viền sáng.
  if (thread) paintGoldThread(canvas, face, width: 1.1, alpha: a(dark ? 0.7 : 0.9), inset: 2.0);

  // Viền sáng một nét: sáng ở góc trên trái và dưới phải. Không làm mờ, không cắt hình.
  canvas.drawRRect(
    face.deflate(0.8 + width / 2),
    Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = width
      ..shader = LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: [
          Colors.white.withValues(alpha: a(dark ? 0.75 : 1.0)),
          Colors.white.withValues(alpha: a(dark ? 0.12 : 0.25)),
          Colors.white.withValues(alpha: a(dark ? 0.55 : 0.80)),
        ],
        stops: const [0, 0.5, 1],
      ).createShader(rect),
  );
}

/// Viên kính "giọt nước" trượt trên dock: kính trong, soi phóng to phần nằm dưới nó,
/// có vệt sáng bóng và mép bắt ánh như các nút kính của iOS 26.
/// Kích thước do bên ngoài điều khiển từng khung hình để nó co giãn như thạch.
class LiquidLens extends StatelessWidget {
  const LiquidLens({
    super.key,
    required this.size,
    required this.dark,
    this.tint = Colors.transparent,
    this.rim = false,
    this.press = 0,
    this.magnify = 1.16,
  });

  final Size size;
  final bool dark;
  final Color tint;

  /// Viền vàng rõ quanh giọt nước (mục đang chọn trên dock).
  final bool rim;

  /// 0..1: đang bị nhấn giữ thì phồng lên và sáng hơn.
  final double press;

  /// Độ phóng to của phần nằm dưới viên kính.
  final double magnify;

  @override
  Widget build(BuildContext context) {
    return SizedBox.fromSize(
      size: size,
      child: Stack(
        clipBehavior: Clip.none,
        fit: StackFit.expand,
        children: [
          CustomPaint(painter: _LensShadowPainter(dark, press)),
          // Kính lúp phải đọc lại hình phía sau ở mỗi khung nên chỉ bật khi viên kính đang chạy / bị nhấn.
          if (magnify > 1.005)
            RawMagnifier(
              size: size,
              magnificationScale: magnify,
              decoration: const MagnifierDecoration(shape: StadiumBorder()),
            )
          else
            const SizedBox.shrink(),
          CustomPaint(painter: _LensGlassPainter(dark, tint, press, rim)),
        ],
      ),
    );
  }
}

class _LensShadowPainter extends CustomPainter {
  _LensShadowPainter(this.dark, this.press);
  final bool dark;
  final double press;

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;
    final face = RRect.fromRectAndRadius(
        Offset.zero & size, Radius.circular(size.shortestSide / 2));
    paintOuterShadow(
      canvas,
      face,
      color: Colors.black.withValues(alpha: (dark ? 0.30 : 0.14) * (1 + 0.4 * press)),
      sigma: 4 + 2 * press,
      offset: Offset(0, 2.5 + 2 * press),
    );
  }

  @override
  bool shouldRepaint(_LensShadowPainter o) => true;
}

class _LensGlassPainter extends CustomPainter {
  _LensGlassPainter(this.dark, this.tint, this.press, this.rim);
  final bool dark;
  final Color tint;
  final double press;
  final bool rim;

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;
    final rect = Offset.zero & size;
    final r = size.shortestSide / 2;
    final face = RRect.fromRectAndRadius(rect, Radius.circular(r));
    final lift = press * 0.6;

    // Mặt kính trong, sáng hơn nền dock một chút; giữa hơi sẫm để thấy độ dày giọt nước.
    canvas.drawRRect(
      face,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            Colors.white.withValues(alpha: (dark ? 0.20 : 0.36) + lift * 0.10),
            (dark ? Colors.white : Colors.black).withValues(alpha: 0.05 + lift * 0.02),
            Colors.white.withValues(alpha: (dark ? 0.09 : 0.22) + lift * 0.05),
          ],
          stops: const [0, 0.55, 1],
        ).createShader(rect),
    );
    if (tint.a > 0) {
      canvas.drawRRect(face, Paint()..color = tint.withValues(alpha: dark ? 0.16 : 0.12));
    }

    canvas.save();
    canvas.clipRRect(face);
    // Ánh sáng hắt vào góc trên trái.
    canvas.drawRect(
      rect,
      Paint()
        ..shader = RadialGradient(
          center: const Alignment(-0.55, -0.8),
          radius: 0.95,
          colors: [
            Colors.white.withValues(alpha: (dark ? 0.34 : 0.40) + lift * 0.10),
            Colors.white.withValues(alpha: 0),
          ],
        ).createShader(rect),
    );
    // Vệt bóng cong ở nửa trên.
    final streak = RRect.fromRectAndRadius(
      Rect.fromLTWH(size.width * 0.14, size.height * 0.07, size.width * 0.72,
          size.height * 0.34),
      Radius.circular(size.height * 0.17),
    );
    canvas.drawRRect(
      streak,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            Colors.white.withValues(alpha: dark ? 0.30 : 0.36),
            Colors.white.withValues(alpha: 0),
          ],
        ).createShader(streak.outerRect),
    );
    // Ánh sáng lọt qua kính hắt lên đáy.
    canvas.drawRect(
      rect,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.bottomCenter,
          end: Alignment.topCenter,
          colors: [
            Colors.white.withValues(alpha: dark ? 0.16 : 0.20),
            Colors.white.withValues(alpha: 0),
          ],
          stops: const [0, 0.38],
        ).createShader(rect),
    );
    canvas.restore();

    paintGlassEdge(canvas, rect, r, dark: dark, strength: 1 + 0.25 * press, width: 1.3, thread: !rim);
    if (rim) paintGoldThread(canvas, face, width: 1.6, alpha: 1, inset: 0.2);
  }

  @override
  bool shouldRepaint(_LensGlassPainter o) => true;
}
