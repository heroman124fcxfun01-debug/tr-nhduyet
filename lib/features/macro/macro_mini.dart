import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_inappwebview/flutter_inappwebview.dart';
import 'package:phosphor_flutter/phosphor_flutter.dart';

import '../../core/cookies.dart';
import '../../core/bg_audio.dart';
import '../../core/theme/lux.dart';
import '../../core/video_ctl.dart';
import '../../core/widgets/mini_disc.dart';
import '../../core/widgets/video_overlay.dart';
import '../../core/widgets/unzoomed.dart';

/// Khóa điều hướng của cả app (để mở trang xem lớn từ cửa sổ nổi).
final GlobalKey<NavigatorState> appNavKey = GlobalKey<NavigatorState>();

/// Trình phát nổi của Macro: khi thoát khỏi chế độ xem phim, trang đang phát được giữ sống
/// (keepAlive) và hiện thu nhỏ ở góc dưới, nằm trên mọi màn hình. Xem phim khác thì tắt phim cũ.
class MacroMini extends ChangeNotifier {
  MacroMini._();
  static final MacroMini instance = MacroMini._();

  InAppWebViewKeepAlive? keep;
  InAppWebViewController? ctrl;
  String title = '';
  String embedUrl = '';

  /// Dòng báo tình trạng nhỏ hiện trong cửa sổ khi video chưa phát được (rỗng = bình thường).
  final ValueNotifier<String> note = ValueNotifier<String>('');

  /// Đang mở trang xem lớn (khi đó trang này giữ WebView, cửa sổ nổi ẩn đi).
  bool full = false;

  bool get active => keep != null;

  void start({
    required InAppWebViewKeepAlive keepAlive,
    required String title,
    required String url,
  }) {
    if (keep != null && !identical(keep, keepAlive)) close();
    keep = keepAlive;
    ctrl = null;
    this.title = title;
    embedUrl = url;
    full = false;
    note.value = '';
    notifyListeners();
  }

  void setFull(bool v) {
    if (full == v) return;
    full = v;
    notifyListeners();
  }

  /// Tắt hẳn: dừng tiếng, hủy WebView đang giữ.
  Future<void> close() async {
    final k = keep;
    final c = ctrl;
    if (k == null) return;
    keep = null;
    ctrl = null;
    full = false;
    VideoCtl.instance.reset();
    notifyListeners();
    BgAudio.instance.release(c);
    if (c != null) {
      try {
        await c.evaluateJavascript(
            source:
                "document.querySelectorAll('video,audio').forEach(function(v){try{v.pause();}catch(e){}})");
      } catch (_) {}
    }
    try {
      await InAppWebViewController.disposeKeepAlive(k);
    } catch (_) {}
  }

  static const String _ytOnly = '''
(function () {
  if (window.__cwOnly) return;
  window.__cwOnly = true;
  var s = document.createElement('style');
  s.textContent = 'html,body{overflow:hidden !important;background:#000 !important}' +
    'body::before{content:"";position:fixed;left:0;top:0;right:0;bottom:0;background:#000;z-index:2147483646}' +
    'video{position:fixed !important;left:0 !important;top:0 !important;width:100vw !important;height:100vh !important;' +
    'max-width:none !important;max-height:none !important;z-index:2147483647 !important;background:#000 !important;object-fit:contain !important;transform:none !important}';
  (document.head || document.documentElement).appendChild(s);
  var n = 0;
  var t = setInterval(function () {
    var v = document.querySelector('video');
    if (v && v.paused && !v.ended && n < 6) { try { v.play(); } catch (e) {} }
    if (++n > 40) clearInterval(t);
  }, 500);
})();
''';

  // Kiểm tra sau khi trang YouTube nạp xong: video có thật sự chạy không, nếu không thì vì sao.
  static const String _probe = '''
(function () {
  var v = document.querySelector('video');
  var why = '';
  var e = document.querySelector('.ytp-error-content-wrap-reason, .player-error-message, ytm-player-error-message-renderer');
  if (e && e.innerText) why = e.innerText.trim().slice(0, 90);
  if (!v) return 'Không thấy video. ' + (why || document.title.slice(0, 60));
  if (v.error) return 'Lỗi video ' + v.error.code + '. ' + why;
  if (v.paused || v.readyState < 3) return 'Chưa phát (readyState ' + v.readyState + '). ' + (why || document.title.slice(0, 60));
  return '';
})()
''';

  // Chỉ trang YouTube được tự chuyển hướng trong cửa sổ nhỏ; trang khác và bấm của người dùng vẫn bị chặn.
  NavigationActionPolicy _navPolicy(NavigationAction a) {
    final yt = hostUnder(Uri.tryParse(embedUrl)?.host ?? '', 'youtube.com');
    if (!yt) return NavigationActionPolicy.CANCEL;
    final u = a.request.url;
    final host = u?.host ?? '';
    final ok = (u?.scheme == 'https' || u?.scheme == 'http' || u?.scheme == 'about') &&
        (hostUnder(host, 'youtube.com') || hostUnder(host, 'google.com') || host.isEmpty);
    return ok && a.hasGesture != true
        ? NavigationActionPolicy.ALLOW
        : NavigationActionPolicy.CANCEL;
  }

  static const String _ytUa =
      'Mozilla/5.0 (Linux; Android 14; Pixel 8) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/124.0.0.0 Mobile Safari/537.36';

  /// Dòng báo tình trạng, đặt chồng lên khung video.
  Widget noteLayer() {
    return ValueListenableBuilder<String>(
      key: const ValueKey('mini-note'),
      valueListenable: note,
      builder: (context, t, _) {
        if (t.isEmpty) {
          return const Positioned(left: 0, top: 0, width: 0, height: 0, child: SizedBox.shrink());
        }
        return Positioned(
          left: 4,
          right: 4,
          top: 4,
          child: IgnorePointer(
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 3),
              color: const Color(0xCC000000),
              child: Text(t,
                  maxLines: 4,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(color: Colors.white, fontSize: 10)),
            ),
          ),
        );
      },
    );
  }

  /// WebView dùng chung cho cửa sổ nổi và trang xem lớn.
  Widget webView() {
    return Unzoomed(child: InAppWebView(
      key: ValueKey(keep),
      keepAlive: keep,
      // Trình phát nhúng của YouTube cần Referer, thiếu thì báo "Lỗi 153".
      initialUrlRequest: URLRequest(
        url: WebUri(embedUrl),
        headers: embedUrl.contains('youtube.com/embed')
            ? {'Referer': 'https://www.youtube.com/'}
            : null,
      ),
      initialSettings: InAppWebViewSettings(
        useHybridComposition: false,
        javaScriptEnabled: true,
        allowBackgroundAudioPlaying: true,
        mediaPlaybackRequiresUserGesture: false,
        allowsInlineMediaPlayback: true,
        useShouldOverrideUrlLoading: true,
        supportMultipleWindows: false,
        // YouTube hạn chế phát trong WebView nhúng; giả làm Chrome điện thoại như mục YouTube chính.
        userAgent: embedUrl.contains('youtube.com') ? _ytUa : null,
        // Cứng hóa: trang phim không đọc được tệp trong máy, bật cảnh báo trang độc hại.
        allowFileAccess: false,
        allowContentAccess: false,
        allowFileAccessFromFileURLs: false,
        allowUniversalAccessFromFileURLs: false,
        safeBrowsingEnabled: true,
        saveFormData: false,
      ),
      onWebViewCreated: (c) {
        ctrl = c;
        BgAudio.instance.adopt(c);
      },
      onLoadStop: (c, u) {
        // Trang xem YouTube: chỉ giữ lại khung video, phủ kín cửa sổ nhỏ.
        if (hostUnder(u?.host ?? '', 'youtube.com') && (u?.path ?? '') == '/watch') {
          c.evaluateJavascript(source: _ytOnly);
          Future.delayed(const Duration(seconds: 6), () async {
            if (keep == null) return;
            try {
              final r = await c.evaluateJavascript(source: _probe);
              note.value = r is String ? r : '';
            } catch (_) {}
          });
        }
      },
      onReceivedError: (c, req, err) {
        if (req.isForMainFrame == true) note.value = 'Lỗi tải trang: ${err.description}';
      },
      onReceivedHttpError: (c, req, res) {
        if (req.isForMainFrame == true) note.value = 'Máy chủ trả lỗi ${res.statusCode}';
      },
      onConsoleMessage: (c, m) {
        ctrl = c;
        if (VideoCtl.instance.handle(m.message, (on) {
          if (!on) close();
        }, controller: c)) {
          return;
        }
        if (m.message.startsWith(BgAudio.prefix)) {
          BgAudio.instance.onMessage(c, m.message);
        }
      },
      shouldOverrideUrlLoading: (c, a) async => _navPolicy(a),
      onCreateWindow: (c, a) async => false,
      onPermissionRequest: (c, r) async => PermissionResponse(
          resources: r.resources, action: PermissionResponseAction.DENY),
    ));
  }
}

/// Đặt trong builder của MaterialApp: vẽ cửa sổ nổi ở góc dưới, trên mọi màn hình.
class MacroMiniHost extends StatelessWidget {
  const MacroMiniHost({super.key});

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: MacroMini.instance,
      builder: (context, _) {
        final m = MacroMini.instance;
        if (!m.active || m.full) return const SizedBox.shrink();
        return const _MiniWindow();
      },
    );
  }
}

class _MiniWindow extends StatefulWidget {
  const _MiniWindow();

  @override
  State<_MiniWindow> createState() => _MiniWindowState();
}

class _MiniWindowState extends State<_MiniWindow> {
  static const double _w = 200, _h = 113, _d = 58;
  // Vị trí đổi liên tục khi kéo: chỉ vẽ lại ô định vị, không dựng lại WebView.
  final ValueNotifier<Offset> _p = ValueNotifier(Offset.zero);
  bool _init = false;
  bool _ctl = true;
  bool _drag = false;
  bool _instant = false;
  // 0: cửa sổ; -1 / 1: thu thành nửa cái đĩa ở mép trái / phải (chỉ nghe tiếng).
  int _dock = 0;

  @override
  void dispose() {
    _p.dispose();
    super.dispose();
  }

  void _openFull() {
    final nav = appNavKey.currentState;
    if (nav == null) return;
    MacroMini.instance.setFull(true);
    nav.push(MaterialPageRoute<void>(builder: (_) => const MacroMiniFullPage()));
  }

  void _move(PointerMoveEvent e, Size size, EdgeInsets pad) {
    if (!_drag) return;
    final o = _p.value;
    if (_dock != 0) {
      _p.value = Offset(
          o.dx, (o.dy + e.delta.dy).clamp(pad.top, size.height - _d - pad.bottom - 8).toDouble());
      return;
    }
    // Cho kéo lấn ra ngoài mép để thả vào là thu thành đĩa.
    _p.value = Offset(
      (o.dx + e.delta.dx).clamp(-_w * 0.7, size.width - _w * 0.3).toDouble(),
      (o.dy + e.delta.dy).clamp(pad.top, size.height - _h - 8).toDouble(),
    );
  }

  void _release(Size size, EdgeInsets pad) {
    if (!_drag) return;
    _drag = false;
    if (_dock != 0) {
      setState(() {});
      return;
    }
    final o = _p.value;
    if (o.dx < -_w * 0.25) {
      setState(() => _dock = -1);
    } else if (o.dx > size.width - _w * 0.75) {
      setState(() => _dock = 1);
    } else {
      _p.value = Offset(o.dx.clamp(0.0, size.width - _w).toDouble(), o.dy);
    }
  }

  void _undock(Size size) {
    final side = _dock;
    _instant = true;
    _p.value = Offset(side < 0 ? 8 : size.width - _w - 8, _p.value.dy);
    setState(() => _dock = 0);
    WidgetsBinding.instance.addPostFrameCallback((_) => _instant = false);
  }

  @override
  Widget build(BuildContext context) {
    final size = MediaQuery.sizeOf(context);
    final pad = MediaQuery.paddingOf(context);
    if (!_init) {
      _init = true;
      _p.value = Offset(size.width - _w - 12, size.height - _h - 112 - pad.bottom);
    }
    final win = _window(size, pad);
    return ValueListenableBuilder<Offset>(
      valueListenable: _p,
      child: win,
      builder: (context, pos, win) {
        final docked = _dock != 0;
        final dur = (_drag || docked || _instant)
            ? Duration.zero
            : const Duration(milliseconds: 220);
        return Stack(
          children: [
            // Đang thu thành đĩa: WebView vẫn sống (còn tiếng) nhưng đặt ngoài màn hình.
            AnimatedPositioned(
              duration: dur,
              curve: Curves.easeOutCubic,
              left: docked ? -4000 : pos.dx,
              top: docked ? 0 : pos.dy,
              width: _w,
              height: _h,
              child: win!,
            ),
            if (docked)
              Positioned(
                left: _dock < 0 ? -_d / 2 : size.width - _d / 2,
                top: pos.dy.clamp(pad.top, size.height - _d - pad.bottom - 8).toDouble(),
                width: _d,
                height: _d,
                child: Listener(
                  onPointerDown: (_) => _drag = true,
                  onPointerMove: (e) => _move(e, size, pad),
                  onPointerUp: (_) => _release(size, pad),
                  onPointerCancel: (_) => _release(size, pad),
                  child: GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTap: () => _undock(size),
                    onLongPress: () => MacroMini.instance.close(),
                    child: ListenableBuilder(
                      listenable: VideoCtl.instance,
                      builder: (context, _) =>
                          MiniDisc(playing: VideoCtl.instance.playing),
                    ),
                  ),
                ),
              ),
          ],
        );
      },
    );
  }

  Widget _window(Size size, EdgeInsets pad) {
    final m = MacroMini.instance;
    return Material(
      color: Colors.black,
      elevation: 10,
      borderRadius: BorderRadius.circular(12),
      clipBehavior: Clip.antiAlias,
      child: Stack(
        children: [
          Positioned.fill(child: m.webView()),
          m.noteLayer(),
          Positioned.fill(
            // Listener nhận ngón tay ngay lập tức (không chờ vượt ngưỡng vuốt) nên kéo không bị dính.
            child: Listener(
              onPointerDown: (_) => _drag = true,
              onPointerMove: (e) => _move(e, size, pad),
              onPointerUp: (_) => _release(size, pad),
              onPointerCancel: (_) => _release(size, pad),
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: () => setState(() => _ctl = !_ctl),
                onDoubleTap: _openFull,
                child: ListenableBuilder(
                  listenable: VideoCtl.instance,
                  builder: (context, _) {
                    final c = VideoCtl.instance;
                    final prog =
                        c.dur > 0 ? (c.pos / c.dur).clamp(0.0, 1.0).toDouble() : 0.0;
                    return Stack(
                      children: [
                        Positioned(
                          left: 0,
                          right: 0,
                          bottom: 0,
                          child: LinearProgressIndicator(
                            value: prog,
                            minHeight: 2.5,
                            color: Lux.thread,
                            backgroundColor: Colors.white24,
                          ),
                        ),
                        if (_ctl) ...[
                          Positioned.fill(
                              child: ColoredBox(
                                  color: Colors.black.withValues(alpha: 0.4))),
                          Center(
                            child: VideoRoundButton(
                              icon: c.playing
                                  ? PhosphorIconsDuotone.pause
                                  : PhosphorIconsDuotone.play,
                              size: 28,
                              onTap: () => VideoCtl.send(m.ctrl, 'toggle'),
                            ),
                          ),
                          Positioned(
                            top: 4,
                            left: 4,
                            child: VideoRoundButton(
                                icon: PhosphorIconsDuotone.arrowsOut,
                                size: 15,
                                pad: 5,
                                onTap: _openFull),
                          ),
                          Positioned(
                            top: 4,
                            right: 4,
                            child: VideoRoundButton(
                                icon: PhosphorIconsDuotone.x,
                                size: 15,
                                pad: 5,
                                onTap: () => MacroMini.instance.close()),
                          ),
                        ],
                      ],
                    );
                  },
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Trang xem lớn của trình phát nổi: ngang màn hình, dùng thanh điều khiển của app.
class MacroMiniFullPage extends StatefulWidget {
  const MacroMiniFullPage({super.key});

  @override
  State<MacroMiniFullPage> createState() => _MacroMiniFullPageState();
}

class _MacroMiniFullPageState extends State<MacroMiniFullPage> {
  bool _land = true;

  @override
  void initState() {
    super.initState();
    _apply();
  }

  Future<void> _apply() async {
    await SystemChrome.setPreferredOrientations(_land
        ? [DeviceOrientation.landscapeLeft, DeviceOrientation.landscapeRight]
        : [DeviceOrientation.portraitUp]);
    await SystemChrome.setEnabledSystemUIMode(
        _land ? SystemUiMode.immersiveSticky : SystemUiMode.edgeToEdge);
  }

  @override
  void dispose() {
    SystemChrome.setPreferredOrientations(DeviceOrientation.values);
    SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
    // Trả WebView về cửa sổ nổi (nếu chưa bị tắt).
    WidgetsBinding.instance.addPostFrameCallback((_) => MacroMini.instance.setFull(false));
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final m = MacroMini.instance;
    return Scaffold(
      backgroundColor: Colors.black,
      body: ListenableBuilder(
        listenable: m,
        builder: (context, _) {
          if (!m.active) {
            WidgetsBinding.instance.addPostFrameCallback((_) {
              if (mounted && Navigator.of(context).canPop()) Navigator.of(context).pop();
            });
            return const SizedBox.shrink();
          }
          return Stack(
            fit: StackFit.expand,
            children: [
              Positioned.fill(child: m.webView()),
              m.noteLayer(),
              ListenableBuilder(
                listenable: VideoCtl.instance,
                builder: (context, _) => VideoOverlay(
                  ctl: VideoCtl.instance,
                  onCommand: (op, [v]) => VideoCtl.send(m.ctrl, op, v),
                  onExit: () => Navigator.of(context).maybePop(),
                  onRotate: () {
                    _land = !_land;
                    _apply();
                  },
                  topActions: [
                    VideoRoundButton(
                      icon: PhosphorIconsDuotone.stop,
                      onTap: () => MacroMini.instance.close(),
                    ),
                  ],
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}
