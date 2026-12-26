import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:phosphor_flutter/phosphor_flutter.dart';

/// Đĩa nhạc xoay (khi đang phát) dùng làm nút thu gọn của trình phát nổi.
class MiniDisc extends StatefulWidget {
  const MiniDisc({super.key, required this.playing});

  final bool playing;

  @override
  State<MiniDisc> createState() => _MiniDiscState();
}

class _MiniDiscState extends State<MiniDisc> with SingleTickerProviderStateMixin {
  late final AnimationController _c =
      AnimationController(vsync: this, duration: const Duration(seconds: 4));

  @override
  void initState() {
    super.initState();
    if (widget.playing) _c.repeat();
  }

  @override
  void didUpdateWidget(MiniDisc old) {
    super.didUpdateWidget(old);
    if (widget.playing && !_c.isAnimating) {
      _c.repeat();
    } else if (!widget.playing && _c.isAnimating) {
      _c.stop();
    }
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    // Đĩa quay liên tục: tách lớp để không kéo phần xung quanh vẽ lại theo.
    return RepaintBoundary(
        child: Container(
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: const Color(0xFF111111),
        border: Border.all(color: Colors.white38, width: 1.5),
        boxShadow: const [BoxShadow(color: Colors.black54, blurRadius: 8)],
      ),
      child: AnimatedBuilder(
        animation: _c,
        builder: (context, child) =>
            Transform.rotate(angle: _c.value * 2 * math.pi, child: child),
        child: Stack(
          alignment: Alignment.center,
          children: [
            const PhosphorIcon(PhosphorIconsDuotone.vinylRecord, color: Colors.white70, size: 40),
            Container(
              width: 10,
              height: 10,
              decoration: const BoxDecoration(
                  color: Color(0xFF3D8BFF), shape: BoxShape.circle),
            ),
          ],
        ),
      ),
    ));
  }
}

/// Nút tròn mờ dùng chung cho thanh điều khiển video (Macro dùng làm nút thêm).
class VideoRoundButton extends StatelessWidget {
  const VideoRoundButton(
      {super.key, required this.icon, required this.onTap, this.size = 22, this.pad = 8});

  final PhosphorDuotoneIconData icon;
  final VoidCallback onTap;
  final double size;
  final double pad;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: Container(
        padding: EdgeInsets.all(pad),
        decoration: const BoxDecoration(color: Colors.black45, shape: BoxShape.circle),
        child: PhosphorIcon(icon, color: Colors.white, size: size),
      ),
    );
  }
}
