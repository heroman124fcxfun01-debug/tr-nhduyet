import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:phosphor_flutter/phosphor_flutter.dart';
import '../theme/app_colors.dart';
import '../theme/app_theme.dart';
import '../theme/lux.dart';
import 'floating_nav.dart';
import 'glass.dart';
import 'neo_components.dart';
import 'neo_liquid_droplet.dart';
import '../theme/neo_shapes.dart';

/// Bộ điều khiển khối nổi + giọt nước giống giao diện Kotlin cũ.

Decoration neoRaised(BuildContext context,
    {Color? color, double radius = 16, bool enabled = true}) {
  final neo = context.neo;
  // Màu nhấn cũ (xanh, vàng nhạt) ở mọi bo góc thành đen bóng viền vàng;
  // viên thuốc / nút tròn không màu thì là nút trắng viền vàng có đế.
  final black = color == AppColors.cobaltBlue ||
      color == AppColors.amberGold ||
      color == AppColors.emeraldGreen;
  if (black || (radius >= 99 && color == null)) {
    return LuxDecoration(
        black: black,
        dark: neo.isDark,
        radius: radius,
        depth: enabled ? Lux.depth : 0,
        shadow: enabled);
  }
  final ink =
      enabled ? neo.inkBorder : neo.inkBorder.withValues(alpha: 0.25);
  return BoxDecoration(
    color: color?.withValues(alpha: 0.88) ?? GlassBox.fill(neo.isDark),
    gradient: liquidSheen(neo.isDark, color),
    borderRadius: BorderRadius.circular(radius),
    border: LiquidBoxBorder(color: ink, width: 1),
    boxShadow: enabled
        ? [
            BoxShadow(
                color: neo.dropInk, blurRadius: 10, offset: const Offset(0, 3))
          ]
        : null,
  );
}

/// Bóng cứng cho các ô tự vẽ.
List<BoxShadow> neoDrop(BuildContext context) =>
    [BoxShadow(color: context.neo.dropInk, blurRadius: 10, offset: const Offset(0, 3))];

/// Nút tròn giọt nước.
class NeoDropletButton extends StatelessWidget {
  const NeoDropletButton({
    super.key,
    required this.icon,
    required this.onTap,
    this.size = 46,
    this.iconColor,
  });

  final PhosphorDuotoneIconData icon;
  final VoidCallback? onTap;
  final double size;
  final Color? iconColor;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: SizedBox(
        width: size,
        height: size,
        child: NeoLiquidGlassDropletPill(
          child: Center(
            child: PhosphorIcon(icon,
                size: size * 0.46,
                color: iconColor ?? Theme.of(context).colorScheme.onSurface),
          ),
        ),
      ),
    );
  }
}

/// Công tắc có núm giọt nước.
class NeoDropletSwitch extends StatelessWidget {
  const NeoDropletSwitch({
    super.key,
    required this.value,
    required this.onChanged,
  });

  final bool value;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    final dark = Lux.isDark(context);
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: () => onChanged(!value),
      child: Container(
        width: 62,
        height: 32,
        padding: const EdgeInsets.all(3),
        // Bật: rãnh đen bóng, núm vàng. Tắt: rãnh trắng, núm trắng.
        decoration: LuxDecoration(black: value, dark: dark, depth: 0, shadow: false),
        child: AnimatedAlign(
          duration: const Duration(milliseconds: 320),
          curve: Curves.easeOutCubic,
          alignment: value ? Alignment.centerRight : Alignment.centerLeft,
          child: Container(
            width: 26,
            height: 26,
            decoration: value
                ? const BoxDecoration(
                    shape: BoxShape.circle,
                    gradient: LinearGradient(
                        begin: Alignment.topCenter,
                        end: Alignment.bottomCenter,
                        colors: [Color(0xFFFFF0C4), Color(0xFFC6A15B)]),
                    boxShadow: [BoxShadow(color: Color(0x55000000), blurRadius: 3, offset: Offset(0, 1))],
                  )
                : LuxDecoration(dark: dark, depth: 1.5),
          ),
        ),
      ),
    );
  }
}

/// Dòng "nhãn + công tắc".
class NeoSwitchRow extends StatelessWidget {
  const NeoSwitchRow({
    super.key,
    required this.title,
    required this.value,
    required this.onChanged,
    this.icon,
    this.subtitle,
  });

  final String title;
  final String? subtitle;
  final PhosphorDuotoneIconData? icon;
  final bool value;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 7),
      child: Row(
        children: [
          if (icon != null) ...[
            PhosphorIcon(icon!, size: 20, color: Lux.icon(Lux.isDark(context))),
            const SizedBox(width: 10),
          ],
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title,
                    style: const TextStyle(
                        fontSize: 13.5, fontWeight: FontWeight.w600)),
                if (subtitle != null)
                  Text(subtitle!,
                      style: TextStyle(
                          fontSize: 11,
                          color:
                              Theme.of(context).colorScheme.onSurfaceVariant)),
              ],
            ),
          ),
          const SizedBox(width: 8),
          NeoDropletSwitch(value: value, onChanged: onChanged),
        ],
      ),
    );
  }
}

/// Dòng "nhãn  (−) [giá trị] (+)".
class NeoStepper extends StatelessWidget {
  const NeoStepper({
    super.key,
    required this.label,
    required this.value,
    required this.min,
    required this.max,
    required this.step,
    required this.format,
    required this.onChanged,
    this.enabled = true,
    this.values,
  });

  final String label;
  final double value;
  final double min;
  final double max;
  final double step;

  /// Các mức cho sẵn (tăng dần): có thì +/- nhảy theo mức, không theo [step].
  final List<double>? values;
  final String Function(double value) format;
  final ValueChanged<double> onChanged;
  final bool enabled;

  double _next(double delta) {
    final list = values;
    if (list == null) return (value + delta).clamp(min, max).toDouble();
    return delta > 0
        ? list.firstWhere((v) => v > value + 0.001, orElse: () => list.last)
        : list.lastWhere((v) => v < value - 0.001, orElse: () => list.first);
  }

  @override
  Widget build(BuildContext context) {
    Widget round(PhosphorDuotoneIconData icon, double delta) => GestureDetector(
          onTap: enabled
              ? () => onChanged(_next(delta))
              : null,
          child: Container(
            width: 36,
            height: 36,
            decoration: neoRaised(context, radius: 99, enabled: enabled),
            child: PhosphorIcon(icon, size: 18),
          ),
        );
    return Opacity(
      opacity: enabled ? 1 : 0.4,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 7),
        child: Row(
          children: [
            Expanded(
                child: Text(label, style: const TextStyle(fontSize: 13.5))),
            round(PhosphorIconsDuotone.minus, -step),
            const SizedBox(width: 8),
            Container(
              width: 68,
              height: 34,
              alignment: Alignment.center,
              decoration: neoRaised(context,
                  radius: 99,
                  color: Theme.of(context).colorScheme.surfaceContainerHighest,
                  enabled: false),
              child: Text(format(value), style: const TextStyle(fontSize: 12)),
            ),
            const SizedBox(width: 8),
            round(PhosphorIconsDuotone.plus, step),
          ],
        ),
      ),
    );
  }
}

/// Ô chọn dạng viên thuốc, bấm mở danh sách khối nổi.
class NeoDropdown<T> extends StatelessWidget {
  const NeoDropdown({
    super.key,
    required this.values,
    required this.selected,
    required this.labelOf,
    required this.onChanged,
    this.title = 'Chọn',
    this.styleOf,
    this.expand = false,
    this.compact = false,
    this.bare = false,
  });

  final List<T> values;
  final T selected;
  final String Function(T value) labelOf;
  final TextStyle Function(T value)? styleOf;
  final ValueChanged<T> onChanged;
  final String title;
  final bool expand;
  /// Nút nhỏ gọn một dòng, cùng cỡ với các nút lọc ở Library.
  final bool compact;
  /// Không vẽ khung riêng: để đặt trong một viên thuốc dài chứa nhiều nút.
  final bool bare;

  Future<void> _open(BuildContext context) async {
    final picked = await showModalBottomSheet<(T,)>(
      context: context,
      isScrollControlled: true,
      builder: (ctx) => ConstrainedBox(
        constraints: BoxConstraints(
            maxHeight: MediaQuery.of(ctx).size.height * 0.75),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            NeoSheetHeader(title: title),
            Flexible(
              child: ListView(
                shrinkWrap: true,
                padding: const EdgeInsets.fromLTRB(18, 4, 20, 24),
                children: [
                  for (final v in values)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 10),
                      child: GestureDetector(
                        onTap: () => Navigator.pop(ctx, (v,)),
                        child: SizedBox(
                          height: 52,
                          child: DecoratedBox(
                            decoration: neoRaised(ctx,
                                radius: 99, color: v == selected ? AppColors.cobaltBlue : null),
                            child: _item(ctx, v, v == selected),
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
    if (picked != null) onChanged(picked.$1);
  }

  Widget _item(BuildContext context, T v, bool checked) => Padding(
        padding: const EdgeInsets.symmetric(horizontal: 18),
        child: Row(
          children: [
            Expanded(
              child: Text(labelOf(v),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: (styleOf?.call(v) ?? const TextStyle(fontSize: 14))
                      .copyWith(color: checked ? Lux.goldOnBlack : null)),
            ),
            if (checked)
              const PhosphorIcon(PhosphorIconsDuotone.checkCircle,
                  color: Lux.goldOnBlack),
          ],
        ),
      );

  @override
  Widget build(BuildContext context) {
    final text = Text(
      labelOf(selected),
      textAlign: bare ? TextAlign.center : null,
      maxLines: compact ? 1 : 2,
      overflow: TextOverflow.ellipsis,
      style: (styleOf?.call(selected) ?? const TextStyle()).copyWith(
          fontSize: compact ? 11 : 13,
          fontWeight: compact ? FontWeight.w800 : null,
          color: Theme.of(context).colorScheme.onSurface),
    );
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: () => _open(context),
      child: Container(
        constraints: BoxConstraints(minHeight: bare ? 0 : (compact ? 35 : 40)),
        padding: EdgeInsets.symmetric(
            horizontal: compact ? 10 : 14, vertical: compact ? 0 : 3),
        decoration: bare ? null : neoRaised(context, radius: compact ? 99 : 14),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          mainAxisSize: expand ? MainAxisSize.max : MainAxisSize.min,
          children: [
            if (expand) Expanded(child: text) else text,
            SizedBox(width: compact ? 3 : 6),
            PhosphorIcon(PhosphorIconsDuotone.caretDown,
                size: compact ? 16 : 18, color: Lux.icon(Lux.isDark(context))),
          ],
        ),
      ),
    );
  }
}

/// Đầu bảng: thanh kéo, tiêu đề và nút đóng.
class NeoSheetHeader extends StatelessWidget {
  const NeoSheetHeader({super.key, required this.title, this.subtitle});

  final String title;
  final String? subtitle;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(18, 8, 18, 8),
      child: Column(
        children: [
          Container(
            width: 42,
            height: 4,
            decoration: BoxDecoration(
              color: Colors.grey.shade400,
              borderRadius: BorderRadius.circular(99),
            ),
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(title, style: const TextStyle(fontSize: 17)),
                    if (subtitle != null)
                      Text(subtitle!,
                          style: TextStyle(
                              fontSize: 11,
                              color: Theme.of(context)
                                  .colorScheme
                                  .onSurfaceVariant)),
                  ],
                ),
              ),
              GestureDetector(
                onTap: () => Navigator.of(context).pop(),
                child: Container(
                  width: 34,
                  height: 34,
                  decoration: neoRaised(context, radius: 99),
                  child: const PhosphorIcon(PhosphorIconsDuotone.x, size: 18),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

/// Nút khối nổi lớn (viên thuốc) như bản cũ.
class NeoBlockButton extends StatelessWidget {
  const NeoBlockButton({
    super.key,
    required this.onTap,
    this.text,
    this.icon,
    this.fill,
    this.foreground,
    this.height = 48,
    this.radius = 99,
    this.enabled = true,
  });

  final VoidCallback onTap;
  final String? text;
  final PhosphorDuotoneIconData? icon;
  final Color? fill;
  final Color? foreground;
  final double height;
  final double radius;
  final bool enabled;

  @override
  Widget build(BuildContext context) {
    final black = fill == AppColors.cobaltBlue ||
        fill == AppColors.amberGold ||
        fill == AppColors.emeraldGreen;
    final fg = black
        ? Lux.goldOnBlack
        : foreground ?? Theme.of(context).colorScheme.onSurface;
    final ic = black ? Lux.goldOnBlack : foreground ?? Lux.icon(Lux.isDark(context));
    return NeoPressEffect(
      onTap: enabled ? onTap : null,
      child: Opacity(
        opacity: enabled ? 1 : 0.45,
        child: Container(
          height: height,
          constraints: BoxConstraints(minWidth: height),
          padding: EdgeInsets.symmetric(
              horizontal: text == null ? 0 : (height < 36 ? 10 : 14)),
          decoration: neoRaised(context,
              color: fill, radius: radius, enabled: enabled),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              if (icon != null) PhosphorIcon(icon!, size: height < 36 ? 16 : 19, color: ic),
              if (icon != null && text != null) const SizedBox(width: 7),
              if (text != null)
                Flexible(
                  child: Text(text!,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      textAlign: TextAlign.center,
                      style: TextStyle(
                          fontSize: height < 36 ? 12 : 13.5, color: fg)),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class NeoMenuItem {
  const NeoMenuItem(this.label, this.icon, this.onTap,
      {this.color, this.tintText = false, this.custom, this.filled = false});

  final String label;
  final PhosphorDuotoneIconData icon;
  final VoidCallback onTap;
  final Color? color;
  final bool tintText;

  /// Dòng tự vẽ (ví dụ bộ chỉnh cỡ chữ), bấm không đóng menu.
  final Widget? custom;

  /// Đang bật (ví dụ đã yêu thích): tô đặc lớp nền của icon.
  final bool filled;
}

/// Menu kính nổi: bung ra mượt từ góc [origin] (mặc định góc dưới phải, chỗ
/// nút ba chấm của thanh địa chỉ), kèm làm mờ nền nhẹ phía sau.
Offset? _lastDown;
bool _downHooked = false;

void _hookDown() {
  if (_downHooked) return;
  _downHooked = true;
  GestureBinding.instance.pointerRouter.addGlobalRoute((e) {
    if (e is PointerDownEvent) _lastDown = e.position;
  });
}

/// Gọi lúc mở app để menu đầu tiên cũng biết chỗ vừa bấm.
void watchMenuTaps() => _hookDown();

/// Nếu không chỉ rõ [origin], menu xổ ra từ phía nút vừa bấm (trái/giữa/phải, trên/dưới).
Future<void> showNeoMenu(
  BuildContext context,
  List<NeoMenuItem> items, {
  Alignment? origin,
}) async {
  _hookDown();
  if (origin == null) {
    final sz = MediaQuery.sizeOf(context);
    final p = _lastDown;
    if (p == null) {
      origin = Alignment.bottomRight;
    } else {
      final fx = p.dx / sz.width;
      final fy = p.dy / sz.height;
      origin = Alignment(fx < 0.36 ? -1 : (fx > 0.64 ? 1 : 0), fy < 0.3 ? -1 : 1);
    }
  }
  final org = origin;
  // Nằm trên một WebView (Web, YouTube): mỗi khung hình hiệu ứng buộc phải ghép lại cả trang nên giật mạnh.
  // Ở đó hiện thẳng một khung, không mờ dần, không phóng, không tối nền.
  final lite = NavController.current?.overWebView ?? false;
  final picked = await showGeneralDialog<NeoMenuItem>(
    context: context,
    barrierDismissible: true,
    barrierLabel: 'Đóng menu',
    barrierColor: lite ? Colors.transparent : Colors.black.withValues(alpha: 0.18),
    transitionDuration: lite ? Duration.zero : const Duration(milliseconds: 200),
    transitionBuilder: (ctx, anim, _, child) {
      if (lite) return child;
      final curved = CurvedAnimation(
        parent: anim,
        curve: Curves.easeOutCubic,
        reverseCurve: Curves.easeInCubic,
      );
      return FadeTransition(
        opacity: curved,
        child: ScaleTransition(
          alignment: org,
          scale: Tween<double>(begin: 0.55, end: 1).animate(curved),
          child: child,
        ),
      );
    },
    pageBuilder: (ctx, _, __) => _GlassMenuPage(items: items, origin: org),
  );
  picked?.onTap();
}

class _GlassMenuPage extends StatelessWidget {
  const _GlassMenuPage({required this.items, required this.origin});

  final List<NeoMenuItem> items;
  final Alignment origin;

  @override
  Widget build(BuildContext context) {
    final mq = MediaQuery.of(context);
    final dark = Theme.of(context).brightness == Brightness.dark;
    final fromBottom = origin.y > 0.5;
    final fromTop = origin.y < -0.5;
    final top = mq.padding.top + (fromTop ? 56 : 12);
    final bottom = mq.padding.bottom +
        (fromBottom
            ? kDockBottom + kDockHeight + kDockGap + kAddressHeight + 8
            : 12);
    final base = dark ? const Color(0xFF1B1B22) : Colors.white;
    final line = (dark ? Colors.white : Colors.black).withValues(alpha: 0.08);
    return Padding(
      padding: EdgeInsets.fromLTRB(12, top, 12, bottom),
      child: Align(
        alignment: origin,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 310),
          // Vẽ một lần rồi phóng to/cuộn như tấm ảnh, đỡ giật khi nằm trên trang web.
          child: RepaintBoundary(
            // Cùng kính với dock và thẻ: đổi nền, độ trong, màu pha ở Cài đặt thì menu đổi theo.
            // Lớp nền đục nhẹ phía sau để chữ vẫn rõ khi menu nằm trên trang web.
            child: DecoratedBox(
            decoration: BoxDecoration(
              color: Colors.transparent,
              borderRadius: BorderRadius.circular(26),
            ),
            child: GlassBox(
            radius: 26,
            // Nhòe nền phía sau và đục như menu iPhone.
            blur: 24,
            density: 0.93,
            shrink: true,
            child: Material(
              type: MaterialType.transparency,
              borderRadius: BorderRadius.circular(26),
              clipBehavior: Clip.antiAlias,
              child: ListView.separated(
                shrinkWrap: true,
                physics: const ClampingScrollPhysics(),
                padding: const EdgeInsets.symmetric(vertical: 6),
                itemCount: items.length,
                separatorBuilder: (_, __) => Divider(
                    height: 1, thickness: 1, indent: 16, endIndent: 16, color: line),
                itemBuilder: (_, i) {
                  final item = items[i];
                  if (item.custom != null) return item.custom!;
                  return InkWell(
                    onTap: () => Navigator.pop(context, item),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 16, vertical: 13),
                      child: Row(
                        children: [
                          PhosphorIcon(item.icon,
                              size: 20, color: item.color, duotoneSecondaryOpacity: item.filled ? 1 : 0.2),
                          const SizedBox(width: 14),
                          Expanded(
                            child: Text(item.label,
                                style: TextStyle(
                                    fontSize: 15,
                                    fontWeight: FontWeight.w600,
                                    color: item.tintText ? item.color : null)),
                          ),
                        ],
                      ),
                    ),
                  );
                },
              ),
            ),
          ),
          ),
          ),
        ),
      ),
    );
  }
}

/// Bọc một dòng chọn (ListTile, công tắc, ô tích) thành khối nổi riêng.
class NeoTile extends StatelessWidget {
  const NeoTile({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(2, 4, 4, 6),
      child: DecoratedBox(
        decoration: neoRaised(context, radius: 14),
        child: Material(
          type: MaterialType.transparency,
          borderRadius: BorderRadius.circular(14),
          clipBehavior: Clip.antiAlias,
          child: child,
        ),
      ),
    );
  }
}

/// Nút lún xuống khi bấm rồi bật lên, giữ đủ lâu để mắt kịp thấy.
class NeoPressEffect extends StatefulWidget {
  const NeoPressEffect({super.key, required this.onTap, required this.child});

  final VoidCallback? onTap;
  final Widget child;

  @override
  State<NeoPressEffect> createState() => _NeoPressEffectState();
}

class _NeoPressEffectState extends State<NeoPressEffect> {
  bool _down = false;

  void _release() {
    Future<void>.delayed(const Duration(milliseconds: 110), () {
      if (mounted) setState(() => _down = false);
    });
  }

  @override
  Widget build(BuildContext context) {
    final active = widget.onTap != null;
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTapDown: active ? (_) => setState(() => _down = true) : null,
      onTapUp: active ? (_) => _release() : null,
      onTapCancel: active ? _release : null,
      onTap: widget.onTap,
      child: AnimatedScale(
        scale: _down ? 0.94 : 1,
        duration: const Duration(milliseconds: 110),
        curve: Curves.easeOutCubic,
        child: widget.child,
      ),
    );
  }
}

/// Viên thuốc dài nhiều mục với giọt nước trượt theo mục đang chọn
/// (giống thanh Sách · Tác giả · Sách nói ở Library).
class NeoSegmentedCapsule extends StatelessWidget {
  const NeoSegmentedCapsule({
    super.key,
    required this.labels,
    required this.selectedIndex,
    required this.onSelect,
  });

  final List<String> labels;
  final int selectedIndex;
  final ValueChanged<int> onSelect;

  @override
  Widget build(BuildContext context) {
    final neo = context.neo;
    return Container(
      height: 35,
      padding: const EdgeInsets.all(2.5),
      decoration: neoCapsuleDecoration(context),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final segWidth = constraints.maxWidth / labels.length;
          return Stack(
            children: [
              if (selectedIndex >= 0)
                AnimatedPositioned(
                  duration: const Duration(milliseconds: 240),
                  curve: Curves.easeOutCubic,
                  left: segWidth * selectedIndex,
                  top: 0,
                  bottom: 0,
                  width: segWidth,
                  child: DecoratedBox(
                    decoration: LuxDecoration(black: true, dark: neo.isDark, depth: 0),
                  ),
                ),
              Row(
                children: [
                  for (var i = 0; i < labels.length; i++)
                    Expanded(
                      child: GestureDetector(
                        behavior: HitTestBehavior.opaque,
                        onTap: () => onSelect(i),
                        child: Center(
                          child: FittedBox(
                            fit: BoxFit.scaleDown,
                            child: Text(
                              labels[i],
                              maxLines: 1,
                              style: TextStyle(
                                fontSize: 11.2,
                                fontWeight: i == selectedIndex
                                    ? FontWeight.w900
                                    : FontWeight.w600,
                                color: i == selectedIndex
                                    ? Lux.goldOnBlack
                                    : Theme.of(context)
                                        .colorScheme
                                        .onSurfaceVariant,
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ],
          );
        },
      ),
    );
  }
}

/// Khung viên thuốc dài dùng chung (ô tìm kiếm, thanh nhiều mục): trắng viền vàng có đế.
Decoration neoCapsuleDecoration(BuildContext context) =>
    LuxDecoration(dark: context.neo.isDark);
