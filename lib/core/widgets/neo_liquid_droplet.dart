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

/// Giọt nước nhảy qua các mục, có độ đàn hồi: chạy tới vị trí mới bằng lò xo
/// (vọt qua rồi dội lại), giãn ngang và dẹt xuống khi đang trượt.
/// Phải đặt trực tiếp trong một [Stack] như [Positioned].
class ElasticDroplet extends StatefulWidget {
  const ElasticDroplet({
    super.key,
    required this.left,
    required this.width,
    this.top = 0,
    this.bottom = 0,
    this.radius,
  });

  final double left;
  final double width;
  final double top;
  final double bottom;
  final double? radius;

  @override
  State<ElasticDroplet> createState() => _ElasticDropletState();
}

class _ElasticDropletState extends State<ElasticDroplet>
    with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 720),
  );
  static const _spring = ElasticOutCurve(0.62);
  late double _fromLeft = widget.left;
  late double _fromWidth = widget.width;
  late double _toLeft = widget.left;
  late double _toWidth = widget.width;

  @override
  void initState() {
    super.initState();
    _c.value = 1;
  }

  @override
  void didUpdateWidget(ElasticDroplet old) {
    super.didUpdateWidget(old);
    if (old.left != widget.left || old.width != widget.width) {
      final p = _spring.transform(_c.value);
      _fromLeft = _fromLeft + (_toLeft - _fromLeft) * p;
      _fromWidth = _fromWidth + (_toWidth - _fromWidth) * p;
      _toLeft = widget.left;
      _toWidth = widget.width;
      _c.forward(from: 0);
    }
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _c,
      builder: (context, _) {
        final t = _c.value;
        final p = _spring.transform(t);
        final left = _fromLeft + (_toLeft - _fromLeft) * p;
        final width = _fromWidth + (_toWidth - _fromWidth) * p;
        // Càng đi xa càng giãn; giãn mạnh nhất ở đầu hành trình rồi co lại.
        final dist = ((_toLeft - _fromLeft).abs() / 140).clamp(0.0, 1.0);
        final wobble = math.sin(math.pi * math.min(t * 1.6, 1.0)) *
            (0.06 + 0.2 * dist);
        return Positioned(
          left: left,
          width: width,
          top: widget.top,
          bottom: widget.bottom,
          child: NeoLiquidGlassDropletPill(
            stretchX: 1 + wobble,
            squishY: 1 - wobble * 0.55,
            radius: widget.radius,
            child: const SizedBox.expand(),
          ),
        );
      },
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

  /// Giọt trong suốt: gần như không có màu nền, chỉ còn viền sáng, vệt phản
  /// chiếu và đổ bóng rất nhẹ để thấy được chữ và nền phía sau.
  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;
    if (w <= 1 || h <= 1) return;

    final cr = math.min(corner ?? double.infinity, math.min(w, h) / 2.0);
    final rect = Offset.zero & size;
    final rrect = RRect.fromRectAndRadius(rect, Radius.circular(cr));

    // Bóng đổ mềm, rất nhạt.
    canvas.drawRRect(
      rrect.shift(const Offset(0, 2.5)),
      Paint()
        ..color = isDark ? const Color(0x40000000) : const Color(0x1A1B2A44)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 5),
    );

    canvas.save();
    canvas.clipRRect(rrect);

    // Thân giọt: gần như trong suốt, sáng nhẹ ở trên, tối nhẹ ở đáy.
    canvas.drawRRect(
      rrect,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: isDark
              ? const [Color(0x2EFFFFFF), Color(0x0AFFFFFF), Color(0x1AFFFFFF)]
              : const [Color(0x66FFFFFF), Color(0x0FFFFFFF), Color(0x2DFFFFFF)],
        ).createShader(rect),
    );

    // Vệt sáng hình vòm ở góc trên trái.
    canvas.drawRRect(
      rrect,
      Paint()
        ..shader = RadialGradient(
          center: const Alignment(-0.3, -0.7),
          radius: 0.9,
          colors: [
            Colors.white.withValues(alpha: isDark ? 0.26 : 0.55),
            Colors.white.withValues(alpha: 0.0),
          ],
        ).createShader(rect),
    );

    // Viền trong tối nhẹ ở đáy để có chiều sâu thấu kính.
    final bevel = math.min(3.0, h * 0.12);
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        rect.deflate(bevel * 0.55),
        Radius.circular(math.max(1.0, cr - bevel * 0.55)),
      ),
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = bevel
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          stops: const [0.0, 0.55, 1.0],
          colors: [
            Colors.white.withValues(alpha: isDark ? 0.3 : 0.7),
            const Color(0x00000000),
            Colors.white.withValues(alpha: isDark ? 0.22 : 0.5),
          ],
        ).createShader(rect),
    );

    // Chấm sáng nhỏ.
    final glintR = (math.min(w, h) * 0.062).clamp(1.4, 2.6);
    canvas.drawCircle(
      Offset(math.max(cr * 0.62, glintR * 2.2), (h * 0.22).clamp(4.0, 10.0)),
      glintR,
      Paint()..color = Colors.white.withValues(alpha: 0.95),
    );

    canvas.restore();

    // Viền ngoài trắng mảnh, sáng hơn ở trên.
    canvas.drawRRect(
      rrect.deflate(0.6),
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.2
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            Colors.white.withValues(alpha: isDark ? 0.75 : 0.95),
            Colors.white.withValues(alpha: isDark ? 0.18 : 0.4),
            Colors.white.withValues(alpha: isDark ? 0.5 : 0.8),
          ],
        ).createShader(rect),
    );
  }

  @override
  bool shouldRepaint(covariant _LiquidDropletPainter oldDelegate) {
    return oldDelegate.isDark != isDark ||
        oldDelegate.borderWidth != borderWidth ||
        oldDelegate.shadowOffset != shadowOffset ||
        oldDelegate.corner != corner;
  }
}
