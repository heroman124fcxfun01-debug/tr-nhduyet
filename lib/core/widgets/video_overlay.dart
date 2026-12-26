import 'dart:async';

import 'package:flutter/material.dart';
import 'package:phosphor_flutter/phosphor_flutter.dart';

import '../video_ctl.dart';
import 'lux_widgets.dart';

/// Thanh điều khiển video của app, phủ lên video của trang lúc toàn màn hình.
/// Chạm giữa màn hình để ẩn hiện; chạm đúp trái/phải để tua 10 giây.
class VideoOverlay extends StatefulWidget {
  const VideoOverlay({
    super.key,
    required this.ctl,
    required this.onCommand,
    required this.onExit,
    required this.onRotate,
    this.onMini,
    this.topActions = const [],
  });

  final VideoCtl ctl;
  final void Function(String op, [num? v]) onCommand;
  final VoidCallback onExit;
  final VoidCallback onRotate;

  /// Thu nhỏ thành cửa sổ nổi (chỉ tab Web có).
  final VoidCallback? onMini;

  /// Nút thêm ở thanh trên, sau nút thoát (đổi tập, server...).
  final List<Widget> topActions;

  @override
  State<VideoOverlay> createState() => _VideoOverlayState();
}

class _VideoOverlayState extends State<VideoOverlay> {
  bool _show = true;
  int _tick = 0;
  double? _drag;
  double _dtX = 0;
  String _hint = '';
  Timer? _hideT;
  Timer? _hintT;

  @override
  void initState() {
    super.initState();
    _tick = widget.ctl.tapTick;
    widget.ctl.addListener(_onCtl);
    _arm();
  }

  // Trang báo có cú chạm (trường hợp cú chạm lọt xuống trang): hiện lại thanh của app.
  void _onCtl() {
    if (widget.ctl.tapTick != _tick) {
      _tick = widget.ctl.tapTick;
      if (mounted) {
        setState(() => _show = true);
        _arm();
      }
    }
  }

  @override
  void dispose() {
    widget.ctl.removeListener(_onCtl);
    _hideT?.cancel();
    _hintT?.cancel();
    super.dispose();
  }

  void _arm() {
    _hideT?.cancel();
    _hideT = Timer(const Duration(seconds: 3), () {
      if (mounted && widget.ctl.playing && _drag == null) setState(() => _show = false);
    });
  }

  void _toggle() {
    setState(() => _show = !_show);
    if (_show) _arm();
  }

  void _flash(String s) {
    setState(() => _hint = s);
    _hintT?.cancel();
    _hintT = Timer(const Duration(milliseconds: 700), () {
      if (mounted) setState(() => _hint = '');
    });
  }

  String _fmt(double s) {
    final t = s.isFinite ? s.round() : 0;
    final h = t ~/ 3600, m = (t % 3600) ~/ 60, sec = t % 60;
    String two(int v) => v.toString().padLeft(2, '0');
    return h > 0 ? '$h:${two(m)}:${two(sec)}' : '${two(m)}:${two(sec)}';
  }

  void _doubleTap(double width) {
    final r = _dtX / width;
    if (r < 0.4) {
      widget.onCommand('by', -10);
      _flash('−10 giây');
    } else if (r > 0.6) {
      widget.onCommand('by', 10);
      _flash('+10 giây');
    } else {
      widget.onCommand('toggle');
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = widget.ctl;
    final live = c.dur <= 0;
    final value = (_drag ?? c.pos).clamp(0.0, live ? 1.0 : c.dur).toDouble();
    return Positioned.fill(
      child: LayoutBuilder(builder: (context, box) {
        return Stack(
          children: [
            Positioned.fill(
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: _toggle,
                onDoubleTapDown: (d) => _dtX = d.localPosition.dx,
                onDoubleTap: () => _doubleTap(box.maxWidth),
                child: const SizedBox.expand(),
              ),
            ),
            if (_hint.isNotEmpty)
              Center(
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                  decoration: BoxDecoration(
                      color: Colors.black54, borderRadius: BorderRadius.circular(20)),
                  child: Text(_hint,
                      style: const TextStyle(
                          color: Colors.white, fontWeight: FontWeight.w700)),
                ),
              ),
            Positioned.fill(
              child: IgnorePointer(
                ignoring: !_show,
                child: AnimatedOpacity(
                  duration: const Duration(milliseconds: 180),
                  opacity: _show ? 1 : 0,
                  child: Stack(
                    children: [
                      // Thanh trên
                      Positioned(
                        top: 0,
                        left: 0,
                        right: 0,
                        child: Container(
                          padding: const EdgeInsets.fromLTRB(12, 10, 12, 18),
                          decoration: const BoxDecoration(
                            gradient: LinearGradient(
                              begin: Alignment.topCenter,
                              end: Alignment.bottomCenter,
                              colors: [Color(0xAA000000), Color(0x00000000)],
                            ),
                          ),
                          child: Row(
                            children: [
                              _roundBtn(PhosphorIconsDuotone.x, widget.onExit, tip: 'Thoát'),
                              const SizedBox(width: 8),
                              // Nhiều nút quá thì lướt ngang, để tốc độ / xoay / thu nhỏ luôn nằm sát mép phải.
                              Expanded(
                                child: SingleChildScrollView(
                                  scrollDirection: Axis.horizontal,
                                  child: Row(
                                    children: [
                                      for (final w in widget.topActions) ...[
                                        w,
                                        const SizedBox(width: 8),
                                      ],
                                    ],
                                  ),
                                ),
                              ),
                              PopupMenuButton<double>(
                                tooltip: 'Tốc độ',
                                color: const Color(0xEE222222),
                                onSelected: (v) {
                                  widget.onCommand('rate', v);
                                  _arm();
                                },
                                itemBuilder: (_) => [
                                  for (final v in const [0.5, 0.75, 1.0, 1.25, 1.5, 2.0])
                                    PopupMenuItem(
                                      value: v,
                                      child: Text('${v}x',
                                          style: TextStyle(
                                              color: Colors.white,
                                              fontWeight: (c.rate - v).abs() < 0.01
                                                  ? FontWeight.w900
                                                  : FontWeight.w400)),
                                    ),
                                ],
                                child: Container(
                                  padding: const EdgeInsets.symmetric(
                                      horizontal: 12, vertical: 7),
                                  decoration: BoxDecoration(
                                      color: Colors.black45,
                                      borderRadius: BorderRadius.circular(18)),
                                  child: Text('${c.rate}x',
                                      style: const TextStyle(
                                          color: Colors.white,
                                          fontWeight: FontWeight.w800,
                                          fontSize: 13)),
                                ),
                              ),
                              const SizedBox(width: 8),
                              _roundBtn(PhosphorIconsDuotone.deviceRotate, widget.onRotate,
                                  tip: 'Xoay'),
                              if (widget.onMini != null) ...[
                                const SizedBox(width: 8),
                                _roundBtn(PhosphorIconsDuotone.pictureInpicture,
                                    widget.onMini!,
                                    tip: 'Thu nhỏ'),
                              ],
                            ],
                          ),
                        ),
                      ),
                      // Giữa
                      Center(
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            _roundBtn(PhosphorIconsDuotone.arrowCounterClockwise, () {
                              widget.onCommand('by', -10);
                              _arm();
                            }, size: 30, face: const LuxSkipIcon(forward: false, size: 30, color: Colors.white)),
                            const SizedBox(width: 28),
                            _roundBtn(
                                c.playing
                                    ? PhosphorIconsDuotone.pause
                                    : PhosphorIconsDuotone.play, () {
                              widget.onCommand('toggle');
                              _arm();
                            }, size: 44, pad: 14),
                            const SizedBox(width: 28),
                            _roundBtn(PhosphorIconsDuotone.arrowClockwise, () {
                              widget.onCommand('by', 10);
                              _arm();
                            }, size: 30, face: const LuxSkipIcon(forward: true, size: 30, color: Colors.white)),
                          ],
                        ),
                      ),
                      // Thanh dưới
                      Positioned(
                        left: 0,
                        right: 0,
                        bottom: 0,
                        child: Container(
                          padding: const EdgeInsets.fromLTRB(16, 22, 16, 10),
                          decoration: const BoxDecoration(
                            gradient: LinearGradient(
                              begin: Alignment.bottomCenter,
                              end: Alignment.topCenter,
                              colors: [Color(0xAA000000), Color(0x00000000)],
                            ),
                          ),
                          child: live
                              ? const Align(
                                  alignment: Alignment.centerLeft,
                                  child: Text('TRỰC TIẾP',
                                      style: TextStyle(
                                          color: Colors.white,
                                          fontWeight: FontWeight.w800,
                                          fontSize: 12)),
                                )
                              : Row(
                                  children: [
                                    Text(_fmt(value),
                                        style: const TextStyle(
                                            color: Colors.white, fontSize: 12)),
                                    Expanded(
                                      child: SliderTheme(
                                        data: SliderTheme.of(context).copyWith(
                                          trackHeight: 3,
                                          thumbShape: const RoundSliderThumbShape(
                                              enabledThumbRadius: 7),
                                          overlayShape: const RoundSliderOverlayShape(
                                              overlayRadius: 14),
                                        ),
                                        child: Slider(
                                          value: value,
                                          min: 0,
                                          max: c.dur,
                                          activeColor: Colors.white,
                                          inactiveColor: Colors.white30,
                                          onChangeStart: (_) => _hideT?.cancel(),
                                          onChanged: (v) => setState(() => _drag = v),
                                          onChangeEnd: (v) {
                                            widget.onCommand('seek', v);
                                            setState(() => _drag = null);
                                            _arm();
                                          },
                                        ),
                                      ),
                                    ),
                                    Text(_fmt(c.dur),
                                        style: const TextStyle(
                                            color: Colors.white, fontSize: 12)),
                                  ],
                                ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ],
        );
      }),
    );
  }

  Widget _roundBtn(PhosphorDuotoneIconData icon, VoidCallback onTap,
      {double size = 22, double pad = 8, String? tip, Widget? face}) {
    return Tooltip(
      message: tip ?? '',
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: Container(
          padding: EdgeInsets.all(pad),
          decoration: const BoxDecoration(color: Colors.black45, shape: BoxShape.circle),
          child: face ?? PhosphorIcon(icon, color: Colors.white, size: size),
        ),
      ),
    );
  }
}
