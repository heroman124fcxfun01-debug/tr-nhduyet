import 'package:flutter/material.dart';
import '../theme/app_colors.dart';
import '../theme/app_theme.dart';
import 'neo_liquid_droplet.dart';

/// Ba mục trên thanh dock dưới cùng.
enum AppTab {
  web('Web', Icons.public_rounded),
  macro('Macro', Icons.movie_filter_rounded),
  music('Music', Icons.music_note_rounded);

  const AppTab(this.label, this.icon);
  final String label;
  final IconData icon;
}

/// Thanh dock hình viên thuốc nổi khối, giọt nước thủy tinh trượt sau mục đang chọn
/// (cùng kiểu với dock của Booknew).
class AppDock extends StatefulWidget {
  const AppDock({
    super.key,
    required this.selected,
    required this.onSelect,
  });

  final AppTab selected;
  final ValueChanged<AppTab> onSelect;

  @override
  State<AppDock> createState() => _AppDockState();
}

class _AppDockState extends State<AppDock> {
  AppTab? _pressed;

  @override
  Widget build(BuildContext context) {
    final neo = context.neo;
    const tabs = AppTab.values;

    return SafeArea(
      top: false,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
        child: Center(
          heightFactor: 1,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 420),
            child: Padding(
              padding: const EdgeInsets.only(right: 3.5, bottom: 3.5),
              child: Container(
                height: 60,
                padding: const EdgeInsets.all(4),
                decoration: BoxDecoration(
                  color: neo.paperSurface,
                  borderRadius: BorderRadius.circular(999),
                  border: Border.all(color: neo.inkBorder, width: 1.5),
                  boxShadow: [
                    BoxShadow(
                      color: neo.hardShadow,
                      offset: const Offset(3.5, 3.5),
                      blurRadius: 0,
                    ),
                  ],
                ),
                child: LayoutBuilder(
                  builder: (context, constraints) {
                    final segment = constraints.maxWidth / tabs.length;
                    final isPressed = _pressed != null;
                    final activeTint =
                        neo.isDark ? Colors.white : AppColors.neoInkLight;
                    final inactiveTint = neo.isDark
                        ? const Color(0xFFA1A1AA)
                        : const Color(0xFF52525B);

                    return Stack(
                      children: [
                        // Giọt nước trượt theo mục đang chọn.
                        TweenAnimationBuilder<double>(
                          tween:
                              Tween<double>(end: widget.selected.index.toDouble()),
                          duration: const Duration(milliseconds: 280),
                          curve: Curves.easeOutBack,
                          builder: (context, position, child) => Positioned(
                            left: segment * position,
                            top: 0,
                            bottom: 0,
                            width: segment,
                            child: child!,
                          ),
                          child: Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 1),
                            child: NeoLiquidGlassDropletPill(
                              borderWidth: 1.2,
                              shadowOffset: 1.2,
                              stretchX: isPressed ? 1.08 : 1.0,
                              squishY: isPressed ? 0.92 : 1.0,
                            ),
                          ),
                        ),
                        Row(
                          children: [
                            for (final tab in tabs)
                              Expanded(
                                child: GestureDetector(
                                  behavior: HitTestBehavior.opaque,
                                  onTapDown: (_) => setState(() => _pressed = tab),
                                  onTapUp: (_) {
                                    setState(() => _pressed = null);
                                    widget.onSelect(tab);
                                  },
                                  onTapCancel: () => setState(() => _pressed = null),
                                  child: AnimatedScale(
                                    scale: _pressed == tab ? 0.94 : 1.0,
                                    duration: const Duration(milliseconds: 90),
                                    child: Column(
                                      mainAxisAlignment: MainAxisAlignment.center,
                                      children: [
                                        Icon(
                                          tab.icon,
                                          size: 21,
                                          color: tab == widget.selected
                                              ? activeTint
                                              : inactiveTint,
                                        ),
                                        const SizedBox(height: 2),
                                        Text(
                                          tab.label,
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: TextStyle(
                                            fontSize: 10.5,
                                            height: 1.15,
                                            fontWeight: tab == widget.selected
                                                ? FontWeight.w800
                                                : FontWeight.w600,
                                            color: tab == widget.selected
                                                ? activeTint
                                                : inactiveTint,
                                          ),
                                        ),
                                      ],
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
              ),
            ),
          ),
        ),
      ),
    );
  }
}
