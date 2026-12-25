import 'package:flutter/material.dart';

/// Nội dung nhảy dần lên từ phía dưới, lần lượt theo [index] (không đổ đầy từ
/// trên xuống).
class RiseIn extends StatefulWidget {
  const RiseIn({super.key, required this.index, required this.child, this.animate = true});

  final int index;

  /// false = hiện thẳng, không hiệu ứng (nội dung đến muộn sau khi trang đã dựng xong).
  final bool animate;
  final Widget child;

  @override
  State<RiseIn> createState() => _RiseInState();
}

class _RiseInState extends State<RiseIn> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
      vsync: this, duration: const Duration(milliseconds: 560));
  late final Animation<double> _t =
      CurvedAnimation(parent: _c, curve: Curves.easeOutBack);

  bool _started = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_started) return;
    _started = true;
    // Trang còn đang chuyển cảnh thì hiện thẳng: hai lớp hiệu ứng chồng nhau gây giật.
    final route = ModalRoute.of(context);
    final entering = route != null &&
        (route.offstage || route.animation?.status == AnimationStatus.forward);
    if (!widget.animate || entering) {
      _c.value = 1;
      return;
    }
    final delay = Duration(milliseconds: (widget.index.clamp(0, 12)) * 85);
    Future<void>.delayed(delay, () {
      if (mounted) _c.forward();
    });
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    // Nội dung vẽ một lần vào RepaintBoundary rồi chỉ dịch/mờ như tấm ảnh: không vẽ lại thẻ phim mỗi khung hình.
    return FadeTransition(
      opacity: _c,
      child: AnimatedBuilder(
        animation: _t,
        child: RepaintBoundary(child: widget.child),
        builder: (_, child) => Transform.translate(
          offset: Offset(0, (1 - _t.value) * 70),
          child: child,
        ),
      ),
    );
  }
}
