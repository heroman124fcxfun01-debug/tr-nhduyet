import 'dart:math' as math;
import 'dart:ui' show ImageFilter;

import 'package:flutter/material.dart';

import '../theme/lux.dart';

/// Lướt ngang kiểu chồng sách 3D: cuốn giữa đứng trước, hai bên xếp lùi ra sau và xoay nghiêng;
/// cuốn nào cũng có bề dày (bìa cứng, mép giấy) và bóng đổ. [book] vẽ mặt trước, đúng cỡ [size].
class BookSwiper extends StatefulWidget {
  const BookSwiper({
    super.key,
    required this.count,
    required this.size,
    required this.book,
    required this.onTap,
    this.onLongPress,
    this.backdrop,
    this.controller,
    this.onChanged,
    this.dark = false,
  });

  final int count;
  final Size size;
  final Widget Function(BuildContext context, int i) book;

  /// Cảnh mờ phía sau, đổi theo cuốn đang đứng giữa.
  final Widget Function(BuildContext context, int i)? backdrop;
  final void Function(int i) onTap;
  final void Function(int i)? onLongPress;
  final PageController? controller;
  final ValueChanged<int>? onChanged;
  final bool dark;

  @override
  State<BookSwiper> createState() => _BookSwiperState();
}

class _BookSwiperState extends State<BookSwiper> {
  PageController? _own;
  PageController get _page => widget.controller ?? (_own ??= PageController(viewportFraction: 0.62));
  final _at = ValueNotifier<int>(0);

  @override
  void initState() {
    super.initState();
    // Khung đầu chưa đo được vị trí trang: vẽ lại một lần sau khi đã có.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _at.value = _current.round();
      setState(() {});
    });
  }

  @override
  void dispose() {
    _own?.dispose();
    _at.dispose();
    super.dispose();
  }

  double get _current {
    final c = _page;
    final v = c.positions.length == 1 && c.position.haveDimensions ? (c.page ?? 0) : c.initialPage.toDouble();
    return v.clamp(0.0, math.max(0, widget.count - 1).toDouble());
  }

  @override
  Widget build(BuildContext context) {
    if (widget.count <= 0) return const SizedBox.shrink();
    // Mặt bìa dựng một lần cho mỗi lần build, lúc vuốt chỉ đổi phép biến hình.
    final faces = <int, Widget>{};
    final w = widget.size.width, h = widget.size.height;
    return LayoutBuilder(builder: (context, box) {
      return Stack(
        alignment: Alignment.center,
        clipBehavior: Clip.none,
        children: [
          if (widget.backdrop != null)
            Positioned.fill(
              child: IgnorePointer(
                child: ValueListenableBuilder<int>(
                  valueListenable: _at,
                  builder: (context, at, _) {
                    final i = at.clamp(0, widget.count - 1);
                    return AnimatedSwitcher(
                      duration: const Duration(milliseconds: 380),
                      child: RepaintBoundary(
                        key: ValueKey(i),
                        child: Opacity(
                          opacity: widget.dark ? 0.5 : 0.42,
                          child: ImageFiltered(
                            imageFilter: ImageFilter.blur(sigmaX: 34, sigmaY: 34, tileMode: TileMode.decal),
                            child: Padding(
                              padding: EdgeInsets.symmetric(horizontal: box.maxWidth * 0.08, vertical: 34),
                              child: SizedBox.expand(child: widget.backdrop!(context, i)),
                            ),
                          ),
                        ),
                      ),
                    );
                  },
                ),
              ),
            ),
          Positioned.fill(
            child: IgnorePointer(
              child: AnimatedBuilder(
                animation: _page,
                builder: (context, _) {
                  final page = _current;
                  final from = math.max(0, page.floor() - 2);
                  final to = math.min(widget.count - 1, page.ceil() + 2);
                  // Cuốn xa vẽ trước, cuốn gần đè lên.
                  final order = [for (var i = from; i <= to; i++) i]
                    ..sort((a, b) => (b - page).abs().compareTo((a - page).abs()));
                  return Stack(
                    alignment: Alignment.center,
                    clipBehavior: Clip.none,
                    children: [
                      for (final i in order)
                        _book(i, i - page,
                            faces[i] ??= RepaintBoundary(child: widget.book(context, i)), w, h),
                    ],
                  );
                },
              ),
            ),
          ),
          // Lớp trong suốt bên trên nhận vuốt và chạm; nhảy đúng từng cuốn.
          Positioned.fill(
            child: PageView.builder(
              controller: _page,
              itemCount: widget.count,
              onPageChanged: (i) {
                _at.value = i;
                widget.onChanged?.call(i);
              },
              itemBuilder: (_, i) => Center(
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: () {
                    if ((_current - i).abs() < 0.5) {
                      widget.onTap(i);
                    } else {
                      _page.animateToPage(i,
                          duration: const Duration(milliseconds: 320), curve: Curves.easeOutCubic);
                    }
                  },
                  onLongPress: widget.onLongPress == null ? null : () => widget.onLongPress!(i),
                  child: SizedBox(width: w, height: h),
                ),
              ),
            ),
          ),
        ],
      );
    });
  }

  Widget _book(int i, double o, Widget face, double w, double h) {
    final a = o.clamp(-1.0, 1.0).toDouble();
    final far = math.min(o.abs(), 2.4);
    final x = o.abs() <= 1 ? o * w * 0.64 : a * (w * 0.64 + (far - 1) * w * 0.22);
    final scale = 1 - far * 0.14;
    final depth = (w * 0.11).clamp(14.0, 28.0).toDouble();
    // Bề dày lộ bên phải ở cuốn giữa; hai bên thì lộ về phía ngoài.
    final dx = depth * (a < 0 ? 0.7 + a * 1.7 : 0.7 + a * 0.3);
    final dim = math.min(o.abs(), 1.0) * 0.3;
    final m = Matrix4.identity()
      ..setEntry(3, 2, 0.0011)
      ..translate(x, 0.0, far * 30)
      ..rotateY(a * 0.56)
      ..scale(scale);
    return Transform(
      key: ValueKey(i),
      transform: m,
      alignment: Alignment.center,
      child: SizedBox(
        width: w,
        height: h,
        child: CustomPaint(
          painter: _Thickness(dx: dx, dy: depth * 0.55, dim: dim, dark: widget.dark),
          foregroundPainter: dim > 0.005 ? _Dim(dim) : null,
          child: face,
        ),
      ),
    );
  }
}

/// Bìa sau, các lớp mép giấy và bóng đổ nằm sau mặt trước.
class _Thickness extends CustomPainter {
  const _Thickness({required this.dx, required this.dy, required this.dim, required this.dark});
  final double dx, dy, dim;
  final bool dark;

  @override
  void paint(Canvas canvas, Size size) {
    RRect at(double t) =>
        RRect.fromRectAndRadius((Offset(dx * t, dy * t) & size), const Radius.circular(13));
    Color shade(Color c) => Color.lerp(c, Colors.black, dim)!;
    canvas.drawRRect(
        at(1).shift(const Offset(0, 12)),
        Paint()
          ..color = Colors.black.withValues(alpha: dark ? 0.55 : 0.28)
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 15));
    final board = Paint()..color = shade(Lux.blackMid);
    final paper = Paint()..color = shade(dark ? const Color(0xFF8A8270) : const Color(0xFFF6EDD6));
    final line = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 0.8
      ..color = shade(dark ? const Color(0xFF5F5848) : const Color(0xFFC4AE7E));
    final gold = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1
      ..color = shade(Lux.thread);
    // Bìa sau.
    canvas.drawRRect(at(1), board);
    canvas.drawRRect(at(1), gold);
    // Ruột giấy.
    canvas.drawRRect(at(0.84), paper);
    for (final t in const [0.7, 0.56, 0.42, 0.28]) {
      canvas.drawRRect(at(t), paper);
      canvas.drawRRect(at(t), line);
    }
    // Mép bìa trước.
    canvas.drawRRect(at(0.14), board);
    canvas.drawRRect(at(0.14), gold);
  }

  @override
  bool shouldRepaint(_Thickness old) => old.dx != dx || old.dy != dy || old.dim != dim || old.dark != dark;
}

class _Dim extends CustomPainter {
  const _Dim(this.dim);
  final double dim;

  @override
  void paint(Canvas canvas, Size size) => canvas.drawRRect(
      RRect.fromRectAndRadius(Offset.zero & size, const Radius.circular(13)),
      Paint()..color = Colors.black.withValues(alpha: dim));

  @override
  bool shouldRepaint(_Dim old) => old.dim != dim;
}

/// Mặt trước một cuốn sách bìa cứng: viền đen, chỉ vàng, nếp gáy bên trái.
class BookFace extends StatelessWidget {
  const BookFace({super.key, required this.dark, required this.child, this.padding = 7});

  final bool dark;
  final Widget child;
  final double padding;

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: dark ? const Color(0xFF23212A) : const Color(0xFFFCFAF6),
        borderRadius: BorderRadius.circular(13),
        border: Border.all(color: Lux.ink, width: 1.5),
      ),
      padding: const EdgeInsets.all(2),
      child: Container(
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: Lux.thread, width: 1.1),
        ),
        child: Stack(children: [
          Positioned.fill(
            child: Padding(padding: EdgeInsets.fromLTRB(padding + 4, padding, padding, padding), child: child),
          ),
          // Nếp gáy.
          const Positioned(
            left: 0,
            top: 0,
            bottom: 0,
            width: 11,
            child: IgnorePointer(
              child: DecoratedBox(
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.horizontal(left: Radius.circular(9)),
                  gradient: LinearGradient(
                    colors: [Color(0x33000000), Color(0x0F000000), Color(0x55FFFFFF), Color(0x26000000), Color(0x00000000)],
                    stops: [0, 0.45, 0.62, 0.72, 1],
                  ),
                ),
              ),
            ),
          ),
        ]),
      ),
    );
  }
}
