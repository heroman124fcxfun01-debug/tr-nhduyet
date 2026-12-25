import 'package:flutter/widgets.dart';

/// Trong lúc [motions] đang chạy: chụp [child] thành một tấm ảnh rồi chỉ dịch/phóng/mờ tấm ảnh đó,
/// không vẽ lại kính, bóng, chữ ở mỗi khung hình. Đứng yên thì vẽ bình thường. Trang có WebView
/// thì tự vẽ như cũ (chế độ permissive).
class MotionSnapshot extends StatefulWidget {
  const MotionSnapshot({super.key, required this.motions, required this.child});
  final List<Animation<double>> motions;
  final Widget child;

  @override
  State<MotionSnapshot> createState() => _MotionSnapshotState();
}

class _MotionSnapshotState extends State<MotionSnapshot> {
  final SnapshotController _snap = SnapshotController();

  void _update([AnimationStatus? _]) => _snap.allowSnapshotting = widget.motions.any((a) =>
      a.status == AnimationStatus.forward || a.status == AnimationStatus.reverse);

  void _listen(List<Animation<double>> list, bool on) {
    for (final a in list) {
      on ? a.addStatusListener(_update) : a.removeStatusListener(_update);
    }
  }

  @override
  void initState() {
    super.initState();
    _listen(widget.motions, true);
    _update();
  }

  @override
  void didUpdateWidget(MotionSnapshot old) {
    super.didUpdateWidget(old);
    _listen(old.motions, false);
    _listen(widget.motions, true);
  }

  @override
  void dispose() {
    _listen(widget.motions, false);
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
