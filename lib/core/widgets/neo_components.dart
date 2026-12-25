import 'glass.dart';
import 'dart:async';
import 'package:flutter/material.dart';
import '../theme/app_colors.dart';
import '../theme/app_theme.dart';
import '../theme/neo_shapes.dart';

/// Tactile 3D Swiss Neo-Brutalist pressable surface.
/// Stationary hard-edge offset shadow with physical translate depression on tap.
class NeoBrutalistPressBox extends StatefulWidget {
  const NeoBrutalistPressBox({
    super.key,
    required this.onTap,
    required this.child,
    this.enabled = true,
    this.cornerRadius = 14,
    this.isPill = false,
    this.isCircle = false,
    this.shadowOffset = 3,
    this.pressDepth = 2,
    this.borderWidth = 1.5,
    this.containerColor,
    this.borderColor,
    this.shadowColor,
    this.height,
    this.width,
    this.padding,
    this.alignment = Alignment.center,
  });

  final VoidCallback? onTap;
  final Widget child;
  final bool enabled;
  final double cornerRadius;
  final bool isPill;
  final bool isCircle;
  final double shadowOffset;
  final double pressDepth;
  final double borderWidth;
  final Color? containerColor;
  final Color? borderColor;
  final Color? shadowColor;
  final double? height;
  final double? width;
  final EdgeInsetsGeometry? padding;
  final AlignmentGeometry alignment;

  @override
  State<NeoBrutalistPressBox> createState() => _NeoBrutalistPressBoxState();
}

class _NeoBrutalistPressBoxState extends State<NeoBrutalistPressBox> {
  bool _pressed = false;

  @override
  Widget build(BuildContext context) {
    final neo = context.neo;
    final bg = widget.containerColor ?? neo.paperSurface;
    final border = widget.borderColor ?? neo.inkBorder;
    final shadow = widget.shadowColor ?? neo.hardShadow;
    final effectiveRadius = widget.isCircle || widget.isPill ? 999.0 : widget.cornerRadius;
    final active = widget.enabled && widget.onTap != null;
    final shift = (_pressed && active) ? widget.pressDepth : 0.0;

    return GestureDetector(
      onTapDown: active ? (_) => setState(() => _pressed = true) : null,
      onTapUp: active
          ? (_) {
              // Chạm nhanh vẫn thấy nút lún xuống rồi mới bật lên.
              Future<void>.delayed(const Duration(milliseconds: 110), () {
                if (mounted) setState(() => _pressed = false);
              });
              widget.onTap?.call();
            }
          : null,
      onTapCancel: active ? () => setState(() => _pressed = false) : null,
      behavior: HitTestBehavior.opaque,
      child: AnimatedScale(
        scale: (_pressed && active) ? 0.97 : 1.0,
        duration: const Duration(milliseconds: 90),
        curve: Curves.easeOutCubic,
        child: Padding(
          padding: EdgeInsets.only(right: widget.shadowOffset, bottom: widget.shadowOffset),
          child: SizedBox(
            width: widget.width,
            height: widget.height,
            child: Stack(
              clipBehavior: Clip.none,
              children: [
                // Pressable foreground face
                AnimatedContainer(
                  duration: const Duration(milliseconds: 80),
                  curve: Curves.easeOutCubic,
                  transform: Matrix4.translationValues(shift, shift, 0),
                  width: widget.width,
                  height: widget.height,
                  padding: widget.padding,
                  alignment: widget.alignment,
                  decoration: BoxDecoration(
                    color: bg,
                    gradient: liquidSheen(neo.isDark, bg),
                    shape: widget.isCircle ? BoxShape.circle : BoxShape.rectangle,
                    borderRadius: widget.isCircle
                        ? null
                        : BorderRadius.circular(effectiveRadius),
                    boxShadow: [
                      BoxShadow(color: shadow, blurRadius: 3, offset: const Offset(0, 1)),
                      BoxShadow(color: shadow, blurRadius: 12, offset: const Offset(0, 4)),
                    ],
                  ),
                  foregroundDecoration: LiquidRimDecoration(
                    color: border,
                    radius: effectiveRadius,
                    circle: widget.isCircle,
                  ),
                  child: widget.child,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Swiss Neo-Brutalist 3D Art-Paper Card (`1.5px` ink border + `3px` hard shadow).
class NeoCard extends StatelessWidget {
  const NeoCard({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(14),
    this.cornerRadius = 14,
    this.shadowOffset = 3,
    this.backgroundColor,
    this.borderColor,
    this.shadowColor,
  });

  final Widget child;
  final EdgeInsetsGeometry padding;
  final double cornerRadius;
  final double shadowOffset;
  final Color? backgroundColor;
  final Color? borderColor;
  final Color? shadowColor;

  @override
  Widget build(BuildContext context) {
    final neo = context.neo;
    return Padding(
      padding: EdgeInsets.only(right: shadowOffset, bottom: shadowOffset),
      child: Container(
        decoration: BoxDecoration(
          color: backgroundColor ?? neo.paperSurface,
          gradient: liquidSheen(neo.isDark, backgroundColor ?? neo.paperSurface),
          borderRadius: BorderRadius.circular(cornerRadius),
          boxShadow: [
            BoxShadow(
              color: shadowColor ?? neo.hardShadow,
              offset: const Offset(0, 1),
              blurRadius: 3,
            ),
            BoxShadow(
              color: shadowColor ?? neo.hardShadow,
              offset: const Offset(0, 4),
              blurRadius: 12,
            ),
          ],
        ),
        foregroundDecoration: LiquidRimDecoration(
          color: borderColor ?? neo.inkBorder,
          radius: cornerRadius,
        ),
        padding: padding,
        child: child,
      ),
    );
  }
}

/// Bookbinder Archival Folder Card with top-left integrated folder tab.
class NeoFolderCard extends StatelessWidget {
  const NeoFolderCard({
    super.key,
    required this.child,
    this.tabWidth = 74,
    this.tabHeight = 11,
    this.cornerRadius = 14,
    this.shadowOffset = 4,
    this.contentPadding = const EdgeInsets.all(13),
  });

  final Widget child;
  final double tabWidth;
  final double tabHeight;
  final double cornerRadius;
  final double shadowOffset;
  final EdgeInsetsGeometry contentPadding;

  @override
  Widget build(BuildContext context) {
    final neo = context.neo;
    return Padding(
      padding: EdgeInsets.only(right: shadowOffset, bottom: shadowOffset),
      child: CustomPaint(
        painter: _NeoFolderPainter(
          fill: neo.paperSurface,
          ink: neo.inkBorder,
          shadow: neo.hardShadow,
          tabWidth: tabWidth,
          tabHeight: tabHeight,
          cornerRadius: cornerRadius,
          shadowOffset: shadowOffset,
        ),
        child: Padding(
          padding: EdgeInsets.only(top: tabHeight).add(contentPadding),
          child: child,
        ),
      ),
    );
  }
}

class _NeoFolderPainter extends CustomPainter {
  _NeoFolderPainter({
    required this.fill,
    required this.ink,
    required this.shadow,
    required this.tabWidth,
    required this.tabHeight,
    required this.cornerRadius,
    required this.shadowOffset,
  });

  final Color fill;
  final Color ink;
  final Color shadow;
  final double tabWidth;
  final double tabHeight;
  final double cornerRadius;
  final double shadowOffset;

  Path _buildPath(Size size, double ox, double oy) {
    final w = size.width;
    final h = size.height;
    final tw = tabWidth.clamp(24.0, w * 0.42);
    final th = tabHeight;
    final cr = cornerRadius.clamp(4.0, (h - th) / 2);
    final tcr = (th * 0.65).clamp(2.0, 8.0);
    const slope = 10.0;

    return Path()
      ..moveTo(ox + tcr, oy)
      ..lineTo(ox + tw - tcr, oy)
      ..quadraticBezierTo(ox + tw, oy, ox + tw + slope * 0.45, oy + th * 0.55)
      ..lineTo(ox + tw + slope, oy + th)
      ..lineTo(ox + w - cr, oy + th)
      ..quadraticBezierTo(ox + w, oy + th, ox + w, oy + th + cr)
      ..lineTo(ox + w, oy + h - cr)
      ..quadraticBezierTo(ox + w, oy + h, ox + w - cr, oy + h)
      ..lineTo(ox + cr, oy + h)
      ..quadraticBezierTo(ox, oy + h, ox, oy + h - cr)
      ..lineTo(ox, oy + tcr)
      ..quadraticBezierTo(ox, oy, ox + tcr, oy)
      ..close();
  }

  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawPath(_buildPath(size, shadowOffset, shadowOffset), Paint()..color = shadow);
    final body = _buildPath(size, 0, 0);
    canvas.drawPath(body, Paint()..color = fill);
    canvas.drawPath(
      body,
      Paint()
        ..color = ink
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.5
        ..strokeJoin = StrokeJoin.round,
    );
  }

  @override
  bool shouldRepaint(covariant _NeoFolderPainter old) =>
      old.fill != fill || old.ink != ink || old.shadow != shadow;
}

/// Bookbinder Layered Paper Stack Container for empty states and stacked sections.
class NeoPaperStackContainer extends StatelessWidget {
  const NeoPaperStackContainer({
    super.key,
    required this.child,
    this.cornerRadius = 14,
    this.padding = const EdgeInsets.all(20),
  });

  final Widget child;
  final double cornerRadius;
  final EdgeInsetsGeometry padding;

  @override
  Widget build(BuildContext context) {
    final neo = context.neo;
    final radius = BorderRadius.circular(cornerRadius);
    return Padding(
      padding: const EdgeInsets.only(right: 6, bottom: 6),
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          Positioned.fill(
            child: Transform.translate(
              offset: const Offset(6, 6),
              child: DecoratedBox(
                decoration: BoxDecoration(color: neo.hardShadow, borderRadius: radius),
              ),
            ),
          ),
          Positioned.fill(
            child: Transform.translate(
              offset: const Offset(3, 3),
              child: DecoratedBox(
                decoration: BoxDecoration(
                  color: neo.lowerSheetEdge,
                  borderRadius: radius,
                  border: Border.all(color: neo.inkBorder, width: 1.5),
                ),
              ),
            ),
          ),
          Container(
            width: double.infinity,
            padding: padding,
            decoration: BoxDecoration(
              color: neo.paperSurface,
              borderRadius: radius,
              border: Border.all(color: neo.inkBorder, width: 1.5),
            ),
            child: child,
          ),
        ],
      ),
    );
  }
}

/// Circular 3D Inked Stamp Button (Info, Settings, Search, Filter, Back).
class NeoCircleIconButton extends StatelessWidget {
  const NeoCircleIconButton({
    super.key,
    required this.onTap,
    required this.child,
    this.size = 36,
    this.highlighted = false,
    this.highlightBg = AppColors.amberGold,
    this.enabled = true,
  });

  final VoidCallback onTap;
  final Widget child;
  final double size;
  final bool highlighted;
  final Color highlightBg;
  final bool enabled;

  @override
  Widget build(BuildContext context) {
    final neo = context.neo;
    return NeoBrutalistPressBox(
      onTap: onTap,
      enabled: enabled,
      isCircle: true,
      width: size,
      height: size,
      shadowOffset: 2.5,
      pressDepth: 1.8,
      containerColor: highlighted ? highlightBg : neo.paperSurface,
      child: child,
    );
  }
}

/// Swiss Neo-Brutalist Cobalt Primary 3D Pill Button.
class NeoPrimaryButton extends StatelessWidget {
  const NeoPrimaryButton({
    super.key,
    required this.text,
    required this.onTap,
    this.height = 44,
    this.enabled = true,
    this.color = AppColors.cobaltBlue,
    this.textColor = Colors.white,
    this.leadingIcon,
  });

  final String text;
  final VoidCallback onTap;
  final double height;
  final bool enabled;
  final Color color;
  final Color textColor;
  final Widget? leadingIcon;

  @override
  Widget build(BuildContext context) {
    final neo = context.neo;
    return NeoBrutalistPressBox(
      onTap: onTap,
      enabled: enabled,
      isPill: true,
      height: height,
      width: double.infinity,
      shadowOffset: 3,
      pressDepth: 2,
      containerColor: enabled ? color : color.withValues(alpha: 0.45),
      shadowColor: neo.isDark ? AppColors.neoShadowDark : AppColors.neoInkLight,
      padding: const EdgeInsets.symmetric(horizontal: 14),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          if (leadingIcon != null) ...[
            leadingIcon!,
            const SizedBox(width: 6),
          ],
          Flexible(
            child: Text(
              text,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w800,
                color: textColor,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Swiss Neo-Brutalist 3D Paper Pill Button (secondary / recessed surface).
class NeoSurfacePillButton extends StatelessWidget {
  const NeoSurfacePillButton({
    super.key,
    required this.text,
    required this.onTap,
    this.height = 40,
    this.enabled = true,
    this.recessed = false,
    this.leadingIcon,
    this.trailing,
  });

  final String text;
  final VoidCallback onTap;
  final double height;
  final bool enabled;
  final bool recessed;
  final Widget? leadingIcon;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final neo = context.neo;
    return NeoBrutalistPressBox(
      onTap: onTap,
      enabled: enabled,
      isPill: true,
      height: height,
      width: double.infinity,
      shadowOffset: 3,
      pressDepth: 2,
      containerColor: recessed ? neo.secondaryPaper : neo.paperSurface,
      padding: const EdgeInsets.symmetric(horizontal: 12),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          if (leadingIcon != null) ...[
            leadingIcon!,
            const SizedBox(width: 7),
          ],
          Flexible(
            child: Text(
              text,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 12.5,
                fontWeight: FontWeight.w700,
                color: Theme.of(context).colorScheme.onSurface,
              ),
            ),
          ),
          if (trailing != null) ...[
            const SizedBox(width: 7),
            trailing!,
          ],
        ],
      ),
    );
  }
}

/// Two-Tap safety delete pill button (first tap arms confirmation, second tap deletes).
class TwoTapDeletePillButton extends StatefulWidget {
  const TwoTapDeletePillButton({
    super.key,
    required this.onConfirmedDelete,
    this.label = 'Xóa',
    this.armedLabel = 'Bấm lại xóa',
  });

  final VoidCallback onConfirmedDelete;
  final String label;
  final String armedLabel;

  @override
  State<TwoTapDeletePillButton> createState() => _TwoTapDeletePillButtonState();
}

class _TwoTapDeletePillButtonState extends State<TwoTapDeletePillButton> {
  bool _armed = false;
  Timer? _timer;

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  void _handleTap() {
    if (_armed) {
      _timer?.cancel();
      setState(() => _armed = false);
      widget.onConfirmedDelete();
    } else {
      setState(() => _armed = true);
      _timer?.cancel();
      _timer = Timer(const Duration(seconds: 3), () {
        if (mounted) setState(() => _armed = false);
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return NeoBrutalistPressBox(
      onTap: _handleTap,
      isPill: true,
      shadowOffset: 2,
      pressDepth: 1.5,
      containerColor: _armed ? AppColors.coralRed : AppColors.coralRedSoft,
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      child: Text(
        _armed ? widget.armedLabel : widget.label,
        maxLines: 1,
        style: TextStyle(
          fontSize: 11,
          fontWeight: FontWeight.w800,
          color: _armed ? Colors.white : AppColors.coralRedText,
        ),
      ),
    );
  }
}

/// Shows a Swiss Neo-Brutalist Bookbinder Floating Dialog with `5px` hard shadow.
Future<T?> showNeoFloatingDialog<T>({
  required BuildContext context,
  required WidgetBuilder builder,
  bool barrierDismissible = true,
}) {
  return showGeneralDialog<T>(
    context: context,
    barrierDismissible: barrierDismissible,
    barrierLabel: 'Dismiss',
    barrierColor: AppColors.scrim,
    transitionDuration: const Duration(milliseconds: 200),
    pageBuilder: (ctx, _, __) {
      final neo = ctx.neo;
      return Center(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 24),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 420),
            child: Material(
              color: Colors.transparent,
              child: Padding(
                padding: const EdgeInsets.only(right: 5, bottom: 5),
                child: Container(
                  decoration: BoxDecoration(
                    color: GlassBox.fill(neo.isDark),
                    borderRadius: BorderRadius.circular(18),
                    border: Border.all(color: neo.inkBorder, width: 1),
                    boxShadow: const [
                      BoxShadow(
                        color: Color(0x40000000),
                        offset: Offset(0, 8),
                        blurRadius: 28,
                      ),
                    ],
                  ),
                  clipBehavior: Clip.antiAlias,
                  child: builder(ctx),
                ),
              ),
            ),
          ),
        ),
      );
    },
    transitionBuilder: (_, anim, __, child) {
      final curved = CurvedAnimation(parent: anim, curve: Curves.easeOutBack);
      return FadeTransition(
        opacity: anim,
        child: ScaleTransition(
          scale: Tween<double>(begin: 0.92, end: 1.0).animate(curved),
          child: child,
        ),
      );
    },
  );
}
