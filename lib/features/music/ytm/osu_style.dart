/// Phong cách của mục YouTube Music: thẻ kính viền vàng như cả app, giữ nét riêng là tam giác mờ ở nền,
/// dải hồng tím xanh, bài đang phát lệch sang phải và vòng cột nhạc quanh bìa.
/// Chỉ là phần trình bày; thanh dock và thanh phát nhỏ ở đáy vẫn theo giao diện chung của app.
library;

import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:phosphor_flutter/phosphor_flutter.dart';

import '../../../core/theme/lux.dart';
import '../../../core/widgets/pane_look.dart';

class Osu {
  static const pink = Color(0xFFFF66AB);
  static const cyan = Color(0xFF55DDEB);
  static const yellow = Color(0xFFFFD36B);
  static const bg = Color(0xFF12111A);
  static const panel = Color(0xE61B1A26);
  static const tile = Color(0xD9262535);

  /// Đang dùng kiểu mới (mặc định; tắt trong bảng "Giao diện YouTube Music").
  static bool get on => PaneLook.music.osu;

  static bool get dark => PaneLook.music.dark;

  static const purple = Color(0xFF8F7CF0);
  static const strip = LinearGradient(colors: [pink, purple, Color(0xFF3FC7E0)]);
}

/// Mặt thẻ: trắng (hoặc đen) viền mực, chỉ vàng, đế thấp. [on] = đen bóng.
Decoration osuCard(double radius, {bool on = false, double depth = 3}) => LuxDecoration(
    black: on,
    dark: Osu.dark,
    radius: radius,
    depth: depth,
    fill: on ? null : (Osu.dark ? const Color(0xF2201F27) : const Color(0xF5FFFFFF)));

/// Dòng bài hát. [on]: đang phát, thẻ đen lệch sang phải kèm vạch xiên nhiều màu.
class OsuSlant extends StatelessWidget {
  const OsuSlant({super.key, required this.child, this.on = false});
  final Widget child;
  final bool on;

  @override
  Widget build(BuildContext context) => Stack(children: [
        AnimatedPadding(
          duration: const Duration(milliseconds: 240),
          curve: Curves.easeOutCubic,
          padding: EdgeInsets.only(left: on ? 18 : 2, right: on ? 2 : 16),
          child: DecoratedBox(decoration: osuCard(18, on: on), child: child),
        ),
        if (on)
          Positioned(
            left: 4,
            top: 6,
            bottom: 8,
            width: 8,
            child: Transform(
              transform: Matrix4.skewX(-0.2),
              alignment: Alignment.center,
              child: const DecoratedBox(
                  decoration: BoxDecoration(gradient: Osu.strip, borderRadius: BorderRadius.all(Radius.circular(3)))),
            ),
          ),
      ]);
}

/// Khung một nhóm bài.
class OsuFrame extends StatelessWidget {
  const OsuFrame({super.key, required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) =>
      Container(decoration: osuCard(14), padding: const EdgeInsets.all(6), child: child);
}

/// Vạch xiên nhiều màu cạnh đầu đề.
class OsuMark extends StatelessWidget {
  const OsuMark({super.key});

  @override
  Widget build(BuildContext context) => Transform(
        transform: Matrix4.skewX(-0.5),
        child: const SizedBox(
          width: 26,
          height: 4,
          child: DecoratedBox(decoration: BoxDecoration(gradient: Osu.strip)),
        ),
      );
}

/// Nhãn nhỏ dạng viên (thời lượng, số lượng).
class OsuChip extends StatelessWidget {
  const OsuChip(this.text, {super.key, this.on = false});
  final String text;
  final bool on;

  @override
  Widget build(BuildContext context) => Text(text,
      style: TextStyle(
          fontSize: 11.5,
          fontWeight: FontWeight.w700,
          color: on || Osu.dark ? const Color(0xFFD8D0C0) : const Color(0xFF5B5961)));
}

/// Nút tròn viền vàng. [solid] / [big] là nút đen bóng; [active] tắt thì mờ đi.
class OsuRound extends StatelessWidget {
  const OsuRound(this.icon,
      {super.key, required this.onTap, this.label, this.size = 40, this.color, this.active = true, this.big = false, this.solid = false, this.lit = false});
  final bool solid;
  final PhosphorDuotoneIconData icon;
  final VoidCallback? onTap;
  final String? label;
  final double size;

  /// Màu biểu tượng khi muốn nhấn (vd tim đã thích, trộn bài đang bật).
  final Color? color;
  final bool active;
  final bool big;
  final bool lit;

  @override
  Widget build(BuildContext context) {
    final black = big || lit;
    final ink = black ? Lux.goldOnBlack : color ?? (Osu.dark ? Colors.white : Lux.ink);
    return Semantics(
      button: true,
      label: label,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: Container(
          width: size,
          height: size,
          decoration: osuCard(size / 2, on: black),
          foregroundDecoration: big
              ? BoxDecoration(shape: BoxShape.circle, border: Border.all(color: Osu.pink, width: 2.4))
              : null,
          child: Center(
              child: PhosphorIcon(icon,
                  size: size * 0.5,
                  color: active ? ink : ink.withValues(alpha: 0.4),
                  duotoneSecondaryOpacity: solid ? 1 : 0.2)),
        ),
      ),
    );
  }
}

/// Đường tua: đã nghe màu hồng, chưa nghe xám nhạt.
SliderThemeData osuSlider(SliderThemeData base) => base.copyWith(
      activeTrackColor: Osu.pink,
      inactiveTrackColor: Osu.dark ? Colors.white24 : Colors.black12,
      thumbColor: Osu.dark ? Lux.goldOnBlack : Lux.ink,
      overlayColor: const Color(0x33FF66AB),
      trackHeight: 6,
      thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 9),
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
    const tones = [Osu.pink, Color(0xFFB877D8), Osu.purple, Color(0xFF3FC7E0), Color(0xFFC6A15B)];
    final paints = [
      for (final c in tones)
        Paint()
          ..color = c
          ..strokeWidth = 3.4
          ..strokeCap = StrokeCap.round
    ];
    for (var i = 0; i < n; i++) {
      final a = i / n * math.pi * 2;
      final k = 0.5 + 0.28 * math.sin(a * 5 + phase * 3) + 0.22 * math.sin(a * 11 - phase * 5);
      final d = Offset(math.cos(a), math.sin(a));
      final from = radius + 8;
      canvas.drawLine(center + d * from, center + d * (from + 3 + k.clamp(0.0, 1.0) * (room - 6)),
          paints[i * tones.length ~/ n]);
    }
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

/// Nền của mục Nhạc: hai vệt màu nhạt và tam giác mờ, vẽ một lần.
class OsuBackdrop extends StatelessWidget {
  const OsuBackdrop({super.key, required this.dark, required this.image});
  final bool dark;

  /// Có ảnh nền phía sau thì chỉ phủ một lớp mỏng để vẫn thấy ảnh.
  final bool image;

  @override
  Widget build(BuildContext context) => IgnorePointer(
      child: RepaintBoundary(child: CustomPaint(size: Size.infinite, painter: _TrianglesPainter(dark, image))));
}

class _TrianglesPainter extends CustomPainter {
  _TrianglesPainter(this.dark, this.image);
  final bool dark;
  final bool image;

  @override
  void paint(Canvas canvas, Size size) {
    final all = Offset.zero & size;
    final base = dark ? const Color(0xFF12111A) : const Color(0xFFF5F1EA);
    canvas.drawRect(all, Paint()..color = base.withValues(alpha: image ? (dark ? 0.82 : 0.6) : 1));
    void glow(Alignment at, Color c) => canvas.drawRect(
        all,
        Paint()
          ..shader = RadialGradient(center: at, radius: 1.1, colors: [c.withValues(alpha: dark ? 0.16 : 0.2), c.withValues(alpha: 0)])
              .createShader(all));
    glow(Alignment.topLeft, Osu.pink);
    glow(Alignment.centerRight, const Color(0xFF3FC7E0));
    final rnd = math.Random(7);
    const tones = [Osu.pink, Color(0xFF3FC7E0), Color(0xFFC6A15B)];
    for (var i = 0; i < 44; i++) {
      final x = rnd.nextDouble() * size.width, y = rnd.nextDouble() * size.height, s = 14 + rnd.nextDouble() * 56;
      canvas.drawPath(
          Path()
            ..moveTo(x, y - s * 0.58)
            ..lineTo(x + s / 2, y + s * 0.29)
            ..lineTo(x - s / 2, y + s * 0.29)
            ..close(),
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = 1.4
            ..color = tones[rnd.nextInt(3)].withValues(alpha: 0.12 + rnd.nextDouble() * 0.18));
    }
  }

  @override
  bool shouldRepaint(_TrianglesPainter o) => o.dark != dark || o.image != image;
}

/// Chữ trong mục Nhạc nhỏ hơn phần còn lại của app một bậc.
class MusicText extends StatelessWidget {
  const MusicText({super.key, required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final mq = MediaQuery.of(context);
    return MediaQuery(
        data: mq.copyWith(textScaler: TextScaler.linear(mq.textScaler.scale(1.0) * 0.88)), child: child);
  }
}
