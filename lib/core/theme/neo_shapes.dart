import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../widgets/glass.dart';
import 'lux.dart';

/// Bóng mềm chỉ vẽ phía ngoài mặt kính (không đè lên nền trong suốt).
void _softShadow(Canvas canvas, Rect rect, RRect face, Color color) {
  canvas.save();
  canvas.clipPath(Path.combine(
    PathOperation.difference,
    Path()..addRect(rect.inflate(40)),
    Path()..addRRect(face),
  ));
  canvas.drawRRect(
    face.shift(const Offset(0, 3)),
    Paint()
      ..color = color
      ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 6),
  );
  canvas.restore();
}


/// Viền kính lỏng: ánh sáng bắt vào mép kính nên sáng rõ ở góc trên trái và
/// góc dưới phải, mờ dần ở giữa; thêm một đường sáng mảnh chạy trong mép trên.
void paintLiquidRim(Canvas canvas, RRect face, Color color, double width) {
  final rect = face.outerRect;
  if (rect.isEmpty) return;
  final a = color.a;
  final bright = (a * 1.25).clamp(0.0, 1.0).toDouble();
  // Mép sáng ở góc trên trái (ánh sáng bắt vào cạnh nổi).
  final lit = LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [
      color.withValues(alpha: bright),
      color.withValues(alpha: a * 0.12),
      color.withValues(alpha: 0),
    ],
    stops: const [0, 0.38, 0.62],
  ).createShader(rect);
  canvas.drawRRect(
    face.deflate(width / 2),
    Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = width
      ..shader = lit,
  );
  // Đường khuyết nhạt ở góc dưới phải: còn thấy khối nổi mà không át sợi vàng.
  final darkA = (a * 0.45 + 0.08).clamp(0.12, 0.40).toDouble();
  final darkW = width * 1.6 < 1.8 ? 1.8 : width * 1.6;
  final shade = LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [
      Colors.black.withValues(alpha: 0),
      Colors.black.withValues(alpha: darkA * 0.35),
      Colors.black.withValues(alpha: darkA),
    ],
    stops: const [0.4, 0.62, 1],
  ).createShader(rect);
  canvas.drawRRect(
    face.deflate(darkW / 2),
    Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = darkW
      ..shader = shade,
  );
  final glow = LinearGradient(
    begin: Alignment.topCenter,
    end: Alignment.bottomCenter,
    colors: [
      Colors.white.withValues(alpha: (a * 0.5).clamp(0.0, 0.6).toDouble()),
      Colors.white.withValues(alpha: 0),
    ],
    stops: const [0, 0.42],
  ).createShader(rect);
  canvas.drawRRect(
    face.deflate(width + 1.1),
    Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.1
      ..shader = glow,
  );
  // Sợi vàng mảnh của thẻ.
  paintGoldThread(canvas, face, width: 1, alpha: a < 0.5 ? 0.55 : 0.8, inset: 0.6);
}

/// Viền kính lỏng dùng cho `foregroundDecoration` của hộp bất kỳ (thẻ, nút tròn, viên thuốc).
class LiquidRimDecoration extends Decoration {
  const LiquidRimDecoration({
    required this.color,
    this.radius = 14,
    this.circle = false,
    this.width = 1,
  });

  final Color color;
  final double radius;
  final bool circle;
  final double width;

  @override
  BoxPainter createBoxPainter([VoidCallback? onChanged]) =>
      _LiquidRimBoxPainter(this);

  @override
  bool operator ==(Object other) =>
      other is LiquidRimDecoration &&
      other.color == color &&
      other.radius == radius &&
      other.circle == circle &&
      other.width == width;

  @override
  int get hashCode => Object.hash(color, radius, circle, width);
}

class _LiquidRimBoxPainter extends BoxPainter {
  _LiquidRimBoxPainter(this.d);
  final LiquidRimDecoration d;

  @override
  void paint(Canvas canvas, Offset offset, ImageConfiguration configuration) {
    final size = configuration.size;
    if (size == null || size.isEmpty) return;
    final half = size.shortestSide / 2;
    final r = d.circle ? half : (d.radius < half ? d.radius : half);
    paintLiquidRim(
      canvas,
      RRect.fromRectAndRadius(offset & size, Radius.circular(r)),
      d.color,
      d.width,
    );
  }
}


/// Vệt sáng mờ ở nửa trên của khối kính lỏng (đặt làm `gradient`, nằm dưới chữ và biểu tượng).
///
/// Trong `BoxDecoration`, gradient THAY hẳn màu nền, nên phải pha sẵn vệt sáng lên nền kính đục
/// ([base] là màu riêng của ô, nếu có). Không pha thì ô trong suốt, khác với thanh dock.
LinearGradient liquidSheen(bool dark, [Color? base]) {
  var face = GlassBox.panel(dark);
  if (base != null) face = Color.alphaBlend(base, face);
  return LinearGradient(
    begin: Alignment.topCenter,
    end: Alignment.bottomCenter,
    colors: [
      Color.alphaBlend(Colors.white.withValues(alpha: dark ? 0.12 : 0.34), face),
      face,
    ],
    stops: const [0, 0.6],
  );
}

/// Viền kính lỏng dùng được ngay trong `BoxDecoration(border: ...)`.
class LiquidBoxBorder extends BoxBorder {
  const LiquidBoxBorder({required this.color, this.width = 1});

  final Color color;
  final double width;

  @override
  BorderSide get top => BorderSide(color: color, width: width);

  @override
  BorderSide get bottom => BorderSide(color: color, width: width);

  @override
  bool get isUniform => true;

  @override
  EdgeInsetsGeometry get dimensions => EdgeInsets.all(width);

  @override
  void paint(
    Canvas canvas,
    Rect rect, {
    TextDirection? textDirection,
    BoxShape shape = BoxShape.rectangle,
    BorderRadius? borderRadius,
  }) {
    if (rect.isEmpty) return;
    final half = rect.shortestSide / 2;
    final RRect face;
    if (shape == BoxShape.circle) {
      face = RRect.fromRectAndRadius(rect, Radius.circular(half));
    } else {
      final br = borderRadius ?? BorderRadius.zero;
      face = br.toRRect(rect);
    }
    Grain.paint(canvas, face); // cùng mặt nhám với GlassBox
    paintLiquidRim(canvas, face, color, width);
  }

  @override
  ShapeBorder scale(double t) => LiquidBoxBorder(color: color, width: width * t);

  @override
  bool operator ==(Object other) =>
      other is LiquidBoxBorder && other.color == color && other.width == width;

  @override
  int get hashCode => Object.hash(color, width);
}

/// Viền mực kèm bóng cứng lệch xuống phải, dùng chung cho nút, chip, thẻ, menu.
class NeoRaisedBorder extends OutlinedBorder {
  const NeoRaisedBorder({
    required this.shadow,
    this.radius = const BorderRadius.all(Radius.circular(14)),
    this.offset = const Offset(2, 3),
    super.side,
  });

  final Color shadow;
  final BorderRadius radius;
  final Offset offset;

  Path _face(Rect rect) => Path()..addRRect(radius.toRRect(rect));

  @override
  EdgeInsetsGeometry get dimensions => EdgeInsets.all(side.width);

  @override
  Path getInnerPath(Rect rect, {TextDirection? textDirection}) =>
      Path()..addRRect(radius.toRRect(rect).deflate(side.width));

  @override
  Path getOuterPath(Rect rect, {TextDirection? textDirection}) => _face(rect);

  @override
  void paint(Canvas canvas, Rect rect, {TextDirection? textDirection}) {
    _softShadow(canvas, rect, radius.toRRect(rect), shadow);
    if (side.style != BorderStyle.none) {
      paintLiquidRim(canvas, radius.toRRect(rect), side.color, side.width);
    }
  }

  @override
  NeoRaisedBorder copyWith({BorderSide? side}) => NeoRaisedBorder(
      shadow: shadow, radius: radius, offset: offset, side: side ?? this.side);

  @override
  ShapeBorder scale(double t) => NeoRaisedBorder(
      shadow: shadow,
      radius: radius * t,
      offset: offset * t,
      side: side.scale(t));

  @override
  bool operator ==(Object other) =>
      other is NeoRaisedBorder &&
      other.shadow == shadow &&
      other.radius == radius &&
      other.offset == offset &&
      other.side == side;

  @override
  int get hashCode => Object.hash(shadow, radius, offset, side);
}

/// Khung ô nhập nổi khối. Nhãn nằm trong ô nên không cần chừa khe ở viền.
class NeoInputBorder extends InputBorder {
  const NeoInputBorder({
    required this.shadow,
    this.radius = 12,
    super.borderSide,
  });

  final Color shadow;
  final double radius;

  RRect _face(Rect rect) =>
      RRect.fromRectAndRadius(rect, Radius.circular(radius));

  @override
  bool get isOutline => false;

  @override
  EdgeInsetsGeometry get dimensions => EdgeInsets.all(borderSide.width);

  @override
  NeoInputBorder copyWith({BorderSide? borderSide}) => NeoInputBorder(
      shadow: shadow,
      radius: radius,
      borderSide: borderSide ?? this.borderSide);

  @override
  Path getInnerPath(Rect rect, {TextDirection? textDirection}) =>
      Path()..addRRect(_face(rect).deflate(borderSide.width));

  @override
  Path getOuterPath(Rect rect, {TextDirection? textDirection}) =>
      Path()..addRRect(_face(rect));

  @override
  void paint(
    Canvas canvas,
    Rect rect, {
    double? gapStart,
    double gapExtent = 0.0,
    double gapPercentage = 0.0,
    TextDirection? textDirection,
  }) {
    _softShadow(canvas, rect, _face(rect), shadow);
    if (borderSide.width >= 1.5) {
      // Ô đang chọn / báo lỗi: giữ viền liền một màu cho dễ thấy.
      canvas.drawRRect(
          _face(rect).deflate(borderSide.width / 2), borderSide.toPaint());
    } else {
      paintLiquidRim(canvas, _face(rect), borderSide.color, borderSide.width);
    }
  }

  @override
  ShapeBorder scale(double t) => NeoInputBorder(
      shadow: shadow, radius: radius * t, borderSide: borderSide.scale(t));
}

/// Hạt nhám trên mặt kính: một ô nhiễu nhỏ tạo một lần rồi lát lại, vẽ gần như không tốn.
class Grain {
  static final ValueNotifier<ui.Image?> image = ValueNotifier(null);
  static bool _asked = false;

  static void load() {
    if (_asked) return;
    _asked = true;
    const n = 96;
    final rnd = math.Random(7);
    final px = Uint8List(n * n * 4);
    for (var i = 0; i < n * n; i++) {
      final a = rnd.nextInt(22);
      final c = rnd.nextBool() ? a : 0; // điểm sáng hoặc tối (màu đã nhân sẵn độ đục)
      px
        ..[i * 4] = c
        ..[i * 4 + 1] = c
        ..[i * 4 + 2] = c
        ..[i * 4 + 3] = a;
    }
    ui.decodeImageFromPixels(px, n, n, ui.PixelFormat.rgba8888, (img) => image.value = img);
  }

  static ui.ImageShader? _shader;

  /// Rắc hạt lên mặt [face]; ảnh hạt chưa tạo xong thì bỏ qua.
  static void paint(Canvas canvas, RRect face) {
    load();
    final img = image.value;
    if (img == null) return;
    _shader ??= ui.ImageShader(img, TileMode.repeated, TileMode.repeated,
        Float64List.fromList([0.5, 0, 0, 0, 0, 0.5, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1]));
    canvas.drawRRect(face, Paint()..shader = _shader);
  }
}
