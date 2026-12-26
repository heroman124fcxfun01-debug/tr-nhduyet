import 'package:flutter/material.dart';

/// Xếp nhiều trang chồng nhau và giữ nguyên trạng thái của tất cả (trang web không bị dựng lại).
/// Đổi trang thì trang cũ đứng yên bên dưới, trang mới hiện dần đè lên và nhích từ dưới lên một đoạn
/// ngắn: phía sau lúc nào cũng có trang cũ nên không lộ nền trống.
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
  late final Animation<Offset> _rise =
      Tween<Offset>(begin: const Offset(0, 0.06), end: Offset.zero).animate(_e);

  int _from = -1;

  @override
  void didUpdateWidget(SlideStack old) {
    super.didUpdateWidget(old);
    if (old.index != widget.index) {
      _from = old.index;
      _c.forward(from: 0).whenComplete(() {
        if (mounted) setState(() => _from = -1);
      });
    }
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    // Trang đang vào phải vẽ sau cùng; khóa theo trang nên đổi thứ tự không dựng lại trang.
    final order = [
      for (var i = 0; i < widget.children.length; i++)
        if (i != widget.index) i,
      widget.index,
    ];
    return Stack(
      fit: StackFit.expand,
      children: [
        for (final i in order)
          Offstage(
            key: ValueKey('slide-$i'),
            offstage: i != widget.index && i != _from,
            child: TickerMode(
              enabled: i == widget.index,
              child: SlideTransition(
                position: i == widget.index ? _rise : const AlwaysStoppedAnimation(Offset.zero),
                child: FadeTransition(
                  opacity: i == widget.index ? _e : kAlwaysCompleteAnimation,
                  child: ColoredBox(
                    color: Theme.of(context).scaffoldBackgroundColor,
                    child: RepaintBoundary(child: widget.children[i]),
                  ),
                ),
              ),
            ),
          ),
      ],
    );
  }
}
