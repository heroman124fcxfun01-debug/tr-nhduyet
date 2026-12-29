import 'package:flutter/material.dart';
import 'floating_nav.dart' show kTopButton;
import 'glass.dart';
import 'package:phosphor_flutter/phosphor_flutter.dart';

import '../theme/lux.dart';
import 'liquid_glass.dart' show LiquidLens;
import 'neo_controls.dart' show NeoPressEffect;

/// Nút viên thuốc: trắng viền vàng, hoặc đen bóng khi [black] (nhấn mạnh / đang bật).
class LuxButton extends StatelessWidget {
  const LuxButton({
    super.key,
    this.label,
    this.icon,
    this.leading,
    this.trailing,
    required this.onTap,
    this.black = false,
    this.height = 36,
    this.padding,
    this.fontSize = 13,
    this.iconSize,
    this.expand = false,
    this.fontFamily,
    this.iconColor,
    this.textColor,
    this.radius = 999,
  });

  final String? label;
  final PhosphorDuotoneIconData? icon;

  /// Thay cho [icon] khi cần vẽ riêng (chấm màu, ảnh nhỏ).
  final Widget? leading;
  final Widget? trailing;
  final VoidCallback? onTap;
  final bool black;
  final double height;
  final EdgeInsetsGeometry? padding;
  final double fontSize;
  final double? iconSize;
  final bool expand;
  final String? fontFamily;
  final Color? iconColor;
  final Color? textColor;
  final double radius;

  @override
  Widget build(BuildContext context) {
    final dark = Lux.isDark(context);
    final fg = textColor ?? (black ? Lux.goldOnBlack : Theme.of(context).colorScheme.onSurface);
    final ic = iconColor ?? (black ? Lux.goldOnBlack : Lux.icon(dark));
    // Không nút nào cao hơn chuẩn dock, kể cả chỗ gọi xin cỡ to hơn.
    final h = height > kTopButton ? kTopButton : height;
    final lead = leading ?? (icon == null ? null : PhosphorIcon(icon!, size: 14, color: ic));
    final content = Row(
      mainAxisSize: expand ? MainAxisSize.max : MainAxisSize.min,
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        if (lead != null) lead,
        if (lead != null && label != null) const SizedBox(width: 7),
        if (label != null)
          Flexible(
            child: Text(
              label!,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                  fontSize: fontSize > 12.5 ? 12.5 : fontSize, fontWeight: FontWeight.w800, color: fg, fontFamily: fontFamily),
            ),
          ),
        if (trailing != null) const SizedBox(width: 8),
        if (trailing != null) trailing!,
      ],
    );
    final body = Container(
      height: h,
      constraints: BoxConstraints(minWidth: h),
      padding: padding ?? EdgeInsets.symmetric(horizontal: label == null ? 0 : 11),
      decoration: LuxDecoration(black: black, dark: dark, radius: radius),
      child: content,
    );
    return Opacity(
      opacity: onTap == null ? 0.45 : 1,
      child: NeoPressEffect(onTap: onTap, child: body),
    );
  }
}

/// Ô biểu tượng đen bóng viền vàng (đầu mỗi thẻ, lối tắt).
class LuxIconTile extends StatelessWidget {
  const LuxIconTile(this.icon, {super.key, this.size = 28, this.radius = 9, this.iconSize});

  final PhosphorDuotoneIconData icon;
  final double size;
  final double radius;
  final double? iconSize;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: size,
      height: size,
      alignment: Alignment.center,
      decoration: LuxDecoration(black: true, dark: Lux.isDark(context), radius: radius, depth: 2),
      child: PhosphorIcon(icon, size: iconSize ?? size * 0.56, color: Lux.goldOnBlack),
    );
  }
}

/// Đầu thẻ: ô biểu tượng + tiêu đề (+ nút phụ bên phải).
class LuxCardHeader extends StatelessWidget {
  const LuxCardHeader(this.icon, this.title, {super.key, this.trailing});

  final PhosphorDuotoneIconData icon;
  final String title;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    return Row(children: [
      LuxIconTile(icon),
      const SizedBox(width: 11),
      Expanded(
        child: Text(title, style: const TextStyle(fontSize: 14.5, fontWeight: FontWeight.w900)),
      ),
      if (trailing != null) trailing!,
    ]);
  }
}

/// Nút tròn trắng viền vàng (quay lại, cài đặt, công cụ).
class LuxRoundButton extends StatelessWidget {
  const LuxRoundButton(
    this.icon, {
    super.key,
    required this.onTap,
    this.size = 36,
    this.black = false,
    this.color,
    this.iconSize,
  });

  final PhosphorDuotoneIconData icon;
  final VoidCallback? onTap;
  final double size;
  final bool black;
  final Color? color;
  final double? iconSize;

  @override
  Widget build(BuildContext context) {
    final dark = Lux.isDark(context);
    // Nút thường theo chuẩn dock; nút phát to (trên 44) trong trình phát giữ nguyên.
    final capped = size > kTopButton && size <= 44;
    final s = capped ? kTopButton : size;
    return NeoPressEffect(
      onTap: onTap,
      child: Container(
        width: s,
        height: s,
        alignment: Alignment.center,
        decoration: LuxDecoration(black: black, dark: dark),
        child: PhosphorIcon(icon,
            size: capped || iconSize == null ? s * 0.52 : iconSize, color: color ?? (black ? Lux.goldOnBlack : Lux.icon(dark))),
      ),
    );
  }
}

/// Nút tua 10 giây: mũi tên vòng kèm số 10 ở giữa (bộ Phosphor không có sẵn hình này).
class LuxSkipIcon extends StatelessWidget {
  const LuxSkipIcon({super.key, required this.forward, this.size, this.color, this.shadows});

  final bool forward;
  final double? size;
  final Color? color;
  final List<Shadow>? shadows;

  @override
  Widget build(BuildContext context) {
    final theme = IconTheme.of(context);
    final s = size ?? theme.size ?? 24;
    final c = color ?? theme.color ?? Lux.ink;
    return Stack(
      alignment: Alignment.center,
      children: [
        PhosphorIcon(
            forward ? PhosphorIconsDuotone.arrowClockwise : PhosphorIconsDuotone.arrowCounterClockwise,
            size: s,
            color: c,
            shadows: shadows),
        Padding(
          padding: EdgeInsets.only(top: s * 0.06),
          child: Text('10',
              textScaler: TextScaler.noScaling,
              style: TextStyle(
                  fontSize: s * 0.3, height: 1, fontWeight: FontWeight.w800, color: c, shadows: shadows)),
        ),
      ],
    );
  }
}

/// Một ô trên thanh dock phụ (Nhạc, YouTube): mục đang chọn là giọt nước trong viền vàng như dock
/// chính, không dùng nền đen.
class LuxDockSlot extends StatelessWidget {
  const LuxDockSlot({super.key, required this.icon, required this.on, this.child});
  final PhosphorDuotoneIconData icon;
  final bool on;

  /// Thay cho [icon] (ví dụ ảnh tài khoản).
  final Widget? child;

  @override
  Widget build(BuildContext context) {
    final dark = Lux.isDark(context);
    final ink = Theme.of(context).colorScheme.onSurface;
    return SizedBox(
      width: 41,
      height: 33,
      child: Stack(
        alignment: Alignment.center,
        children: [
          if (on) LiquidLens(size: const Size(41, 33), dark: dark, rim: true, magnify: 1),
          child ??
              PhosphorIcon(icon, size: on ? 19.5 : 18.5, color: on ? Lux.icon(dark) : ink.withValues(alpha: 0.75)),
        ],
      ),
    );
  }
}

/// Mặt thẻ khối nổi: viền mực, sợi vàng, đế vừa phải. Theo độ trong suốt thẻ trong Cài đặt.
Decoration luxPanel(BuildContext context, {double radius = 28}) {
  final dark = Lux.isDark(context);
  final fill = GlassBox.panel(dark);
  final solid = fill.a > 0.85;
  return LuxDecoration(dark: dark, radius: radius, fill: fill, depth: solid ? 3.5 : 0, shadow: solid);
}

/// Thẻ nổi khối cho ô bìa (xem cột, lướt ngang): luôn có đế và bóng, kể cả khi thẻ chung để trong suốt.
Decoration luxRaised(bool dark, {double radius = 12}) => LuxDecoration(
    dark: dark, radius: radius, depth: 3, fill: dark ? const Color(0xF2201F27) : const Color(0xF5FFFFFF));
