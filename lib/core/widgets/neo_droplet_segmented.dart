import '../theme/neo_shapes.dart';
import 'package:flutter/material.dart';
import '../theme/app_theme.dart';
import 'neo_liquid_droplet.dart';

/// Thanh chọn khối nổi: "giọt nước" trượt giữa các lựa chọn như app Kotlin cũ.
class NeoDropletSegmented<T> extends StatelessWidget {
  const NeoDropletSegmented({
    super.key,
    required this.values,
    required this.selected,
    required this.labelOf,
    required this.onChanged,
    this.height = 46,
  });

  final List<T> values;
  final T selected;
  final String Function(T value) labelOf;
  final ValueChanged<T> onChanged;
  final double height;

  @override
  Widget build(BuildContext context) {
    final neo = context.neo;
    final cs = Theme.of(context).colorScheme;
    final index = values.indexOf(selected);
    return Container(
      height: height,
      padding: const EdgeInsets.all(3),
      decoration: BoxDecoration(
        color: neo.paperSurface,
        gradient: liquidSheen(neo.isDark, neo.paperSurface),
        borderRadius: BorderRadius.circular(height),
        border: LiquidBoxBorder(color: neo.inkBorder, width: 1),
        boxShadow: [
          BoxShadow(color: neo.dropInk, blurRadius: 10, offset: const Offset(0, 3)),
        ],
      ),
      child: LayoutBuilder(
        builder: (context, box) {
          final w = box.maxWidth / values.length;
          return Stack(
            children: [
              if (index >= 0)
                AnimatedPositioned(
                  duration: const Duration(milliseconds: 380),
                  curve: Curves.easeOutCubic,
                  left: w * index,
                  top: 0,
                  bottom: 0,
                  width: w,
                  child: const NeoLiquidGlassDropletPill(
                    child: SizedBox.expand(),
                  ),
                ),
              Row(
                children: [
                  for (final v in values)
                    Expanded(
                      child: GestureDetector(
                        behavior: HitTestBehavior.opaque,
                        onTap: () => onChanged(v),
                        child: Center(
                          child: Text(
                            labelOf(v),
                            maxLines: 2,
                            textAlign: TextAlign.center,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight:
                                  v == selected ? FontWeight.w800 : FontWeight.w500,
                              color: cs.onSurface,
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
