import 'dart:async';

import 'package:flutter/material.dart';

import '../app_settings.dart';
import 'slide_stack.dart';

/// Nội dung nổi dần lên từ phía dưới, lần lượt theo [index]. Nằm trong một trang của [SlideStack]
/// thì mỗi lần trang được mở lại sẽ nổi lên lại.
class RiseIn extends StatefulWidget {
  const RiseIn(
      {super.key,
      required this.index,
      required this.child,
      this.animate = true,
      this.always = false,
      this.duration = const Duration(milliseconds: 420)});

  final int index;

  /// Thời gian một khối đi lên.
  final Duration duration;

  /// false = hiện thẳng, không hiệu ứng (nội dung đến muộn sau khi trang đã dựng xong).
  final bool animate;

  /// true = vẫn đi lên trong lúc trang đang mở (dùng với cardsRoute, trang chỉ mờ vào).
  final bool always;
  final Widget child;

  @override
  State<RiseIn> createState() => _RiseInState();
}

class _RiseInState extends State<RiseIn> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(vsync: this, duration: widget.duration);
  late final Animation<double> _t =
      CurvedAnimation(parent: _c, curve: Curves.easeOutCubic);

  int _stamp = -1; // -1 = chưa chạy lần nào
  bool _light = false; // trang nhẹ: chỉ trượt lên, xem PageStamp.light
  Timer? _wait;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final page = PageStamp.of(context);
    final stamp = page?.stamp ?? 0;
    _light = page?.light ?? false;
    if (stamp == _stamp) return;
    final first = _stamp < 0;
    _stamp = stamp;
    var now = false;
    if (first) {
      // Trang còn đang chuyển cảnh thì hiện thẳng: hai lớp hiệu ứng chồng nhau gây giật.
      final route = ModalRoute.of(context);
      final slides = !widget.always || AppSettings.instance.transStyle != 0;
      final entering = slides &&
          route != null &&
          (route.offstage || route.animation?.status == AnimationStatus.forward);
      // Lúc mới mở app đã có hiệu ứng mở màn riêng.
      if (!widget.animate || entering || (page != null && stamp == 0)) {
        _c.value = 1;
        return;
      }
      // Ô được tạo ra do đang lướt danh sách: không bắt chờ tới lượt.
      now = context.findAncestorStateOfType<ScrollableState>()?.position.isScrollingNotifier.value ?? false;
    } else if (!widget.animate) {
      return;
    }
    final step = widget.index.clamp(0, 6);
    // Trang nhẹ: đợi trang cũ (có thể là trang web) gỡ khỏi màn xong rồi mới bắt đầu trượt.
    _play(now
        ? Duration.zero
        : Duration(milliseconds: _light ? 110 + step * 50 : step * 100));
  }

  void _play(Duration delay) {
    _wait?.cancel();
    _c.value = 0;
    // Đợi khung hình đầu của trang vẽ xong rồi mới chạy, để việc vẽ nền không ăn mất đoạn đầu hiệu ứng.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _wait?.cancel();
      _wait = Timer(delay, () {
        if (mounted) _c.forward();
      });
    });
  }

  @override
  void dispose() {
    _wait?.cancel();
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (_light) {
      return AnimatedBuilder(
        animation: _t,
        child: RepaintBoundary(child: widget.child),
        builder: (_, child) => Transform.translate(offset: Offset(0, (1 - _t.value) * 28), child: child),
      );
    }
    // Nội dung vẽ một lần vào RepaintBoundary rồi chỉ dịch/mờ như tấm ảnh: không vẽ lại thẻ phim mỗi khung hình.
    return FadeTransition(
      opacity: _t,
      child: AnimatedBuilder(
        animation: _t,
        child: RepaintBoundary(child: widget.child),
        builder: (_, child) => Transform.translate(
          offset: Offset(0, (1 - _t.value) * 44),
          child: Transform.scale(scale: 0.96 + 0.04 * _t.value, child: child),
        ),
      ),
    );
  }
}
