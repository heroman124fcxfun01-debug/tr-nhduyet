import 'package:flutter/material.dart';

/// Hoạt ảnh tải kiểu Lumia (Windows Phone): bốn chấm chạy nối đuôi nhau từ trái
/// sang phải, nhanh dần ở giữa và chậm lại ở hai đầu, rồi lặp lại.
class LumiaDots extends StatefulWidget {
  const LumiaDots({
    super.key,
    this.color = Colors.white,
    this.dot = 7,
    this.width = 170,
    this.count = 4,
  });

  final Color color;
  final double dot;
  final double width;
  final int count;

  @override
  State<LumiaDots> createState() => _LumiaDotsState();
}

class _LumiaDotsState extends State<LumiaDots>
    with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 2600),
  )..repeat();

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    // RepaintBoundary + vẽ theo bộ đếm: chỉ vẽ lại bốn chấm, không kéo cả trang vẽ lại theo mỗi khung hình.
    return RepaintBoundary(
      child: SizedBox(
        width: widget.width,
        height: widget.dot,
        child: CustomPaint(
          painter: _DotsPainter(_c, widget.color, widget.dot, widget.count),
        ),
      ),
    );
  }
}

class _DotsPainter extends CustomPainter {
  _DotsPainter(this.anim, this.color, this.dot, this._count) : super(repaint: anim);

  final Animation<double> anim;
  double get t => anim.value;
  final Color color;
  final double dot;

  final int _count;
  static const double _gap = 0.085;

  @override
  void paint(Canvas canvas, Size size) {
    final total = 1 + (_count - 1) * _gap;
    final v = t * total;
    for (var i = 0; i < _count; i++) {
      final local = v - i * _gap;
      if (local < 0 || local > 1) continue;
      // Chậm ở hai đầu, nhanh ở giữa.
      final x = Curves.easeInOutCubic.transform(local) * (size.width - dot);
      final edge = (local * 10).clamp(0.0, 1.0) * ((1 - local) * 10).clamp(0.0, 1.0);
      canvas.drawCircle(
        Offset(x + dot / 2, size.height / 2),
        dot / 2,
        Paint()..color = color.withValues(alpha: edge),
      );
    }
  }

  @override
  bool shouldRepaint(_DotsPainter old) => old.color != color || old.dot != dot || old._count != _count;
}
