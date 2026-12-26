import 'package:flutter/material.dart';

import 'motion_snapshot.dart';

/// Xếp nhiều trang chồng nhau và giữ nguyên trạng thái của tất cả (trang web không bị dựng lại).
/// Đổi trang thì trang cũ ẩn ngay, trang mới nhích lên một đoạn ngắn và hiện dần: mỗi khung hình
/// chỉ phải vẽ một trang nên không khựng.
class SlideStack extends StatefulWidget {
  const SlideStack({
    super.key,
    required this.index,
    required this.children,
  });

  final int index;
  final List<Widget> children;

  @override
  State<SlideStack> createState() => _SlideStackState();
}

class _SlideStackState extends State<SlideStack>
    with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
      vsync: this, duration: const Duration(milliseconds: 240), value: 1);
  late final Animation<double> _e = CurvedAnimation(parent: _c, curve: Curves.easeOutCubic);
  late final Animation<double> _fade = Tween<double>(begin: 0.25, end: 1).animate(_e);
  late final Animation<Offset> _rise =
      Tween<Offset>(begin: const Offset(0, 0.06), end: Offset.zero).animate(_e);

  @override
  void didUpdateWidget(SlideStack old) {
    super.didUpdateWidget(old);
    if (old.index != widget.index) _c.forward(from: 0);
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Stack(
      fit: StackFit.expand,
      children: [
        for (var i = 0; i < widget.children.length; i++)
          Offstage(
            key: ValueKey('slide-$i'),
            offstage: i != widget.index,
            child: TickerMode(
              enabled: i == widget.index,
              child: SlideTransition(
                position: i == widget.index ? _rise : const AlwaysStoppedAnimation(Offset.zero),
                child: FadeTransition(
                  opacity: i == widget.index ? _fade : kAlwaysCompleteAnimation,
                  // Trang không có WebView được chụp thành một tấm ảnh trong lúc chuyển.
                  child: MotionSnapshot(motions: [_c], child: widget.children[i]),
                ),
              ),
            ),
          ),
      ],
    );
  }
}
