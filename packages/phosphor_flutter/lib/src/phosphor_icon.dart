import 'package:flutter/widgets.dart';

import 'phosphor_icon_data.dart';

/// Vẽ biểu tượng duotone. Không đặt màu / cỡ thì theo [IconTheme] như [Icon].
class PhosphorIcon extends StatelessWidget {
  const PhosphorIcon(
    this.icon, {
    super.key,
    this.size,
    this.color,
    this.shadows,
    this.semanticLabel,
    this.textDirection,
    this.duotoneSecondaryOpacity = 0.20,
    this.duotoneSecondaryColor,
  });

  final PhosphorDuotoneIconData icon;
  final double? size;
  final Color? color;
  final List<Shadow>? shadows;
  final String? semanticLabel;
  final TextDirection? textDirection;

  /// Độ đậm lớp nền (1 = tô đặc, dùng cho trạng thái "đang bật").
  final double duotoneSecondaryOpacity;
  final Color? duotoneSecondaryColor;

  @override
  Widget build(BuildContext context) {
    final base = color ?? IconTheme.of(context).color ?? const Color(0xFF17161A);
    final back = duotoneSecondaryColor ?? base;
    return Stack(
      alignment: Alignment.center,
      children: [
        Icon(icon.secondary,
            size: size,
            color: back.withValues(alpha: back.a * duotoneSecondaryOpacity),
            textDirection: textDirection),
        Icon(icon.primary,
            size: size,
            color: color,
            shadows: shadows,
            semanticLabel: semanticLabel,
            textDirection: textDirection),
      ],
    );
  }
}
