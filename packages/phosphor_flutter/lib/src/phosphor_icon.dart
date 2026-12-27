import 'package:flutter/widgets.dart';

import 'phosphor_icon_data.dart';

/// Lớp nền của những biểu tượng này là một ô vuông / chữ nhật mờ nằm rời sau nét vẽ (nhìn như bóng bẩn),
/// nên không vẽ. Ghi theo mã ký tự của lớp nền.
const Set<int> _boxed = {
  0xe4f6, // x
  0xe208, // dotsThreeVertical
  0xe1fe, // dotsThree
  0xe20c, // downloadSimple
  0xe3d4, // plus
  0xe182, // check
  0xe422, // shuffle
  0xe802, // waveform
  0xe428, // signIn
  0xe42a, // signOut
  0xe444, // sortAscending
  0xe2f8, // listPlus
  0xea8e, // highDefinition
  0xe48a, // textT
  0xe1d0, // cornersOut
  0xe1ce, // cornersIn
  0xe0a2, // arrowsOut
  0xe32a, // minus
  0xeadc, // listChecks
  0xebbc, // equalizer
  0xe1bc, // code
  0xe3f6, // repeat
  0xe3f8, // repeatOnce
  0xeb06, // arrowsHorizontal
  0xed3e, // arrowsMerge
  0xed3c, // arrowsSplit
};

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
        if (!_boxed.contains(icon.secondary.codePoint))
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
