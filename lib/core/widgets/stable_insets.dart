import 'package:flutter/material.dart';

/// Giữ nguyên lề của thanh trạng thái / thanh điều hướng trong lúc mục Music ẩn rồi hiện lại chúng,
/// để dock và các trang không bị đẩy lên đẩy xuống giữa hiệu ứng chuyển mục.
class StableInsets extends StatefulWidget {
  const StableInsets({super.key, required this.child});

  final Widget child;

  static final ValueNotifier<bool> hold = ValueNotifier(false);

  @override
  State<StableInsets> createState() => _StableInsetsState();
}

class _StableInsetsState extends State<StableInsets> {
  EdgeInsets _pad = EdgeInsets.zero, _view = EdgeInsets.zero;
  Orientation? _orient;

  @override
  Widget build(BuildContext context) {
    final mq = MediaQuery.of(context);
    return ValueListenableBuilder<bool>(
      valueListenable: StableInsets.hold,
      child: widget.child,
      builder: (context, hold, child) {
        if (!hold) {
          _pad = mq.padding;
          _view = mq.viewPadding;
          _orient = mq.orientation;
        }
        final keep = hold && _orient == mq.orientation;
        return MediaQuery(
          data: keep ? mq.copyWith(padding: _pad, viewPadding: _view) : mq,
          child: child!,
        );
      },
    );
  }
}
