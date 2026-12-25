import 'package:flutter/widgets.dart';

/// Lúc màn đang trượt ra (đóng lại): chụp nó thành một ảnh rồi chỉ di chuyển ảnh đó, không vẽ lại
/// từng thẻ kính, chữ, thanh kéo ở mỗi khung hình. Lúc mở và lúc dùng vẫn vẽ bình thường.
class SnapshotLeaving extends StatefulWidget {
  const SnapshotLeaving({super.key, required this.child});
  final Widget child;

  @override
  State<SnapshotLeaving> createState() => _SnapshotLeavingState();
}

class _SnapshotLeavingState extends State<SnapshotLeaving> {
  final SnapshotController _snap = SnapshotController();
  Animation<double>? _anim;

  void _status(AnimationStatus s) => _snap.allowSnapshotting = s == AnimationStatus.reverse;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final a = ModalRoute.of(context)?.animation;
    if (a == _anim) return;
    _anim?.removeStatusListener(_status);
    _anim = a;
    _anim?.addStatusListener(_status);
  }

  @override
  void dispose() {
    _anim?.removeStatusListener(_status);
    _snap.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => SnapshotWidget(
        controller: _snap,
        mode: SnapshotMode.permissive,
        child: widget.child,
      );
}
