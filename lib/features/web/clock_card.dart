import 'dart:async';

import 'package:flutter/material.dart';

import '../../core/theme/lux.dart';
import '../../core/widgets/lux_widgets.dart' show luxPanel;

/// Khung đồng hồ đầu trang chủ: lời chào, giờ, thứ ngày và bức tranh sông núi đen trắng bên cạnh.
class ClockCard extends StatefulWidget {
  const ClockCard({super.key});

  @override
  State<ClockCard> createState() => _ClockCardState();
}

class _ClockCardState extends State<ClockCard> with WidgetsBindingObserver {
  static const _art = 'assets/images/son_thuy.png';
  static const _days = ['Thứ Hai', 'Thứ Ba', 'Thứ Tư', 'Thứ Năm', 'Thứ Sáu', 'Thứ Bảy', 'Chủ Nhật'];

  DateTime _now = DateTime.now();
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _schedule();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _timer?.cancel();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _tick();
  }

  /// Hẹn đúng đầu phút kế tiếp để số phút không bị trễ.
  void _schedule() {
    _timer?.cancel();
    final now = DateTime.now();
    final wait = Duration(seconds: 60 - now.second, milliseconds: -now.millisecond);
    _timer = Timer(wait, _tick);
  }

  void _tick() {
    if (!mounted) return;
    setState(() => _now = DateTime.now());
    _schedule();
  }

  String get _greeting {
    final h = _now.hour;
    if (h < 11) return 'Chào buổi sáng';
    if (h < 14) return 'Chào buổi trưa';
    if (h < 18) return 'Chào buổi chiều';
    return 'Chào buổi tối';
  }

  String _two(int v) => v.toString().padLeft(2, '0');

  @override
  Widget build(BuildContext context) {
    final dark = Lux.isDark(context);
    final cs = Theme.of(context).colorScheme;
    return ConstrainedBox(
      constraints: const BoxConstraints(minHeight: 108, maxHeight: 260),
      child: Container(
        decoration: luxPanel(context, radius: 18),
        padding: const EdgeInsets.all(4),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(14),
          // Trang chủ đo chiều cao tối thiểu của khung; LayoutBuilder không đo được kiểu đó nên phải nằm
          // trong Positioned (Stack bỏ qua con Positioned khi đo). Khung lấy chiều cao còn trống (108 đến 260).
          child: Stack(children: [
            Positioned.fill(child: LayoutBuilder(builder: (context, box) {
            // Khung thấp: tranh cao bằng khung, nằm bên phải. Khung cao: tranh trải ngang ở đáy, chữ ở trên.
            final tall = box.maxHeight >= 190;
            return Stack(children: [
              Positioned.fill(
                child: RepaintBoundary(
                  child: Image.asset(
                    _art,
                    fit: tall ? BoxFit.fitWidth : BoxFit.fitHeight,
                    alignment: Alignment.bottomRight,
                    filterQuality: FilterQuality.medium,
                    color: dark ? const Color(0xB3FFFFFF) : const Color(0xFF17161A),
                    colorBlendMode: BlendMode.srcIn,
                  ),
                ),
              ),
              Positioned(
                left: 14,
                top: tall ? 16 : 8,
                height: tall ? 116 : box.maxHeight - 16,
                width: tall ? 200 : 156,
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerLeft,
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(_greeting,
                          style: TextStyle(fontSize: 13, fontWeight: FontWeight.w800, color: cs.onSurfaceVariant)),
                      Text('${_two(_now.hour)}:${_two(_now.minute)}',
                          style: TextStyle(
                              fontSize: tall ? 58 : 46,
                              height: 1.12,
                              fontWeight: FontWeight.w900,
                              letterSpacing: -.5,
                              color: cs.onSurface,
                              fontFeatures: const [FontFeature.tabularFigures()])),
                      Text('${_days[_now.weekday - 1]}, ${_now.day} tháng ${_now.month}',
                          style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: cs.onSurfaceVariant)),
                    ],
                  ),
                ),
              ),
            ]);
            })),
          ]),
        ),
      ),
    );
  }
}
