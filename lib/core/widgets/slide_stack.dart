import 'package:flutter/material.dart';

import 'motion_snapshot.dart';

/// Xếp nhiều trang chồng nhau và giữ nguyên trạng thái của tất cả (trang web không bị dựng lại).
/// Đổi trang thì trang mới trượt vào từ dưới lên ([dir] = 1) hoặc từ trên xuống ([dir] = -1),
/// trang cũ trượt ra phía ngược lại.
class SlideStack extends StatefulWidget {
  const SlideStack({
    super.key,
    required this.index,
    required this.dir,
    required this.children,
  });

  final int index;
  final int dir;
  final List<Widget> children;

  @override
  State<SlideStack> createState() => _SlideStackState();
}

class _SlideStackState extends State<SlideStack>
    with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
      vsync: this, duration: const Duration(milliseconds: 380), value: 1);
  int _from = -1;
  int _dir = 1;

  @override
  void didUpdateWidget(SlideStack old) {
    super.didUpdateWidget(old);
    if (old.index != widget.index) {
      _from = old.index;
      _dir = widget.dir;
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
    return AnimatedBuilder(
      animation: _c,
      builder: (context, _) {
        final e = Curves.easeOutCubic.transform(_c.value);
        return Stack(
          fit: StackFit.expand,
          children: [
            for (var i = 0; i < widget.children.length; i++)
              Offstage(
                key: ValueKey('slide-$i'),
                offstage: i != widget.index && i != _from,
                child: TickerMode(
                  enabled: i == widget.index,
                  child: FractionalTranslation(
                    translation: Offset(
                      0,
                      i == widget.index
                          ? _dir * (1 - e)
                          : (i == _from ? -_dir * e : 0),
                    ),
                    // Mỗi trang vẽ sẵn thành một lớp riêng: lúc trượt chỉ dịch lớp, không vẽ lại cả trang.
                    child: MotionSnapshot(motions: [_c], child: widget.children[i]),
                  ),
                ),
              ),
          ],
        );
      },
    );
  }
}
