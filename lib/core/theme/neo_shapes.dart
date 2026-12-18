import 'package:flutter/material.dart';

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
      canvas.drawRRect(
          radius.toRRect(rect).deflate(side.width / 2), side.toPaint());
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
    canvas.drawRRect(
        _face(rect).deflate(borderSide.width / 2), borderSide.toPaint());
  }

  @override
  ShapeBorder scale(double t) => NeoInputBorder(
      shadow: shadow, radius: radius * t, borderSide: borderSide.scale(t));
}
