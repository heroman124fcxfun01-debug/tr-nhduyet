import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';

/// Đo tốc độ vẽ khung hình để biết chỗ nào giật: bật ở menu Web, hiện số ở góc trên bên trái.
/// FPS = số khung vẽ trong 1 giây; "tệ nhất" = khung lâu nhất (ms); "giật" = số khung quá 20 ms.
class FrameMeter {
  static final ValueNotifier<bool> on = ValueNotifier(false);
  static final ValueNotifier<String> text = ValueNotifier('');
  static bool _hooked = false;
  static final List<double> _buf = [];
  static int _last = 0;

  static void toggle() {
    on.value = !on.value;
    _buf.clear();
    _last = DateTime.now().millisecondsSinceEpoch;
    if (on.value && !_hooked) {
      _hooked = true;
      SchedulerBinding.instance.addTimingsCallback(_cb);
    }
  }

  static void _cb(List<FrameTiming> ts) {
    if (!on.value) return;
    for (final t in ts) {
      _buf.add(t.totalSpan.inMicroseconds / 1000.0);
    }
    final now = DateTime.now().millisecondsSinceEpoch;
    if (now - _last < 1000 || _buf.isEmpty) return;
    final worst = _buf.reduce(math.max);
    final jank = _buf.where((x) => x > 20).length;
    text.value = 'FPS ${_buf.length}  tệ nhất ${worst.toStringAsFixed(0)} ms  giật $jank';
    _buf.clear();
    _last = now;
  }
}

class FrameMeterOverlay extends StatelessWidget {
  const FrameMeterOverlay({super.key});

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<bool>(
      valueListenable: FrameMeter.on,
      builder: (_, on, __) {
        if (!on) return const SizedBox.shrink();
        return Positioned(
          left: 6,
          top: MediaQuery.paddingOf(context).top + 4,
          child: IgnorePointer(
            child: ValueListenableBuilder<String>(
              valueListenable: FrameMeter.text,
              builder: (_, t, __) => Container(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                color: Colors.black87,
                child: Text(t.isEmpty ? 'Đang đo…' : t,
                    style: const TextStyle(
                        color: Colors.white,
                        fontSize: 11,
                        decoration: TextDecoration.none)),
              ),
            ),
          ),
        );
      },
    );
  }
}
