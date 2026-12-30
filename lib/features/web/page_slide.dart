import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';

import 'page_slide_core.dart';

/// Ảnh một màn hình của app (trang chủ) kèm chỗ đặt nó trong khung trang web.
class ScreenShotPiece {
  const ScreenShotPiece(this.image, this.rect);
  final ui.Image image;
  final Rect rect;
}

/// Lớp vẽ hiệu ứng chuyển trang, phủ lên khung trang web. Xem [PageSlideCore].
class PageSlideLayer extends StatefulWidget {
  const PageSlideLayer({super.key, required this.core, required this.tick, required this.plain});

  final PageSlideCore core;
  final Listenable tick;

  /// Màu nền khi chưa có ảnh trang mới.
  final Color plain;

  @override
  State<PageSlideLayer> createState() => _PageSlideLayerState();
}

class _PageSlideLayerState extends State<PageSlideLayer> with SingleTickerProviderStateMixin {
  late final AnimationController _c =
      AnimationController(vsync: this, duration: const Duration(milliseconds: 300));
  late final Animation<double> _e = CurvedAnimation(parent: _c, curve: Curves.easeOutCubic);
  bool _running = false;
  int _run = 0; // lượt trượt; lượt cũ bị cắt ngang thì không được báo "xong" cho lượt mới

  @override
  void initState() {
    super.initState();
    widget.tick.addListener(_sync);
  }

  @override
  void dispose() {
    widget.tick.removeListener(_sync);
    _c.dispose();
    super.dispose();
  }

  void _sync() {
    if (!mounted) return;
    final phase = widget.core.phase;
    if (phase == SlidePhase.slide && !_running) {
      _running = true;
      final run = ++_run;
      _c.forward(from: 0).whenCompleteOrCancel(() {
        if (!mounted || !_running || run != _run) return;
        _running = false;
        widget.core.finished();
      });
    } else if (phase != SlidePhase.slide && _running) {
      _running = false;
      _c.stop();
    }
    if (phase == SlidePhase.cover || phase == SlidePhase.idle) _c.value = 0;
    setState(() {});
  }

  Widget _picture(Object? shot) {
    if (shot is Uint8List) {
      return Image.memory(shot, fit: BoxFit.fill, gaplessPlayback: true);
    }
    if (shot is ScreenShotPiece) {
      return Stack(
        children: [
          Positioned.fromRect(
              rect: shot.rect, child: RawImage(image: shot.image, fit: BoxFit.fill)),
        ],
      );
    }
    return ColoredBox(color: widget.plain);
  }

  /// Tấm trang đặt lệch [dx] (tính theo bề ngang), [dim] độ tối, [shadow] có bóng đổ ở mép trái.
  Widget _page(Object? shot, double width, {double dx = 0, double dim = 0, bool shadow = false}) {
    return Positioned.fill(
      child: Transform.translate(
        offset: Offset(dx * width, 0),
        child: DecoratedBox(
          decoration: BoxDecoration(
            boxShadow: shadow ? const [BoxShadow(color: Color(0x55000000), blurRadius: 16)] : null,
          ),
          child: Stack(
            fit: StackFit.expand,
            children: [
              ClipRect(child: _picture(shot)),
              if (dim > 0) ColoredBox(color: Colors.black.withValues(alpha: dim)),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final core = widget.core;
    final phase = core.phase;
    if (phase == SlidePhase.idle) return const SizedBox.shrink();
    final body = ClipRect(
      child: LayoutBuilder(
        builder: (context, box) {
          final w = box.maxWidth;
          if (phase == SlidePhase.cover) return Stack(children: [_page(core.from, w)]);
          if (phase == SlidePhase.settle) return Stack(children: [_page(core.to, w)]);
          return AnimatedBuilder(
            animation: _e,
            builder: (context, _) {
              final v = _e.value;
              if (core.live) return Stack(children: [_page(core.from, w, dx: v, shadow: true)]);
              if (core.back) {
                // Lùi: trang đang xem trôi sang phải, trang trước nhích từ trái vào.
                return Stack(children: [
                  _page(core.to, w, dx: -0.25 * (1 - v), dim: 0.18 * (1 - v)),
                  _page(core.from, w, dx: v, shadow: true),
                ]);
              }
              // Tới: trang mới trượt từ phải vào, đè lên trang cũ.
              return Stack(children: [
                _page(core.from, w, dx: -0.25 * v, dim: 0.18 * v),
                _page(core.to, w, dx: 1 - v, shadow: true),
              ]);
            },
          );
        },
      ),
    );
    // Đang chờ trang mới: chạm xuống là gỡ ảnh đè để thao tác với trang thật. Đang trượt thì nuốt chạm.
    if (phase == SlidePhase.cover) {
      return Listener(
        behavior: HitTestBehavior.translucent,
        onPointerDown: (_) => core.cancel(),
        child: IgnorePointer(child: body),
      );
    }
    return AbsorbPointer(child: body);
  }
}
