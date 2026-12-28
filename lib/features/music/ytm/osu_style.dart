/// Phong cách "osu!" của mục YouTube Music: nền tối, viền neon hồng / xanh, thẻ cắt vát, vòng nhạc quanh bìa.
/// Chỉ là phần trình bày; thanh dock và thanh phát nhỏ ở đáy vẫn theo giao diện chung của app.
library;

import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:phosphor_flutter/phosphor_flutter.dart';

import '../../../core/widgets/pane_look.dart';

class Osu {
  static const pink = Color(0xFFFF66AB);
  static const cyan = Color(0xFF55DDEB);
  static const yellow = Color(0xFFFFD36B);
  static const bg = Color(0xFF12111A);
  static const panel = Color(0xE61B1A26);
  static const tile = Color(0xD9262535);

  /// Đang dùng phong cách osu! (mặc định; tắt trong bảng "Giao diện YouTube Music").
  static bool get on => PaneLook.music.osu;
}

/// Hình vát: cạnh phải nghiêng [skew] điểm, góc bo nhẹ.
Path slantPath(Size s, {double skew = 8, double r = 12, bool left = false}) {
  final l = left ? skew : 0.0;
  return Path()
    ..moveTo(l + r, 0)
    ..lineTo(s.width - r, 0)
    ..quadraticBezierTo(s.width, 0, s.width - skew * 0.15, r)
    ..lineTo(s.width - skew, s.height - r)
    ..quadraticBezierTo(s.width - skew - 1, s.height, s.width - skew - r, s.height)
    ..lineTo(r, s.height)
    ..quadraticBezierTo(0, s.height, left ? skew * 0.15 : 0, s.height - r)
    ..lineTo(l, r)
    ..quadraticBezierTo(l, 0, l + r, 0)
    ..close();
}

class _SlantPainter extends CustomPainter {
  const _SlantPainter(this.fill, this.edge, this.skew, this.left);
  final Color fill;
  final Color edge;
  final double skew;
  final bool left;

  @override
  void paint(Canvas canvas, Size size) {
    final path = slantPath(size, skew: skew, left: left);
    canvas.drawPath(path, Paint()..color = fill);
    canvas.drawPath(
        path,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.3
          ..shader = LinearGradient(colors: [Colors.white24, edge.withValues(alpha: 0.85)])
              .createShader(Offset.zero & size));
  }

  @override
  bool shouldRepaint(_SlantPainter o) => o.fill != fill || o.edge != edge || o.skew != skew || o.left != left;
}

/// Thẻ cắt vát có viền phát sáng nhẹ.
class OsuSlant extends StatelessWidget {
  const OsuSlant({super.key, required this.child, this.edge = Osu.cyan, this.fill = Osu.tile, this.skew = 8, this.left = false});
  final Widget child;
  final Color edge;
  final Color fill;
  final double skew;
  final bool left;

  @override
  Widget build(BuildContext context) => CustomPaint(painter: _SlantPainter(fill, edge, skew, left), child: child);
}

/// Khung lớn của một nhóm bài: viền xám, hai góc nhấn hồng / xanh.
class _FramePainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    const c = 16.0;
    final w = size.width, h = size.height;
    final path = Path()
      ..moveTo(c, 0)
      ..lineTo(w - 10, 0)
      ..quadraticBezierTo(w, 0, w, 10)
      ..lineTo(w, h - c)
      ..lineTo(w - c, h)
      ..lineTo(10, h)
      ..quadraticBezierTo(0, h, 0, h - 10)
      ..lineTo(0, c)
      ..close();
    canvas.drawPath(path, Paint()..color = Osu.panel);
    Paint stroke(Color color, double width) => Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = width
      ..strokeCap = StrokeCap.round
      ..color = color;
    canvas.drawPath(path, stroke(Colors.white12, 1.2));
    canvas.drawPath(
        Path()
          ..moveTo(0, c + 34)
          ..lineTo(0, c)
          ..lineTo(c, 0)
          ..lineTo(c + 46, 0),
        stroke(Osu.pink, 2.2));
    canvas.drawPath(
        Path()
          ..moveTo(w, h - c - 34)
          ..lineTo(w, h - c)
          ..lineTo(w - c, h)
          ..lineTo(w - c - 46, h),
        stroke(Osu.pink, 2.2));
    canvas.drawLine(Offset(c + 56, 0), Offset(c + 82, 0), stroke(Osu.cyan, 2.2));
    canvas.drawLine(Offset(w - c - 82, h), Offset(w - c - 56, h), stroke(Osu.cyan, 2.2));
  }

  @override
  bool shouldRepaint(_FramePainter o) => false;
}

class OsuFrame extends StatelessWidget {
  const OsuFrame({super.key, required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) => CustomPaint(
      painter: _FramePainter(), child: Padding(padding: const EdgeInsets.all(8), child: child));
}

/// Vệt bình hành hồng cạnh đầu đề.
class OsuMark extends StatelessWidget {
  const OsuMark({super.key});

  @override
  Widget build(BuildContext context) => Transform(
        transform: Matrix4.skewX(-0.45),
        child: const Row(mainAxisSize: MainAxisSize.min, children: [
          SizedBox(width: 13, height: 12, child: ColoredBox(color: Osu.pink)),
          SizedBox(width: 2),
          SizedBox(width: 4, height: 12, child: ColoredBox(color: Color(0x80FF66AB))),
        ]),
      );
}

/// Nhãn nhỏ dạng viên (thời lượng, số lượng).
class OsuChip extends StatelessWidget {
  const OsuChip(this.text, {super.key, this.color = Osu.yellow});
  final String text;
  final Color color;

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2.5),
        decoration: BoxDecoration(color: Colors.black38, borderRadius: BorderRadius.circular(99)),
        child: Text(text, style: TextStyle(fontSize: 11, fontWeight: FontWeight.w800, color: color)),
      );
}

/// Nút tròn viền neon.
class OsuRound extends StatelessWidget {
  const OsuRound(this.icon,
      {super.key, required this.onTap, this.label, this.size = 40, this.color = Osu.cyan, this.active = true, this.big = false, this.solid = false});
  final bool solid;
  final PhosphorDuotoneIconData icon;
  final VoidCallback? onTap;
  final String? label;
  final double size;
  final Color color;
  final bool active;
  final bool big;

  @override
  Widget build(BuildContext context) {
    final c = active ? color : Colors.white38;
    return Semantics(
      button: true,
      label: label,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: Container(
          width: size,
          height: size,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: const Color(0xCC1B1A26),
            border: Border.all(color: c, width: big ? 3 : 1.6),
            boxShadow: active ? [BoxShadow(color: c.withValues(alpha: 0.45), blurRadius: big ? 18 : 9)] : null,
          ),
          child: Center(child: PhosphorIcon(icon,
                  size: size * 0.42, color: big ? color : Colors.white, duotoneSecondaryOpacity: solid ? 1 : 0.2)),
        ),
      ),
    );
  }
}

/// Đường tua: đã nghe màu hồng, chưa nghe màu xanh.
SliderThemeData osuSlider(SliderThemeData base) => base.copyWith(
      activeTrackColor: Osu.pink,
      inactiveTrackColor: Osu.cyan,
      thumbColor: Osu.pink,
      overlayColor: const Color(0x33FF66AB),
      trackHeight: 3.5,
      thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 8),
    );

/// Ảnh bìa tròn với vòng cột nhạc. Cột chạy theo nhịp trang trí khi đang phát (không đo từ âm thanh thật).
class OsuDisc extends StatefulWidget {
  const OsuDisc({super.key, required this.size, required this.playing, required this.child});
  final double size;
  final bool playing;

  /// Ảnh bìa đã đúng cỡ [size] * 0.72.
  final Widget child;

  @override
  State<OsuDisc> createState() => _OsuDiscState();
}

class _OsuDiscState extends State<OsuDisc> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(vsync: this, duration: const Duration(seconds: 4));

  @override
  void initState() {
    super.initState();
    if (widget.playing) _c.repeat();
  }

  @override
  void didUpdateWidget(OsuDisc old) {
    super.didUpdateWidget(old);
    if (widget.playing == _c.isAnimating) return;
    widget.playing ? _c.repeat() : _c.stop();
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final inner = widget.size * 0.72;
    return SizedBox(
      width: widget.size,
      height: widget.size,
      child: Stack(alignment: Alignment.center, children: [
        Positioned.fill(child: RepaintBoundary(child: CustomPaint(painter: _BarsPainter(_c, inner / 2)))),
        Container(
          width: inner + 6,
          height: inner + 6,
          padding: const EdgeInsets.all(3),
          decoration: const BoxDecoration(shape: BoxShape.circle, color: Colors.white),
          child: ClipOval(child: widget.child),
        ),
      ]),
    );
  }
}

class _BarsPainter extends CustomPainter {
  _BarsPainter(this.t, this.radius) : super(repaint: t);
  final Animation<double> t;
  final double radius;

  @override
  void paint(Canvas canvas, Size size) {
    final center = size.center(Offset.zero);
    final room = size.width / 2 - radius - 6;
    const n = 96;
    final phase = t.value * math.pi * 2;
    final pink = Paint()
      ..color = Osu.pink
      ..strokeWidth = 3
      ..strokeCap = StrokeCap.round;
    final cyan = Paint()
      ..color = Osu.cyan
      ..strokeWidth = 3
      ..strokeCap = StrokeCap.round;
    for (var i = 0; i < n; i++) {
      final a = i / n * math.pi * 2;
      final k = 0.5 + 0.28 * math.sin(a * 5 + phase * 3) + 0.22 * math.sin(a * 11 - phase * 5);
      final d = Offset(math.cos(a), math.sin(a));
      final from = radius + 8;
      canvas.drawLine(center + d * from, center + d * (from + 3 + k.clamp(0.0, 1.0) * (room - 6)),
          (i ~/ 12).isEven ? pink : cyan);
    }
    canvas.drawCircle(
        center,
        size.width / 2 - 1,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1
          ..color = const Color(0x40FF66AB));
  }

  @override
  bool shouldRepaint(_BarsPainter old) => old.radius != radius;
}

/// Chữ và biểu tượng mặc định theo giao diện của mục (Theme lồng bên trong không tự đổi phần này).
class OsuText extends StatelessWidget {
  const OsuText({super.key, required this.theme, required this.child});
  final ThemeData theme;
  final Widget child;

  @override
  Widget build(BuildContext context) => DefaultTextStyle(
      style: theme.textTheme.bodyMedium!, child: IconTheme(data: theme.iconTheme, child: child));
}
