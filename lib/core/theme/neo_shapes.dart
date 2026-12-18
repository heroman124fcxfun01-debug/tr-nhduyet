import 'package:flutter/material.dart';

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
    final drop = Path()..addRRect(radius.toRRect(rect).shift(offset));
    canvas.drawPath(
      Path.combine(PathOperation.difference, drop, _face(rect)),
      Paint()..color = shadow,
    );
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
    canvas.drawPath(
      Path.combine(
        PathOperation.difference,
        Path()..addRRect(_face(rect).shift(const Offset(2, 3))),
        Path()..addRRect(_face(rect)),
      ),
      Paint()..color = shadow,
    );
    canvas.drawRRect(
        _face(rect).deflate(borderSide.width / 2), borderSide.toPaint());
  }

  @override
  ShapeBorder scale(double t) => NeoInputBorder(
      shadow: shadow, radius: radius * t, borderSide: borderSide.scale(t));
}
