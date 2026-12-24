import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';

/// Bộ lọc nền của kính lỏng kiểu iPhone: làm mờ rồi đẩy màu phía sau đậm lên một chút,
/// nên cảnh nhìn xuyên qua kính trông "sống" chứ không phải một lớp mờ xám.
ui.ImageFilter liquidBackdrop(double blur, {double saturation = 1.25}) {
  final s = saturation;
  const lr = 0.2126, lg = 0.7152, lb = 0.0722;
  return ui.ImageFilter.compose(
    outer: ui.ImageFilter.blur(sigmaX: blur, sigmaY: blur),
    inner: ui.ColorFilter.matrix(<double>[
      lr * (1 - s) + s, lg * (1 - s), lb * (1 - s), 0, 0,
      lr * (1 - s), lg * (1 - s) + s, lb * (1 - s), 0, 0,
      lr * (1 - s), lg * (1 - s), lb * (1 - s) + s, 0, 0,
      0, 0, 0, 1, 0,
    ]),
  );
}

/// Bóng mềm chỉ ở phía ngoài mặt kính: không lọt vào trong làm đục lớp kính trong suốt.
void paintOuterShadow(
  Canvas canvas,
  RRect face, {
  required Color color,
  double sigma = 10,
  Offset offset = Offset.zero,
}) {
  final rect = face.outerRect;
  canvas.save();
  canvas.clipPath(Path.combine(
    PathOperation.difference,
    Path()..addRect(rect.inflate(sigma * 4 + offset.distance + 4)),
    Path()..addRRect(face),
  ));
  canvas.drawRRect(
    face.shift(offset),
    Paint()
      ..color = color
      ..maskFilter = MaskFilter.blur(BlurStyle.normal, sigma),
  );
  canvas.restore();
}

/// Độ sáng của viền theo hướng pháp tuyến của mép (độ, tính theo chiều kim đồng hồ từ trục x;
/// 270 = mép quay lên trên). Ánh sáng đến từ trên trái bắt vào mép nổi, còn mép đối diện
/// (dưới phải) sáng lên vì ánh sáng đi xuyên qua tấm kính; hai góc còn lại gần như tối.
double _rimLevel(double deg) {
  double lobe(double centre, double sigma) {
    var d = (deg - centre) % 360;
    if (d > 180) d -= 360;
    final q = d / sigma;
    return math.exp(-q * q);
  }

  return (0.10 + 1.0 * lobe(225, 52) + 0.72 * lobe(45, 46)).clamp(0.0, 1.0).toDouble();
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
}) {
  if (rect.isEmpty) return;
  final r = math.min(radius, rect.shortestSide / 2);
  final face = RRect.fromRectAndRadius(rect, Radius.circular(r));
  double a(double v) => (v * strength).clamp(0.0, 1.0).toDouble();

  // 1. Vành tối mảnh: kính vẫn tách khỏi nền sáng.
  canvas.drawRRect(
    face.deflate(0.4),
    Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 0.8
      ..color = (dark ? Colors.black : const Color(0xFF1B2540))
          .withValues(alpha: dark ? 0.42 : 0.13),
  );

  // 2. Ánh sáng mềm ở mép trong, sáng nhất phía trên.
  canvas.save();
  canvas.clipRRect(face);
  canvas.drawRRect(
    face.deflate(1.0),
    Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 5
      ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 2.4)
      ..shader = LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: [
          Colors.white.withValues(alpha: a(dark ? 0.34 : 0.55)),
          Colors.white.withValues(alpha: a(dark ? 0.05 : 0.10)),
          Colors.white.withValues(alpha: a(dark ? 0.16 : 0.30)),
        ],
        stops: const [0, 0.55, 1],
      ).createShader(rect),
  );
  canvas.restore();

  // 3. Viền sắc: độ sáng đổi theo hướng của mép. Cạnh thẳng một màu, bốn góc quét theo góc.
  final rim = face.deflate(0.8 + width / 2);
  Color rimColor(double deg) =>
      Colors.white.withValues(alpha: a(_rimLevel(deg) * (dark ? 0.95 : 1.0)));
  Paint stroke() => Paint()
    ..style = PaintingStyle.stroke
    ..strokeWidth = width;
  void piece(Rect clip, Paint p) {
    canvas.save();
    canvas.clipRect(clip, doAntiAlias: false);
    canvas.drawRRect(rim, p);
    canvas.restore();
  }

  final l = rect.left, t = rect.top, rr = rect.right, b = rect.bottom;
  if (rr - r > l + r) {
    piece(Rect.fromLTRB(l + r, t, rr - r, t + r), stroke()..color = rimColor(270));
    piece(Rect.fromLTRB(l + r, b - r, rr - r, b), stroke()..color = rimColor(90));
  }
  if (b - r > t + r) {
    piece(Rect.fromLTRB(l, t + r, l + r, b - r), stroke()..color = rimColor(180));
    piece(Rect.fromLTRB(rr - r, t + r, rr, b - r), stroke()..color = rimColor(0));
  }
  void corner(Offset c, double fromDeg, Rect clip) {
    const n = 6;
    final colors = <Color>[for (var k = 0; k <= n; k++) rimColor(fromDeg + 90 * k / n)];
    final stops = <double>[for (var k = 0; k <= n; k++) k / n];
    piece(
      clip,
      stroke()
        ..shader = ui.Gradient.sweep(
          c,
          colors,
          stops,
          TileMode.clamp,
          fromDeg * math.pi / 180,
          (fromDeg + 90) * math.pi / 180,
        ),
    );
  }

  corner(Offset(l + r, t + r), 180, Rect.fromLTWH(l, t, r, r));
  corner(Offset(rr - r, t + r), 270, Rect.fromLTWH(rr - r, t, r, r));
  corner(Offset(rr - r, b - r), 0, Rect.fromLTWH(rr - r, b - r, r, r));
  corner(Offset(l + r, b - r), 90, Rect.fromLTWH(l, b - r, r, r));
}

/// Viên kính "giọt nước" trượt trên dock: kính trong, soi phóng to phần nằm dưới nó,
/// có vệt sáng bóng và mép bắt ánh như các nút kính của iOS 26.
/// Kích thước do bên ngoài điều khiển từng khung hình để nó co giãn như thạch.
class LiquidLens extends StatelessWidget {
  const LiquidLens({
    super.key,
    required this.size,
    required this.dark,
    required this.tint,
    this.press = 0,
    this.magnify = 1.16,
  });

  final Size size;
  final bool dark;
  final Color tint;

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
          CustomPaint(painter: _LensGlassPainter(dark, tint, press)),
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
  _LensGlassPainter(this.dark, this.tint, this.press);
  final bool dark;
  final Color tint;
  final double press;

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;
    final rect = Offset.zero & size;
    final r = size.shortestSide / 2;
    final face = RRect.fromRectAndRadius(rect, Radius.circular(r));
    final lift = press * 0.6;

    // Mặt kính trong, sáng hơn nền dock một chút.
    canvas.drawRRect(
      face,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            Colors.white.withValues(alpha: (dark ? 0.20 : 0.26) + lift * 0.10),
            Colors.white.withValues(alpha: (dark ? 0.07 : 0.08) + lift * 0.05),
          ],
        ).createShader(rect),
    );
    canvas.drawRRect(face, Paint()..color = tint.withValues(alpha: dark ? 0.16 : 0.12));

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

    paintGlassEdge(canvas, rect, r, dark: dark, strength: 1 + 0.25 * press, width: 1.3);
  }

  @override
  bool shouldRepaint(_LensGlassPainter o) => true;
}
