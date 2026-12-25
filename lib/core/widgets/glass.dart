import 'dart:io';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';

import '../app_settings.dart';
import '../media_busy.dart';
import '../theme/neo_shapes.dart';
import 'liquid_glass.dart';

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
    this.shrink = false,
    this.liquid = true,
    this.density,
  });

  /// Độ đục của mặt kính ở mức cài đặt mặc định (bỏ trống = theo loại kính). Menu cần đục hơn để đọc rõ.
  final double? density;

  final Widget child;
  final double radius;
  final EdgeInsetsGeometry? padding;
  final double? height;
  final double? width;

  /// 0 = không làm mờ nền (rẻ hơn, dùng cho các thẻ trong danh sách).
  final double blur;

  /// Màu nhấn nhẹ phủ lên kính (ví dụ ô đang chọn).
  final Color? tint;

  /// true = ôm vừa nội dung (không căn giữa nên không phình ra hết chỗ trống), dùng cho menu xổ.
  final bool shrink;

  /// true = kính lỏng kiểu iPhone (iOS 26): làm mờ kèm tăng độ đậm màu nền, mép sáng bắt ánh
  /// theo hướng, bóng chỉ đổ ra phía ngoài. false = kiểu kính cũ của app.
  final bool liquid;

  /// Màu mặt kính một lớp theo đúng độ trong suốt đã chỉnh trong Cài đặt.
  /// Mọi thẻ, nút, hộp thoại, bảng dùng chung màu này để cả app đồng nhất.
  static Color fill(bool dark) => frost(dark, 0.80);

  /// Kính mờ xám kiểu iPhone: đủ đục để chữ và biểu tượng đọc rõ cả khi phía sau không làm nhòe được
  /// (trang web). [mid] là độ đục ở mức mặc định; thanh trong Cài đặt chỉnh nhạt đi hoặc đặc hẳn.
  static Color frost(bool dark, double mid) {
    final v = AppSettings.instance.glassOpacity;
    final a = v <= 0.5 ? mid - 0.25 * (1 - v * 2) : mid + (1 - mid) * (v - 0.5) * 2;
    return (dark ? const Color(0xFF2A2A31) : const Color(0xFFEDEDF1))
        .withValues(alpha: a.clamp(0.0, 1.0).toDouble());
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      // Thẻ không làm nhòe thì không cần biết có đang phát hay không.
      listenable: blur > 0 ? Listenable.merge([AppSettings.instance, MediaBusy.on]) : AppSettings.instance,
      builder: (context, _) => _build(context),
    );
  }

  Widget _build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    final r = BorderRadius.circular(radius);
    if (liquid) {
      return CustomPaint(
        painter: _GlassShadowPainter(radius, dark),
        child: ClipRRect(
          borderRadius: r,
          child: blur > 0 ? _blurred(context, liquidBackdrop(blur), _body(dark, r)) : _body(dark, r),
        ),
      );
    }
    return DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: r,
        boxShadow: [
          // Bóng sát mép cho cảm giác khối kính dày, rồi bóng rộng mềm phía dưới.
          BoxShadow(
            color: Colors.black.withValues(alpha: dark ? 0.35 : 0.10),
            blurRadius: 4,
            offset: const Offset(0, 1.5),
          ),
          BoxShadow(
            color: Colors.black.withValues(alpha: dark ? 0.30 : (blur > 0 ? 0.16 : 0.09)),
            blurRadius: blur > 0 ? 24 : 12,
            offset: Offset(0, blur > 0 ? 9 : 4),
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: r,
        child: blur > 0
            ? _blurred(context, ui.ImageFilter.blur(sigmaX: blur, sigmaY: blur), _body(dark, r))
            : _body(dark, r),
      ),
    );
  }

  /// Làm nhòe nền, tạm tắt khi trang / menu chứa nó đang chuyển cảnh (tính lại mỗi khung rất nặng).
  Widget _blurred(BuildContext context, ui.ImageFilter filter, Widget body) {
    final anim = ModalRoute.of(context)?.animation;
    final busy = MediaBusy.on.value;
    if (anim == null) return BackdropFilter(enabled: !busy, filter: filter, child: body);
    return AnimatedBuilder(
      animation: anim,
      child: body,
      builder: (_, child) => BackdropFilter(
        enabled: !busy &&
            anim.status != AnimationStatus.forward &&
            anim.status != AnimationStatus.reverse,
        filter: filter,
        child: child,
      ),
    );
  }

  Widget _body(bool dark, BorderRadius r) {
    // Độ đục chỉnh trong cài đặt: 0.5 là mức mặc định; có thể pha màu kính.
    final st = AppSettings.instance;
    final mix = st.glassTint == 0 ? null : Color(st.glassTint);
    // Pha màu kiểu nhỏ mực vào nước: kính vẫn trong như cũ, màu chỉ loang nhẹ thành mảng và sóng.
    final mid = density ?? (liquid ? 0.76 : 0.80);
    // Mép trên sáng hơn một chút cho ra khối kính.
    var face = frost(dark, mid);
    // Không làm nhòe được thì mặt kính phải đục hơn để chữ vẫn đọc rõ.
    if (blur > 0 && MediaBusy.on.value && face.a < 0.9) face = face.withValues(alpha: 0.9);
    final shown = [Color.lerp(face, Colors.white.withValues(alpha: face.a), dark ? 0.05 : 0.35)!, face];
    final t = tint;
    return Container(
      height: height,
      width: width,
      decoration: BoxDecoration(
        borderRadius: r,
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: t == null
              ? shown
              : liquid
                  ? [t.withValues(alpha: 0.50), t.withValues(alpha: 0.22)]
                  : [t.withValues(alpha: 0.55), t.withValues(alpha: 0.25)],
        ),
      ),
      child: CustomPaint(
        painter: mix == null || t != null
            ? null
            : _InkPainter(mix, dark ? 1.25 : 1.0, st.glassOpacity),
        child: CustomPaint(
          // Vệt sáng cong ở nửa trên nằm dưới nội dung; viền sáng bóng nằm trên cùng.
          painter: liquid ? _LiquidGlossPainter(radius, dark) : _LiquidSheenPainter(radius, dark),
          foregroundPainter:
              liquid ? _GlassEdgePainter(radius, dark) : _LiquidRimPainter(radius, dark),
          child: Container(
            padding: padding,
            alignment: shrink ? null : Alignment.center,
            child: child,
          ),
        ),
      ),
    );
  }
}


RRect _liquidFace(Size size, double radius) {
  final half = size.shortestSide / 2;
  return RRect.fromRectAndRadius(
      Offset.zero & size, Radius.circular(radius < half ? radius : half));
}

/// Bóng của khối kính lỏng: chỉ đổ ra phía ngoài (không làm bẩn bên trong lớp kính trong suốt).
class _GlassShadowPainter extends CustomPainter {
  _GlassShadowPainter(this.radius, this.dark);
  final double radius;
  final bool dark;

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;
    final face = _liquidFace(size, radius);
    paintOuterShadow(canvas, face,
        color: Colors.black.withValues(alpha: dark ? 0.36 : 0.13),
        sigma: 10,
        offset: const Offset(0, 6));
    paintOuterShadow(canvas, face,
        color: Colors.black.withValues(alpha: dark ? 0.30 : 0.10),
        sigma: 2,
        offset: const Offset(0, 1.5));
  }

  @override
  bool shouldRepaint(_GlassShadowPainter o) => o.radius != radius || o.dark != dark;
}

/// Ánh sáng trên mặt kính lỏng: dải sáng rộng hắt từ trái, nửa trên sáng hơn nửa dưới.
class _LiquidGlossPainter extends CustomPainter {
  _LiquidGlossPainter(this.radius, this.dark);
  final double radius;
  final bool dark;

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;
    final rect = Offset.zero & size;
    canvas.save();
    canvas.clipRRect(_liquidFace(size, radius));
    canvas.drawRect(
      rect,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            Colors.white.withValues(alpha: dark ? 0.14 : 0.34),
            Colors.white.withValues(alpha: 0),
            Colors.white.withValues(alpha: dark ? 0.05 : 0.12),
          ],
          stops: const [0, 0.42, 1],
        ).createShader(rect),
    );
    final upper = Rect.fromLTWH(0, 0, size.width, size.height * 0.5);
    canvas.drawRect(
      upper,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            Colors.white.withValues(alpha: dark ? 0.12 : 0.26),
            Colors.white.withValues(alpha: 0),
          ],
        ).createShader(upper),
    );
    canvas.restore();
  }

  @override
  bool shouldRepaint(_LiquidGlossPainter o) => o.radius != radius || o.dark != dark;
}

/// Mép kính lỏng (xem [paintGlassEdge]).
class _GlassEdgePainter extends CustomPainter {
  _GlassEdgePainter(this.radius, this.dark);
  final double radius;
  final bool dark;

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;
    paintGlassEdge(canvas, Offset.zero & size, radius, dark: dark);
  }

  @override
  bool shouldRepaint(_GlassEdgePainter o) => o.radius != radius || o.dark != dark;
}

/// Vệt sáng trên mặt kính lỏng: dải sáng cong ở nửa trên, ánh phản chiếu nhẹ ở đáy.
class _LiquidSheenPainter extends CustomPainter {
  _LiquidSheenPainter(this.radius, this.dark);
  final double radius;
  final bool dark;

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;
    final face = _liquidFace(size, radius);
    canvas.save();
    canvas.clipRRect(face);
    final top = LinearGradient(
      begin: Alignment.topCenter,
      end: Alignment.bottomCenter,
      colors: [
        Colors.white.withValues(alpha: dark ? 0.16 : 0.42),
        Colors.white.withValues(alpha: dark ? 0.04 : 0.10),
        Colors.white.withValues(alpha: 0),
      ],
      stops: const [0, 0.45, 0.62],
    ).createShader(Offset.zero & size);
    canvas.drawRect(Offset.zero & size, Paint()..shader = top);
    // Ánh sáng lọt qua kính hắt lên đáy.
    final bottom = LinearGradient(
      begin: Alignment.bottomCenter,
      end: Alignment.topCenter,
      colors: [
        Colors.white.withValues(alpha: dark ? 0.08 : 0.20),
        Colors.white.withValues(alpha: 0),
      ],
      stops: const [0, 0.28],
    ).createShader(Offset.zero & size);
    canvas.drawRect(Offset.zero & size, Paint()..shader = bottom);
    canvas.restore();
  }

  @override
  bool shouldRepaint(_LiquidSheenPainter o) => o.radius != radius || o.dark != dark;
}

/// Viền kính lỏng: đường mảnh tối ngoài cùng cho nổi trên nền sáng, rồi viền sáng bắt ánh.
class _LiquidRimPainter extends CustomPainter {
  _LiquidRimPainter(this.radius, this.dark);
  final double radius;
  final bool dark;

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;
    final face = _liquidFace(size, radius);
    canvas.drawRRect(
      face.deflate(0.4),
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 0.8
        ..color = (dark ? Colors.black : const Color(0xFF30344A))
            .withValues(alpha: dark ? 0.35 : 0.10),
    );
    paintLiquidRim(
        canvas, face.deflate(0.8), Colors.white.withValues(alpha: dark ? 0.55 : 0.95), 1.2);
  }

  @override
  bool shouldRepaint(_LiquidRimPainter o) => o.radius != radius || o.dark != dark;
}

/// Màu loang trong kính: vài mảng mềm, to nhỏ lệch nhau, và một dải lượn sóng mỏng.
/// Chỗ đậm chỗ nhạt, có chỗ gần như trong nước, không phủ đều một màu.
class _InkPainter extends CustomPainter {
  _InkPainter(this.c, this.gain, this.opacity);
  final Color c;
  final double gain;
  final double opacity;

  // cx, cy (0..1), rộng, cao (theo tỉ lệ cạnh), góc xoay, độ đậm
  static const _blobs = <List<double>>[
    [0.12, 0.30, 0.55, 0.9, 0.4, 0.42],
    [0.46, 0.85, 0.50, 0.7, -0.5, 0.26],
    [0.80, 0.20, 0.62, 1.0, 0.9, 0.38],
    [0.95, 0.90, 0.40, 0.8, 0.2, 0.30],
    [0.30, 0.05, 0.28, 0.5, -0.8, 0.20],
  ];

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;
    final w = size.width, h = size.height;
    // Thanh dài thì mảng dài ra theo, thẻ vuông thì tròn hơn.
    final m = (w > h ? w : h);
    final strength = (0.55 + opacity * 0.9).clamp(0.4, 1.3).toDouble();
    for (final b in _blobs) {
      final cx = b[0] * w, cy = b[1] * h;
      final rx = b[2] * m * 0.5, ry = b[3] * (h > m * 0.4 ? h : m * 0.4) * 0.5;
      final a = (b[5] * gain * strength).clamp(0.0, 0.75).toDouble();
      canvas.save();
      canvas.translate(cx, cy);
      canvas.rotate(b[4]);
      canvas.scale(1, ry / rx);
      final shader = RadialGradient(colors: [
        c.withValues(alpha: a),
        c.withValues(alpha: a * 0.45),
        c.withValues(alpha: 0),
      ], stops: const [0, 0.5, 1])
          .createShader(Rect.fromCircle(center: Offset.zero, radius: rx));
      canvas.drawCircle(Offset.zero, rx, Paint()..shader = shader);
      canvas.restore();
    }
    // Dải sóng mỏng, màu nhạt dần ở hai đầu.
    final path = Path()..moveTo(0, h * 0.55);
    for (double x = 0; x <= w; x += 4) {
      final t = x / w;
      path.lineTo(x, h * (0.5 + 0.18 * _sin(t * 6.2 + 0.6) + 0.07 * _sin(t * 15 + 1.7)));
    }
    for (double x = w; x >= 0; x -= 4) {
      final t = x / w;
      path.lineTo(x, h * (0.74 + 0.16 * _sin(t * 5.1 + 2.4) + 0.06 * _sin(t * 13)));
    }
    path.close();
    final ga = (0.20 * gain * strength).clamp(0.0, 0.5).toDouble();
    canvas.drawPath(
      path,
      Paint()
        ..shader = LinearGradient(colors: [
          c.withValues(alpha: 0),
          c.withValues(alpha: ga),
          c.withValues(alpha: ga * 0.4),
          c.withValues(alpha: 0),
        ], stops: const [0, 0.3, 0.7, 1])
            .createShader(Offset.zero & size),
    );
  }

  static double _sin(double x) => math.sin(x);

  @override
  bool shouldRepaint(_InkPainter o) =>
      o.c != c || o.gain != gain || o.opacity != opacity;
}

/// Nền phía sau giao diện: hình nền người dùng chọn (nếu có), không thì vài
/// đốm màu mờ để lớp kính trong suốt nhìn ra là kính.
class GlassBackdrop extends StatelessWidget {
  const GlassBackdrop({super.key});

  @override
  Widget build(BuildContext context) {
    // Nền đứng yên: vẽ một lần thành lớp riêng, nội dung phía trên đổi không phải vẽ lại nền.
    return RepaintBoundary(
      child: ListenableBuilder(
        listenable: AppSettings.instance,
        builder: (context, _) => _build(context),
      ),
    );
  }

  Widget _build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    final st = AppSettings.instance;
    if (st.bgPath.isNotEmpty) {
      return IgnorePointer(
        child: Stack(
          fit: StackFit.expand,
          children: [
            Image.file(
              File(st.bgPath),
              key: ValueKey(st.bgPath),
              // Ảnh nền chụp lớn (hàng chục MB khi giải mã) bị vẽ lại ở mọi màn: thu về cỡ màn hình khi giải mã.
              cacheWidth: 1280,
              gaplessPlayback: true,
              fit: BoxFit.cover,
              errorBuilder: (_, __, ___) => const SizedBox.shrink(),
            ),
            ColoredBox(
              // Nền luôn nhạt hơn viên thuốc, thẻ và chữ nằm trên nó: sáng thì phủ trắng dày hơn.
              color: (dark ? Colors.black : Colors.white).withValues(
                  alpha: dark ? st.bgDim + 0.2 : (0.3 + st.bgDim * 0.6).clamp(0.0, 0.85)),
            ),
          ],
        ),
      );
    }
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
          blob(const Color(0xFFC9B6FF), const Alignment(-0.9, 1.0), 320),
          blob(const Color(0xFFFFD6A8), const Alignment(0.9, -1.0), 280),
        ],
      ),
    );
  }
}
