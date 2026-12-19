import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_inappwebview/flutter_inappwebview.dart';

import '../../core/bg_audio.dart';
import '../../core/theme/app_colors.dart';
import '../../core/video_ctl.dart';
import '../../core/widgets/mini_disc.dart';
import '../../core/widgets/video_overlay.dart';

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

  /// WebView dùng chung cho cửa sổ nổi và trang xem lớn.
  Widget webView() {
    return InAppWebView(
      key: ValueKey(keep),
      keepAlive: keep,
      initialUrlRequest: URLRequest(url: WebUri(embedUrl)),
      initialSettings: InAppWebViewSettings(
        javaScriptEnabled: true,
        allowBackgroundAudioPlaying: true,
        mediaPlaybackRequiresUserGesture: false,
        allowsInlineMediaPlayback: true,
        useShouldOverrideUrlLoading: true,
        supportMultipleWindows: false,
      ),
      onWebViewCreated: (c) {
        ctrl = c;
        BgAudio.instance.adopt(c);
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
      shouldOverrideUrlLoading: (c, a) async => NavigationActionPolicy.CANCEL,
      onCreateWindow: (c, a) async => false,
      onPermissionRequest: (c, r) async => PermissionResponse(
          resources: r.resources, action: PermissionResponseAction.DENY),
    );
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
  static const double _w = 200, _h = 113;
  Offset? _pos;
  bool _ctl = true;

  void _openFull() {
    final nav = appNavKey.currentState;
    if (nav == null) return;
    MacroMini.instance.setFull(true);
    nav.push(MaterialPageRoute<void>(builder: (_) => const MacroMiniFullPage()));
  }

  @override
  Widget build(BuildContext context) {
    final size = MediaQuery.sizeOf(context);
    final pad = MediaQuery.paddingOf(context);
    final pos = _pos ?? Offset(size.width - _w - 12, size.height - _h - 112 - pad.bottom);
    final m = MacroMini.instance;
    return Stack(
      children: [
        Positioned(
          left: pos.dx,
          top: pos.dy,
          width: _w,
          height: _h,
          child: Material(
            color: Colors.black,
            elevation: 10,
            borderRadius: BorderRadius.circular(12),
            clipBehavior: Clip.antiAlias,
            child: Stack(
              children: [
                Positioned.fill(child: m.webView()),
                Positioned.fill(
                  child: GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTap: () => setState(() => _ctl = !_ctl),
                    onDoubleTap: _openFull,
                    onPanUpdate: (d) => setState(() {
                      _pos = Offset(
                        (pos.dx + d.delta.dx).clamp(0.0, size.width - _w).toDouble(),
                        (pos.dy + d.delta.dy).clamp(pad.top, size.height - _h).toDouble(),
                      );
                    }),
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
                                color: AppColors.cobaltBlue,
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
                                      ? Icons.pause_rounded
                                      : Icons.play_arrow_rounded,
                                  size: 28,
                                  onTap: () => VideoCtl.send(m.ctrl, 'toggle'),
                                ),
                              ),
                              Positioned(
                                top: 4,
                                left: 4,
                                child: VideoRoundButton(
                                    icon: Icons.open_in_full_rounded,
                                    size: 15,
                                    pad: 5,
                                    onTap: _openFull),
                              ),
                              Positioned(
                                top: 4,
                                right: 4,
                                child: VideoRoundButton(
                                    icon: Icons.close_rounded,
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
              ],
            ),
          ),
        ),
      ],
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
                      icon: Icons.stop_rounded,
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
