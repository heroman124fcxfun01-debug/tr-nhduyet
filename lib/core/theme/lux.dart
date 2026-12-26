import 'dart:math' as math;

import 'package:flutter/material.dart';

/// Kiểu "đen bóng, sợi vàng" dùng chung cho nút, thẻ, biểu tượng và thanh trượt.
/// Đổi màu ở đây là cả app đổi theo.
abstract final class Lux {
  /// Biểu tượng và chữ trên nền sáng.
  static const ink = Color(0xFF17161A);

  /// Biểu tượng và chữ trên nền đen (và ở chế độ tối).
  static const goldOnBlack = Color(0xFFF6DC9A);

  /// Sợi vàng mảnh của nút trắng và thẻ.
  static const thread = Color(0xFFC6A15B);

  /// Viền vàng của khối đen bóng.
  static const rim = Color(0xFFD4B26A);

  /// Đế tối dưới nút.
  static const base = Color(0xFF3A383F);

  static const blackTop = Color(0xFF4F4C56);
  static const blackMid = Color(0xFF242229);
  static const blackBottom = Color(0xFF111015);

  static const blackGradient = LinearGradient(
    begin: Alignment.topCenter,
    end: Alignment.bottomCenter,
    colors: [blackTop, blackMid, blackBottom],
    stops: [0, 0.48, 1],
  );

  /// Độ dày đế dưới nút.
  static const double depth = 3;

  static bool isDark(BuildContext context) => Theme.of(context).brightness == Brightness.dark;

  /// Màu biểu tượng theo chế độ sáng / tối.
  static Color icon(bool dark) => dark ? goldOnBlack : ink;

  /// Chữ / icon đang bật trên nền sáng (đồng đậm cho đủ tương phản) hoặc nền tối (vàng sáng).
  static Color accentText(bool dark) => dark ? goldOnBlack : const Color(0xFF8C6D2F);

  /// Mặt nút thường: trắng chuyển xám ngà; chế độ tối là than chì.
  static LinearGradient face(bool dark) => LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: dark
            ? const [Color(0xFF47444E), Color(0xFF312F37)]
            : const [Color(0xFFFFFFFF), Color(0xFFE2E0DD)],
      );
}

Paint _stroke(double width, Color color) => Paint()
  ..style = PaintingStyle.stroke
  ..strokeWidth = width
  ..color = color;

/// Sợi vàng mảnh chạy sát mép trong (thẻ, thanh kính).
void paintGoldThread(Canvas canvas, RRect face, {double width = 1, double alpha = 0.85, double inset = 0}) {
  if (face.isEmpty) return;
  canvas.drawRRect(face.deflate(inset + width / 2), _stroke(width, Lux.thread.withValues(alpha: alpha)));
}

/// Bóng mềm, đế tối và mặt khối (vẽ dưới nội dung).
void paintLuxFill(
  Canvas canvas,
  RRect face, {
  required bool black,
  required bool dark,
  double depth = Lux.depth,
  bool shadow = true,
  Color? fill,
}) {
  if (face.isEmpty) return;
  final under = face.shift(Offset(0, depth));
  if (shadow) {
    // Khối đen ở chế độ tối thêm quầng vàng nhẹ để thấy rõ đang bật.
    final glow = black && dark;
    canvas.drawRRect(
      under.shift(const Offset(0, 2)),
      Paint()
        ..color = glow
            ? Lux.rim.withValues(alpha: 0.30)
            : Colors.black.withValues(alpha: dark ? 0.45 : 0.22)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 5),
    );
  }
  if (depth > 0) {
    canvas.drawRRect(
        under, Paint()..color = black ? const Color(0xFF2E2C33) : (dark ? const Color(0xFF121116) : Lux.base));
  }
  canvas.drawRRect(
      face,
      fill != null
          ? (Paint()..color = fill)
          : (Paint()..shader = (black ? Lux.blackGradient : Lux.face(dark)).createShader(face.outerRect)));
}

/// Viền: nút trắng = viền trắng ngoài + sợi vàng 1,5px; nút đen = mép đen + viền vàng.
void paintLuxRim(Canvas canvas, RRect face, {required bool black, required bool dark, Color? fill}) {
  if (face.isEmpty) return;
  if (fill != null) {
    canvas.drawRRect(face.deflate(0.6), _stroke(1.2, Colors.white.withValues(alpha: 0.45)));
    return;
  }
  if (black) {
    final r = face.outerRect;
    canvas.save();
    canvas.clipRRect(face);
    canvas.drawRect(
      Rect.fromLTWH(r.left, r.top, r.width, r.height * 0.48),
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Colors.white.withValues(alpha: 0.14), Colors.white.withValues(alpha: 0.02)],
        ).createShader(r),
    );
    canvas.restore();
    canvas.drawRRect(face.deflate(0.5), _stroke(1, const Color(0xFF0A090C)));
    canvas.drawRRect(face.deflate(1.75), _stroke(1.5, Lux.rim));
  } else {
    canvas.drawRRect(face.deflate(0.6), _stroke(1.2, dark ? const Color(0x24FFFFFF) : Colors.white));
    canvas.drawRRect(face.deflate(1.95), _stroke(1.5, Lux.thread.withValues(alpha: dark ? 0.75 : 1)));
  }
}

RRect _faceOf(Rect rect, double radius) =>
    RRect.fromRectAndRadius(rect, Radius.circular(math.min(radius, rect.shortestSide / 2)));

/// Nút (hoặc ô) đầy đủ: nền, đế, viền. Đặt vào `decoration:` của Container bất kỳ.
class LuxDecoration extends Decoration {
  const LuxDecoration({
    this.black = false,
    this.dark = false,
    this.radius = 999,
    this.depth = Lux.depth,
    this.shadow = true,
    this.fill,
  });

  /// Màu mặt riêng thay cho trắng / đen (ví dụ nút xóa đang chờ bấm lần hai).
  final Color? fill;

  /// true = đen bóng viền vàng (nhấn mạnh / đang bật).
  final bool black;
  final bool dark;
  final double radius;
  final double depth;
  final bool shadow;

  @override
  Path getClipPath(Rect rect, TextDirection textDirection) => Path()..addRRect(_faceOf(rect, radius));

  @override
  bool hitTest(Size size, Offset position, {TextDirection? textDirection}) =>
      _faceOf(Offset.zero & size, radius).contains(position);

  @override
  BoxPainter createBoxPainter([VoidCallback? onChanged]) => _LuxPainter(this);

  @override
  bool operator ==(Object other) =>
      other is LuxDecoration &&
      other.black == black &&
      other.dark == dark &&
      other.radius == radius &&
      other.depth == depth &&
      other.shadow == shadow &&
      other.fill == fill;

  @override
  int get hashCode => Object.hash(black, dark, radius, depth, shadow, fill);
}

class _LuxPainter extends BoxPainter {
  _LuxPainter(this.d);
  final LuxDecoration d;

  @override
  void paint(Canvas canvas, Offset offset, ImageConfiguration configuration) {
    final size = configuration.size;
    if (size == null || size.isEmpty) return;
    final face = _faceOf(offset & size, d.radius);
    paintLuxFill(canvas, face, black: d.black, dark: d.dark, depth: d.depth, shadow: d.shadow, fill: d.fill);
    paintLuxRim(canvas, face, black: d.black, dark: d.dark, fill: d.fill);
  }
}

/// Viền vàng cho hình bất kỳ (ảnh bìa, ô ảnh): đặt vào `foregroundDecoration:`.
class GoldFrame extends Decoration {
  const GoldFrame({this.radius = 10, this.width = 1.2});
  final double radius;
  final double width;

  @override
  BoxPainter createBoxPainter([VoidCallback? onChanged]) => _GoldFramePainter(this);

  @override
  bool operator ==(Object other) => other is GoldFrame && other.radius == radius && other.width == width;

  @override
  int get hashCode => Object.hash(radius, width);
}

class _GoldFramePainter extends BoxPainter {
  _GoldFramePainter(this.d);
  final GoldFrame d;

  @override
  void paint(Canvas canvas, Offset offset, ImageConfiguration configuration) {
    final size = configuration.size;
    if (size == null || size.isEmpty) return;
    paintGoldThread(canvas, _faceOf(offset & size, d.radius), width: d.width, alpha: 1);
  }
}

/// Viền cho nút / chip / thẻ / hộp thoại của Material (nền do Material tô, viền vẽ đè lên).
class LuxShape extends OutlinedBorder {
  const LuxShape({
    this.black = false,
    this.dark = false,
    this.radius = 999,
    this.strip = true,
    super.side,
  });

  final bool black;
  final bool dark;
  final double radius;

  /// Vẽ đế tối ở mép dưới (nút). Thẻ và hộp thoại để false.
  final bool strip;

  RRect _face(Rect rect) => _faceOf(rect, radius);

  @override
  EdgeInsetsGeometry get dimensions => const EdgeInsets.all(1);

  @override
  Path getInnerPath(Rect rect, {TextDirection? textDirection}) => Path()..addRRect(_face(rect).deflate(1));

  @override
  Path getOuterPath(Rect rect, {TextDirection? textDirection}) => Path()..addRRect(_face(rect));

  @override
  void paint(Canvas canvas, Rect rect, {TextDirection? textDirection}) {
    final face = _face(rect);
    if (face.isEmpty) return;
    if (strip) {
      // Đế nằm trong viền nút (Material cắt mọi thứ ngoài viền).
      canvas.drawPath(
        Path.combine(
          PathOperation.difference,
          Path()..addRRect(face),
          Path()..addRRect(face.shift(const Offset(0, -2.5))),
        ),
        Paint()..color = black ? const Color(0xFF2E2C33) : (dark ? const Color(0xFF121116) : Lux.base),
      );
      paintLuxRim(canvas, face, black: black, dark: dark);
    } else {
      paintGoldThread(canvas, face, width: 1);
    }
  }

  @override
  LuxShape copyWith({BorderSide? side}) =>
      LuxShape(black: black, dark: dark, radius: radius, strip: strip, side: side ?? this.side);

  @override
  ShapeBorder scale(double t) =>
      LuxShape(black: black, dark: dark, radius: radius * t, strip: strip, side: side.scale(t));

  @override
  bool operator ==(Object other) =>
      other is LuxShape &&
      other.black == black &&
      other.dark == dark &&
      other.radius == radius &&
      other.strip == strip &&
      other.side == side;

  @override
  int get hashCode => Object.hash(black, dark, radius, strip, side);
}

/// Đường rãnh thanh trượt: phần đã chọn chuyển đen sang vàng đồng.
class LuxSliderTrackShape extends SliderTrackShape with BaseSliderTrackShape {
  const LuxSliderTrackShape({this.colors = const [Lux.blackBottom, Color(0xFF5A4A2E), bronze]});

  static const bronze = Color(0xFFB8904A);

  /// Màu phần đã chọn, từ đầu thanh tới núm.
  final List<Color> colors;

  @override
  void paint(
    PaintingContext context,
    Offset offset, {
    required RenderBox parentBox,
    required SliderThemeData sliderTheme,
    required Animation<double> enableAnimation,
    required Offset thumbCenter,
    Offset? secondaryOffset,
    bool isEnabled = false,
    bool isDiscrete = false,
    required TextDirection textDirection,
  }) {
    final rect = getPreferredRect(
      parentBox: parentBox,
      offset: offset,
      sliderTheme: sliderTheme,
      isEnabled: isEnabled,
      isDiscrete: isDiscrete,
    );
    if (rect.width <= 0 || rect.height <= 0) return;
    final r = Radius.circular(rect.height / 2);
    final canvas = context.canvas;
    canvas.drawRRect(RRect.fromRectAndRadius(rect, r),
        Paint()..color = sliderTheme.inactiveTrackColor ?? const Color(0x33000000));
    final ltr = textDirection == TextDirection.ltr;
    // Đoạn đã tải trước (thanh tua video).
    final buffered = sliderTheme.secondaryActiveTrackColor;
    if (secondaryOffset != null && buffered != null && ltr && secondaryOffset.dx > thumbCenter.dx) {
      canvas.drawRRect(
          RRect.fromRectAndRadius(Rect.fromLTRB(rect.left, rect.top, secondaryOffset.dx, rect.bottom), r),
          Paint()..color = buffered);
    }
    final active = ltr
        ? Rect.fromLTRB(rect.left, rect.top, thumbCenter.dx, rect.bottom)
        : Rect.fromLTRB(thumbCenter.dx, rect.top, rect.right, rect.bottom);
    if (active.width <= 0) return;
    canvas.drawRRect(
      RRect.fromRectAndRadius(active, r),
      Paint()
        ..shader = LinearGradient(
          begin: ltr ? Alignment.centerLeft : Alignment.centerRight,
          end: ltr ? Alignment.centerRight : Alignment.centerLeft,
          colors: colors,
        ).createShader(rect),
    );
  }
}

/// Núm thanh trượt: đen bóng viền vàng.
class LuxSliderThumbShape extends SliderComponentShape {
  const LuxSliderThumbShape({this.radius = 11});
  final double radius;

  @override
  Size getPreferredSize(bool isEnabled, bool isDiscrete) => Size.fromRadius(radius);

  @override
  void paint(
    PaintingContext context,
    Offset center, {
    required Animation<double> activationAnimation,
    required Animation<double> enableAnimation,
    required bool isDiscrete,
    required TextPainter labelPainter,
    required RenderBox parentBox,
    required SliderThemeData sliderTheme,
    required TextDirection textDirection,
    required double value,
    required double textScaleFactor,
    required Size sizeWithOverflow,
  }) {
    final canvas = context.canvas;
    final r = radius * (1 + 0.12 * activationAnimation.value);
    canvas.drawCircle(
      center + const Offset(0, 2),
      r,
      Paint()
        ..color = const Color(0x55000000)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 3),
    );
    canvas.drawCircle(center, r, Paint()..shader = Lux.blackGradient.createShader(Rect.fromCircle(center: center, radius: r)));
    canvas.drawCircle(center, r - 1.1, _stroke(1.8, Lux.rim));
  }
}
