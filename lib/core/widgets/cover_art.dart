import 'dart:io';
import 'dart:ui' show ImageFilter;

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:path_provider/path_provider.dart';
import 'package:phosphor_flutter/phosphor_flutter.dart';

import '../theme/lux.dart';

/// Mẫu ảnh bìa vẽ sẵn trong app (không kèm tệp ảnh, không nặng thêm APK).
/// Mã lưu: 't:<n>' = mẫu màu riêng (không dùng ảnh gốc), 'o:<n>' = kiểu dựng từ ảnh gốc,
/// 'c:<n>' = ghép từ nhiều ảnh trong bộ.

// Ảnh bìa vẽ sẵn giữ nguyên hình như trước (không đổi sang bộ icon mới).
const List<IconData> _icons = [
  Icons.music_note_rounded,
  Icons.headphones_rounded,
  Icons.favorite_rounded,
  Icons.local_fire_department_rounded,
  Icons.nightlight_round,
  Icons.wb_sunny_rounded,
  Icons.spa_rounded,
  Icons.local_cafe_rounded,
  Icons.water_drop_rounded,
  Icons.bolt_rounded,
  Icons.star_rounded,
  Icons.pets_rounded,
  Icons.movie_rounded,
  Icons.sports_esports_rounded,
  Icons.menu_book_rounded,
];

const List<(int, int)> _grads = [
  (0xFFFF5F6D, 0xFFFFC371), (0xFF2193B0, 0xFF6DD5ED), (0xFF8E2DE2, 0xFF4A00E0), (0xFF11998E, 0xFF38EF7D),
  (0xFFEE0979, 0xFFFF6A00), (0xFF0F2027, 0xFF2C5364), (0xFFF857A6, 0xFFFF5858), (0xFF56AB2F, 0xFFA8E063),
  (0xFF4776E6, 0xFF8E54E9), (0xFF232526, 0xFF6B6F75), (0xFFFFB75E, 0xFFED8F03), (0xFF614385, 0xFF516395),
  (0xFF00C6FF, 0xFF0072FF), (0xFFDA4453, 0xFF89216B), (0xFF134E5E, 0xFF71B280), (0xFFFF9A9E, 0xFFFAD0C4),
  (0xFF141E30, 0xFF243B55), (0xFFF7971E, 0xFFFFD200), (0xFF5F2C82, 0xFF49A09D), (0xFFCB356B, 0xFFBD3F32),
  (0xFF1D976C, 0xFF93F9B9), (0xFF373B44, 0xFF4286F4), (0xFFB24592, 0xFFF15F79), (0xFF3E5151, 0xFFDECBA4),
  (0xFF000428, 0xFF004E92), (0xFFE65C00, 0xFFF9D423), (0xFF7F00FF, 0xFFE100FF), (0xFF16222A, 0xFF3A6073),
  (0xFFFC466B, 0xFF3F5EFB), (0xFF0BA360, 0xFF3CBA92),
];

const List<Color> _tints = [
  Color(0xFFFF3D71), Color(0xFF2979FF), Color(0xFF8E24AA), Color(0xFF00BFA5),
  Color(0xFFFF9100), Color(0xFF000000),
];

/// Số kiểu dựng từ ảnh gốc: 0-5 dải màu đáy, 6-9 nhuộm màu, 10 đĩa than, 11 khung ảnh, còn lại xem
/// [CoverTemplate._styled]. Chỉ thêm vào cuối vì số đã được lưu trong máy người dùng.
const int _kOverlays = 34;

/// Số kiểu ghép nhiều ảnh.
const int _kCollages = 8;

const List<double> _gray = [
  0.2126, 0.7152, 0.0722, 0, 0, //
  0.2126, 0.7152, 0.0722, 0, 0,
  0.2126, 0.7152, 0.0722, 0, 0,
  0, 0, 0, 1, 0,
];

const List<double> _sepia = [
  0.393, 0.769, 0.189, 0, 0, //
  0.349, 0.686, 0.168, 0, 0,
  0.272, 0.534, 0.131, 0, 0,
  0, 0, 0, 1, 0,
];

// Đậm màu: độ bão hòa 1,6.
const List<double> _vivid = [
  1.472, -0.429, -0.043, 0, 0, //
  -0.128, 1.171, -0.043, 0, 0,
  -0.128, -0.429, 1.557, 0, 0,
  0, 0, 0, 1, 0,
];

/// Hai tông: chỗ tối thành [dark], chỗ sáng thành [light].
List<double> _duo(Color dark, Color light) => [
      for (final (a, b) in [(dark.r, light.r), (dark.g, light.g), (dark.b, light.b)]) ...[
        0.2126 * (b - a), 0.7152 * (b - a), 0.0722 * (b - a), 0, 255 * a, //
      ],
      0, 0, 0, 1, 0,
    ];

class CoverTemplate extends StatelessWidget {
  const CoverTemplate(this.code, {super.key, this.original, this.images = const []});
  final String code;
  final Widget? original;

  /// Ảnh của các mục trong bộ, cho kiểu ghép 'c:<n>'.
  final List<Widget> images;

  static bool isTemplate(String c) => c.startsWith('t:') || c.startsWith('o:') || c.startsWith('c:');

  /// Số mẫu màu riêng ('t:0' … ), kiểu dựng từ ảnh gốc ('o:…') và kiểu ghép ('c:…').
  static int get plainCount => _grads.length;
  static int get overlayCount => _kOverlays;
  static int get collageCount => _kCollages;

  @override
  Widget build(BuildContext context) {
    final n = int.tryParse(code.substring(2)) ?? 0;
    return LayoutBuilder(builder: (context, box) {
      final s = box.biggest.shortestSide.isFinite ? box.biggest.shortestSide : 100.0;
      if (code.startsWith('t:')) return _gradient(n, s);
      final base = original ?? (images.isEmpty ? _gradient(0, s) : images.first);
      final art = code.startsWith('c:')
          ? _collage(n % _kCollages, s, images.isEmpty ? [base] : images)
          : _overlay(n, s, base);
      return ClipRect(child: art);
    });
  }

  /// Kiểu 12 trở đi: đều dựng từ chính ảnh gốc.
  Widget _styled(int k, double s, Widget base) {
    Widget matrix(List<double> m) => ColorFiltered(colorFilter: ColorFilter.matrix(m), child: base);
    Widget over(List<Widget> top, {double dim = 0.35}) =>
        Stack(fit: StackFit.expand, children: [_blurred(base, s, dim), ...top]);
    switch (k) {
      case 12: // nền nhòe, ảnh ngang nguyên vẹn ở giữa
        return over([_placed(_print(base, s), 16 / 9, width: 0.92)]);
      case 13: // nền nhòe, ảnh vuông
        return over([_placed(_print(base, s), 1, width: 0.82)]);
      case 14: // ảnh tròn
        return over([
          _placed(
              DecoratedBox(
                decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    border: Border.all(color: Colors.white, width: s * 0.025),
                    boxShadow: [BoxShadow(color: Colors.black54, blurRadius: s * 0.1)]),
                child: Padding(padding: EdgeInsets.all(s * 0.025), child: ClipOval(child: SizedBox.expand(child: base))),
              ),
              1,
              width: 0.84)
        ]);
      case 15: // tấm ảnh dán nghiêng
        return over([_placed(_print(base, s, border: Colors.white, radius: 0.02), 4 / 5, width: 0.76, angle: -0.09)]);
      case 16:
        return matrix(_gray);
      case 17:
        return matrix(_sepia);
      case 18:
        return matrix(_vivid);
      case 19:
        return matrix(_duo(const Color(0xFF14110A), const Color(0xFFF2D27A)));
      case 20:
        return matrix(_duo(const Color(0xFF1B1464), const Color(0xFFFF8FB1)));
      case 21: // tối bốn góc
        return Stack(fit: StackFit.expand, children: [
          base,
          const DecoratedBox(
            decoration: BoxDecoration(
                gradient: RadialGradient(radius: 0.95, colors: [Colors.transparent, Color(0xE6000000)], stops: [0.45, 1])),
          ),
        ]);
      case 22: // viền vàng
        return Stack(fit: StackFit.expand, children: [
          base,
          Padding(
            padding: EdgeInsets.all(s * 0.05),
            child: DecoratedBox(
                decoration: BoxDecoration(
                    border: Border.all(color: Lux.thread, width: s * 0.018),
                    borderRadius: BorderRadius.circular(s * 0.04))),
          ),
        ]);
      case 23: // khung triển lãm
        return ColoredBox(
          color: const Color(0xFF15151A),
          child: Padding(
            padding: EdgeInsets.all(s * 0.09),
            child: _print(base, s, border: const Color(0xFFF7F3EA), radius: 0.01),
          ),
        );
      case 24: // phim nhựa
        Widget holes() => Container(
              height: s * 0.14,
              color: const Color(0xFF101012),
              child: Row(mainAxisAlignment: MainAxisAlignment.spaceEvenly, children: [
                for (var i = 0; i < 5; i++)
                  Container(
                      width: s * 0.09,
                      height: s * 0.065,
                      decoration:
                          BoxDecoration(color: Colors.white70, borderRadius: BorderRadius.circular(s * 0.015))),
              ]),
            );
        return Column(children: [holes(), Expanded(child: SizedBox.expand(child: base)), holes()]);
      case 25: // xếp chồng ba tấm
        return over([
          for (final angle in const [-0.16, 0.12, 0.0])
            _placed(_print(base, s, border: Colors.white), 3 / 4, width: 0.72, angle: angle),
        ], dim: 0.45);
      case 26: // bốn ô bốn màu
        return _mosaic([
          for (final c in const [Color(0xFFFF5C8A), Color(0xFFFFD166), Color(0xFF4CC9F0), Color(0xFF80ED99)])
            ColorFiltered(colorFilter: ColorFilter.mode(c, BlendMode.multiply), child: base),
        ], 2, s * 0.02);
      case 27: // ba dải: gốc ở giữa, hai đầu đen trắng
        return _mosaic([matrix(_gray), base, matrix(_gray)], 1, s * 0.02);
      case 28: // cắt chéo màu
        return Stack(fit: StackFit.expand, children: [
          base,
          ClipPath(clipper: const _Shape(2), child: ColoredBox(color: Lux.thread.withValues(alpha: 0.78))),
        ]);
      case 29: // bìa sách
        return Stack(fit: StackFit.expand, children: [
          base,
          const DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(colors: [
                Color(0x99000000),
                Color(0x22000000),
                Color(0x66FFFFFF),
                Color(0x33000000),
                Colors.transparent,
              ], stops: [0, 0.06, 0.085, 0.11, 0.16]),
            ),
          ),
        ]);
      case 30: // lục giác
        return over([ClipPath(clipper: const _Shape(0), child: base)], dim: 0.55);
      case 31: // trái tim
        return Stack(fit: StackFit.expand, children: [
          const DecoratedBox(
              decoration: BoxDecoration(
                  gradient: LinearGradient(
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                      colors: [Color(0xFFFF9A9E), Color(0xFFCB356B)]))),
          ClipPath(clipper: const _Shape(1), child: base),
        ]);
      case 32: // viền neon
        return ColoredBox(
          color: const Color(0xFF0C0C14),
          child: Padding(
            padding: EdgeInsets.all(s * 0.08),
            child: DecoratedBox(
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(s * 0.08),
                boxShadow: [
                  BoxShadow(color: const Color(0xFF00E5FF), blurRadius: s * 0.1, spreadRadius: s * 0.012),
                ],
              ),
              child: ClipRRect(
                  borderRadius: BorderRadius.circular(s * 0.08), child: SizedBox.expand(child: base)),
            ),
          ),
        );
      default: // soi bóng nước
        return Column(children: [
          Expanded(flex: 3, child: SizedBox.expand(child: base)),
          Expanded(
            flex: 2,
            child: Stack(fit: StackFit.expand, children: [
              Transform.flip(flipY: true, child: base),
              const DecoratedBox(
                  decoration: BoxDecoration(
                      gradient: LinearGradient(
                          begin: Alignment.topCenter,
                          end: Alignment.bottomCenter,
                          colors: [Color(0x66000000), Color(0xF2000000)]))),
            ]),
          ),
        ]);
    }
  }

  /// Ghép nhiều ảnh trong bộ (ít ảnh thì quay vòng).
  Widget _collage(int k, double s, List<Widget> pics) {
    Widget p(int i) => pics[i % pics.length];
    final gap = s * 0.018;
    switch (k) {
      case 0:
        return _mosaic([for (var i = 0; i < 4; i++) p(i)], 2, gap);
      case 1:
        return _mosaic([for (var i = 0; i < 3; i++) p(i)], 1, gap);
      case 2:
        return _mosaic([for (var i = 0; i < 6; i++) p(i)], 2, gap);
      case 3: // một lớn trên, hai nhỏ dưới
        return ColoredBox(
          color: Colors.black,
          child: Column(children: [
            Expanded(flex: 3, child: SizedBox.expand(child: ClipRect(child: p(0)))),
            SizedBox(height: gap),
            Expanded(flex: 2, child: _mosaic([p(1), p(2)], 2, gap)),
          ]),
        );
      case 4: // ba lát chéo
        return Stack(fit: StackFit.expand, children: [
          for (var i = 0; i < 3; i++) ClipPath(clipper: _Shape(3, i), child: p(i)),
        ]);
      case 5: // xòe bài
        return Stack(fit: StackFit.expand, children: [
          _blurred(p(0), s, 0.45),
          _placed(_print(p(1), s, border: Colors.white), 2 / 3, width: 0.56, angle: -0.24, shift: const Offset(-0.34, 0.05)),
          _placed(_print(p(2), s, border: Colors.white), 2 / 3, width: 0.56, angle: 0.24, shift: const Offset(0.34, 0.05)),
          _placed(_print(p(0), s, border: Colors.white), 2 / 3, width: 0.6),
        ]);
      case 6: // ba ảnh ngang nguyên vẹn trên nền nhòe
        return Stack(fit: StackFit.expand, children: [
          _blurred(p(0), s, 0.5),
          Padding(
            padding: EdgeInsets.symmetric(vertical: s * 0.04),
            child: Column(children: [
              for (var i = 0; i < 3; i++) Expanded(child: _placed(_print(p(i), s), 16 / 9, width: 0.88)),
            ]),
          ),
        ]);
      default: // bốn cột dọc
        return _mosaic([for (var i = 0; i < 4; i++) p(i)], 4, gap);
    }
  }

  Widget _gradient(int n, double s) {
    final g = _grads[n % _grads.length];
    // Ba kiểu hướng màu cho đỡ giống nhau.
    final (a, b) = switch (n % 3) {
      0 => (Alignment.topLeft, Alignment.bottomRight),
      1 => (Alignment.topCenter, Alignment.bottomCenter),
      _ => (Alignment.bottomLeft, Alignment.topRight),
    };
    return DecoratedBox(
      decoration: BoxDecoration(
          gradient: LinearGradient(begin: a, end: b, colors: [Color(g.$1), Color(g.$2)])),
      child: Center(
          child: Icon(_icons[n % _icons.length], size: s * 0.46, color: Colors.white.withValues(alpha: 0.92))),
    );
  }

  Widget _overlay(int n, double s, Widget base) {
    final k = n % _kOverlays;
    if (k >= 12) return _styled(k, s, base);
    if (k < 6) {
      final c = _tints[k];
      return Stack(fit: StackFit.expand, children: [
        base,
        DecoratedBox(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [c.withValues(alpha: 0.05), c.withValues(alpha: 0.82)],
            ),
          ),
        ),
      ]);
    }
    if (k < 10) {
      final c = _tints[k - 6];
      return ColorFiltered(colorFilter: ColorFilter.mode(c, BlendMode.color), child: base);
    }
    if (k == 10) {
      // Đĩa than: ảnh gốc nằm giữa đĩa đen.
      return ColoredBox(
        color: const Color(0xFF1B1B1F),
        child: Center(
          child: Container(
            width: s * 0.9,
            height: s * 0.9,
            decoration: const BoxDecoration(shape: BoxShape.circle, color: Colors.black),
            padding: EdgeInsets.all(s * 0.17),
            child: ClipOval(child: base),
          ),
        ),
      );
    }
    // Khung ảnh lấy liền.
    return ColoredBox(
      color: const Color(0xFFF5F1E8),
      child: Padding(
        padding: EdgeInsets.fromLTRB(s * 0.07, s * 0.07, s * 0.07, s * 0.18),
        child: SizedBox.expand(child: base),
      ),
    );
  }
}

/// Ảnh gốc làm nền: làm nhòe và tối đi.
Widget _blurred(Widget base, double s, [double dim = 0.35]) => Stack(fit: StackFit.expand, children: [
      ClipRect(
        child: ImageFiltered(
          imageFilter: ImageFilter.blur(sigmaX: s * 0.07, sigmaY: s * 0.07, tileMode: TileMode.clamp),
          child: base,
        ),
      ),
      ColoredBox(color: Colors.black.withValues(alpha: dim)),
    ]);

/// Một tấm ảnh bo góc có bóng đổ, viền [border] nếu muốn.
Widget _print(Widget child, double s, {Color? border, double radius = 0.05}) => Container(
      padding: EdgeInsets.all(border == null ? 0 : s * 0.025),
      decoration: BoxDecoration(
        color: border,
        borderRadius: BorderRadius.circular(s * radius),
        boxShadow: [BoxShadow(color: Colors.black54, blurRadius: s * 0.08, offset: Offset(0, s * 0.03))],
      ),
      child: ClipRRect(
          borderRadius: BorderRadius.circular(s * radius), child: SizedBox.expand(child: child)),
    );

/// Tấm ảnh tỉ lệ [ratio] rộng [width] phần khung, đặt giữa, có thể xoay và xê dịch.
Widget _placed(Widget child, double ratio, {double width = 0.88, double angle = 0, Offset shift = Offset.zero}) =>
    Center(
      child: FractionalTranslation(
        translation: shift,
        child: Transform.rotate(
          angle: angle,
          child: FractionallySizedBox(widthFactor: width, child: AspectRatio(aspectRatio: ratio, child: child)),
        ),
      ),
    );

/// Lưới [cols] cột kín khung, kẽ đen rộng [gap].
Widget _mosaic(List<Widget> cells, int cols, double gap) => ColoredBox(
      color: Colors.black,
      child: Column(children: [
        for (var r = 0; r < cells.length ~/ cols; r++) ...[
          if (r > 0) SizedBox(height: gap),
          Expanded(
            child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              for (var c = 0; c < cols; c++) ...[
                if (c > 0) SizedBox(width: gap),
                Expanded(child: ClipRect(child: cells[r * cols + c])),
              ],
            ]),
          ),
        ],
      ]),
    );

class _Shape extends CustomClipper<Path> {
  const _Shape(this.kind, [this.part = 0]);

  /// 0 lục giác, 1 trái tim, 2 nửa chéo, 3 lát chéo thứ [part] trong ba lát.
  final int kind;
  final int part;

  @override
  Path getClip(Size z) {
    final w = z.width, h = z.height;
    switch (kind) {
      case 0:
        final r = z.shortestSide * 0.47, cx = w / 2, cy = h / 2;
        return Path()
          ..addPolygon([
            Offset(cx, cy - r * 1.08),
            Offset(cx + r * 0.94, cy - r * 0.54),
            Offset(cx + r * 0.94, cy + r * 0.54),
            Offset(cx, cy + r * 1.08),
            Offset(cx - r * 0.94, cy + r * 0.54),
            Offset(cx - r * 0.94, cy - r * 0.54),
          ], true);
      case 1:
        final d = z.shortestSide * 0.92;
        final x = (w - d) / 2, y = (h - d) / 2;
        Offset p(double a, double b) => Offset(x + a * d, y + b * d);
        final path = Path()..moveTo(p(0.5, 0.28).dx, p(0.5, 0.28).dy);
        void curve(Offset a, Offset b, Offset c) => path.cubicTo(a.dx, a.dy, b.dx, b.dy, c.dx, c.dy);
        curve(p(0.62, 0.02), p(1.02, 0.05), p(1.0, 0.36));
        curve(p(0.99, 0.62), p(0.68, 0.80), p(0.5, 0.97));
        curve(p(0.32, 0.80), p(0.01, 0.62), p(0.0, 0.36));
        curve(p(-0.02, 0.05), p(0.38, 0.02), p(0.5, 0.28));
        return path..close();
      case 2:
        return Path()..addPolygon([Offset(w, h * 0.3), Offset(w, h), Offset(0, h), Offset(0, h * 0.78)], true);
      default:
        // Ba lát nghiêng phủ kín khung.
        final a = h * part / 3, b = h * (part + 1) / 3, t = h * 0.08;
        return Path()
          ..addPolygon([
            Offset(0, part == 0 ? 0 : a + t),
            Offset(w, part == 0 ? 0 : a - t),
            Offset(w, part == 2 ? h : b - t),
            Offset(0, part == 2 ? h : b + t),
          ], true);
    }
  }

  @override
  bool shouldReclip(_Shape old) => old.kind != kind || old.part != part;
}

/// Bảng chọn ảnh bìa. Trả về: null = đóng, '' = ảnh gốc, 't:n' / 'o:n' / 'c:n' = mẫu, 'import' = chọn
/// ảnh từ máy. [images] là ảnh của các mục trong bộ (từ 2 ảnh trở lên thì có kiểu ghép); [aspect] là tỉ lệ
/// bìa để xem trước đúng hình.
Future<String?> showCoverPicker(BuildContext context,
    {Widget? original, required String current, List<Widget> images = const [], double aspect = 1}) {
  return showModalBottomSheet<String>(
    context: context,
    isScrollControlled: true,
    builder: (ctx) {
      Widget tile(String code, Widget child) => GestureDetector(
            onTap: () => Navigator.pop(ctx, code),
            child: Container(
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: code == current ? Lux.thread : Colors.transparent, width: 3),
              ),
              child: ClipRRect(borderRadius: BorderRadius.circular(11), child: child),
            ),
          );
      Widget title(String t) => SliverToBoxAdapter(
          child: Padding(
              padding: const EdgeInsets.fromLTRB(2, 12, 2, 8),
              child: Text(t, style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w800))));
      SliverGrid grid(List<Widget> items) => SliverGrid.count(
          crossAxisCount: 4, mainAxisSpacing: 8, crossAxisSpacing: 8, childAspectRatio: aspect, children: items);
      return SafeArea(
        child: SizedBox(
          height: MediaQuery.sizeOf(ctx).height * 0.72,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14),
            child: CustomScrollView(slivers: [
              SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.only(top: 14),
                  child: Wrap(spacing: 8, runSpacing: 8, children: [
                    FilledButton.icon(
                        onPressed: () => Navigator.pop(ctx, 'import'),
                        icon: const PhosphorIcon(PhosphorIconsDuotone.images, size: 18),
                        label: const Text('Nhập ảnh từ máy')),
                    OutlinedButton.icon(
                        onPressed: () => Navigator.pop(ctx, ''),
                        icon: const PhosphorIcon(PhosphorIconsDuotone.arrowCounterClockwise, size: 18),
                        label: const Text('Dùng ảnh gốc')),
                  ]),
                ),
              ),
              if (images.length > 1) ...[
                title('Ghép từ các ảnh trong bộ'),
                grid([
                  for (var i = 0; i < _kCollages; i++)
                    tile('c:$i', CoverTemplate('c:$i', original: original, images: images)),
                ]),
              ],
              title('Kiểu dựng từ ảnh gốc'),
              grid([
                for (var i = 0; i < _kOverlays; i++) tile('o:$i', CoverTemplate('o:$i', original: original)),
              ]),
              title('Mẫu riêng, không dùng ảnh gốc'),
              grid([for (var i = 0; i < _grads.length; i++) tile('t:$i', CoverTemplate('t:$i'))]),
              const SliverToBoxAdapter(child: SizedBox(height: 16)),
            ]),
          ),
        ),
      );
    },
  );
}

/// Chọn một ảnh trong máy và chép vào thư mục riêng của app. Trả về 'f:<đường dẫn>' hoặc null.
Future<String?> importCoverImage(String folder) async {
  // compressionQuality: 0 ở MỌI chỗ chọn ảnh: mặc định file_picker nén ảnh (chất lượng 30) rồi ghi
  // bản nén vào thư mục Pictures, thư viện ảnh của máy bị thêm ảnh trùng.
  final res = await FilePicker.platform.pickFiles(type: FileType.image, compressionQuality: 0);
  final src = res?.files.single.path;
  if (src == null) return null;
  return copyCoverImage(folder, src);
}

int _copies = 0;

/// Chép ảnh [src] vào thư mục riêng [folder]; mỗi bìa giữ một bản riêng để xóa bìa này không mất bìa kia.
Future<String> copyCoverImage(String folder, String src) async {
  final docs = await getApplicationDocumentsDirectory();
  final dir = Directory('${docs.path}/$folder');
  if (!dir.existsSync()) dir.createSync(recursive: true);
  final dot = src.lastIndexOf('.');
  final ext = dot > src.lastIndexOf('/') ? src.substring(dot) : '.jpg';
  final dest = '${dir.path}/${DateTime.now().millisecondsSinceEpoch}_${_copies++}$ext';
  await File(src).copy(dest);
  return 'f:$dest';
}

/// Xóa tệp ảnh bìa cũ (nếu là ảnh nhập từ máy).
void dropCoverImage(String cover) {
  if (!cover.startsWith('f:')) return;
  try {
    final f = File(cover.substring(2));
    if (f.existsSync()) f.deleteSync();
  } catch (_) {}
}
