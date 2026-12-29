import 'dart:async';

import 'package:flutter/material.dart';

/// Số lần trang này được mở. Đổi số thì các khối [RiseIn] bên trong nổi lên lại lần lượt.
class PageStamp extends InheritedWidget {
  const PageStamp({super.key, required this.stamp, this.light = false, required super.child});

  final int stamp;

  /// Trang nặng (nhiều ảnh bìa, có thanh kính): các khối chỉ trượt lên, không mờ dần / phóng to,
  /// nên khỏi phải dựng thêm lớp vẽ riêng ở mỗi khung hình.
  final bool light;

  static PageStamp? of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<PageStamp>();

  @override
  bool updateShouldNotify(PageStamp old) => old.stamp != stamp || old.light != light;
}

/// Xếp nhiều trang chồng nhau và giữ nguyên trạng thái của tất cả (trang web không bị dựng lại).
/// Trang có các khối nội dung ([cascade] = true): nền trang mới hiện đặc ngay, từng khối nổi lên lần
/// lượt; không phải làm mờ cả màn mỗi khung hình nên nhẹ hơn.
/// Trang web: trang cũ đứng yên bên dưới, trang mới hiện dần đè lên và nhích từ dưới lên một đoạn ngắn.
class SlideStack extends StatefulWidget {
  const SlideStack({
    super.key,
    required this.index,
    required this.children,
    this.cascade,
    this.light,
  });

  final int index;
  final List<Widget> children;

  /// Trang [index] lúc này có hiện theo từng khối hay không.
  final bool Function(int index)? cascade;

  /// Trang [index] dùng hiệu ứng nhẹ (xem [PageStamp.light]).
  final bool Function(int index)? light;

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
  Timer? _drop;
  late final List<int> _stamps = List.filled(widget.children.length, 0);

  @override
  void didUpdateWidget(SlideStack old) {
    super.didUpdateWidget(old);
    if (old.index != widget.index) {
      _from = old.index;
      _stamps[widget.index]++;
      _drop?.cancel();
      if (widget.cascade?.call(widget.index) ?? false) {
        _c.value = 1;
        // Giữ trang cũ thêm vài khung hình (đang bị che kín) rồi mới bỏ, để trang web rời đi không chớp.
        _drop = Timer(const Duration(milliseconds: 80), () {
          if (mounted) setState(() => _from = -1);
        });
      } else {
        _c.forward(from: 0).whenComplete(() {
          if (mounted) setState(() => _from = -1);
        });
      }
    }
  }

  @override
  void dispose() {
    _drop?.cancel();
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
                    child: PageStamp(
                      stamp: _stamps[i],
                      light: widget.light?.call(i) ?? false,
                      child: RepaintBoundary(child: widget.children[i]),
                    ),
                  ),
                ),
              ),
            ),
          ),
      ],
    );
  }
}
