import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_inappwebview/flutter_inappwebview.dart';
import 'package:phosphor_flutter/phosphor_flutter.dart';

import '../../../core/bg_audio.dart';
import '../../../core/widgets/glass.dart';
import '../music_player.dart';

/// Bài đang phát trên một trang nhạc: hiện khung nổi trong app và thông báo để điều khiển từ ngoài.
/// YouTube Music không cho phát nền: thông báo chỉ có khi app đang mở; rời app thì tạm dừng,
/// để không bao giờ có tiếng phát ngầm mà không có thông báo.
class WebNow extends ChangeNotifier with WidgetsBindingObserver {
  WebNow._() {
    WidgetsBinding.instance.addObserver(this);
    MusicPlayer.instance.addListener(_onLibrary);
  }
  static final WebNow instance = WebNow._();

  static const prefix = '__cwm:';

  InAppWebViewController? _c;
  bool _bgOk = true; // nguồn này có được phát khi rời app không
  bool _hidden = false; // app đã khuất hẳn (kéo bảng thông báo chưa tính)
  bool _background = false;
  Timer? _keep;

  bool _libWas = false;
  String title = '', artist = '', art = '';
  bool playing = false;
  bool get active => _c != null;
  int _pos = 0, _dur = 0;

  void onMessage(InAppWebViewController c, String platform, String msg) {
    if (!msg.startsWith(prefix)) return;
    final Map<String, dynamic> j;
    try {
      j = jsonDecode(msg.substring(prefix.length)) as Map<String, dynamic>;
    } catch (_) {
      return;
    }
    final on = j['p'] == true;
    if (!on && !identical(c, _c)) return;
    if (on && !identical(c, _c)) {
      _js('pause()'); // trang trước nhường chỗ
    }
    _c = c;
    _bgOk = platform != 'ytmusic';
    playing = on;
    title = '${j['t'] ?? ''}';
    artist = '${j['a'] ?? ''}';
    art = '${j['i'] ?? ''}';
    _pos = (((j['pos'] as num?) ?? 0) * 1000).round();
    _dur = (((j['d'] as num?) ?? 0) * 1000).round();
    _libWas = MusicPlayer.instance.playing;
    if (on && _libWas) unawaited(MusicPlayer.instance.pause());
    if (_hidden && !_bgOk) {
      if (on) _js('pause()');
    } else {
      _notice();
    }
    _syncKeep();
    notifyListeners();
  }

  void _notice() {
    BgAudio.instance.external = _onAction;
    BgAudio.instance.onWebAudio = close;
    BgAudio.instance.showExternal(
        artist.isEmpty ? title : '$title · $artist', playing, _pos, _dur, skip: true);
  }

  void _dropNotice() {
    BgAudio.instance.external = null;
    unawaited(BgAudio.instance.stopExternal());
  }

  // Nhạc trong thư viện bắt đầu phát thì trang web dừng lại.
  void _onLibrary() {
    final now = MusicPlayer.instance.playing;
    final started = now && !_libWas; // chỉ tính lúc thư viện vừa bấm phát
    _libWas = now;
    if (active && started) {
      _js('pause()');
      _clear();
    }
  }

  Future<void> _js(String call) async {
    try {
      await _c?.evaluateJavascript(source: 'window.__cwm && window.__cwm.$call;');
    } catch (_) {}
  }

  Future<void> toggle() => _js('toggle()');
  Future<void> next() => _js('next()');
  Future<void> prev() => _js('prev()');

  Future<void> _onAction(String a) async {
    if (a == 'toggle') {
      await toggle();
    } else if (a == 'back') {
      await prev();
    } else if (a == 'fwd') {
      await next();
    } else if (a.startsWith('seek:')) {
      await _js('seek(${(int.tryParse(a.substring(5)) ?? 0) / 1000})');
    } else if (a == 'stop') {
      close();
    }
  }

  /// Tắt hẳn: dừng trang, bỏ khung nổi và thông báo.
  void close() {
    _js('pause()');
    _dropNotice();
    _clear();
  }

  void _clear() {
    _c = null;
    playing = false;
    _syncKeep();
    notifyListeners();
  }

  // Ở nền mà đang phát: đánh thức lại WebView để trang chuyển được sang bài sau.
  void _syncKeep() {
    if (!(_background && playing && _bgOk)) {
      _keep?.cancel();
      _keep = null;
      return;
    }
    _keep ??= Timer.periodic(const Duration(seconds: 2), (_) async {
      try {
        await _c?.resume();
        await _c?.resumeTimers();
      } catch (_) {}
    });
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    _background = state != AppLifecycleState.resumed;
    final hidden = state == AppLifecycleState.paused || state == AppLifecycleState.hidden;
    if (active && !_bgOk && hidden != _hidden) {
      if (hidden) {
        _js('pause()');
        playing = false;
        _dropNotice();
        notifyListeners();
      } else if (state != AppLifecycleState.detached) {
        _notice();
      }
    }
    _hidden = hidden;
    _syncKeep();
  }

  /// Chạy từ đầu trang: theo dõi trình phát của trang (kể cả `new Audio()` không nằm trong trang)
  /// và thông tin bài mà trang khai cho hệ thống.
  static const js = r'''
(function () {
  if (window.__cwm) return;
  var list = [], handlers = {}, cur = null, timer = null;
  try {
    if (!('mediaSession' in navigator)) {
      var stub = { metadata: null, playbackState: 'none', setActionHandler: function () {}, setPositionState: function () {} };
      Object.defineProperty(navigator, 'mediaSession', { configurable: true, get: function () { return stub; } });
      if (!window.MediaMetadata) window.MediaMetadata = function (d) { for (var k in (d || {})) this[k] = d[k]; };
    }
    var ms = navigator.mediaSession, set = ms.setActionHandler.bind(ms);
    ms.setActionHandler = function (a, f) { handlers[a] = f; try { set(a, f); } catch (e) {} };
  } catch (e) {}
  function real(m) { return !m.muted && m.volume > 0 && (!isFinite(m.duration) || m.duration > 45); }
  function send() {
    var m = cur;
    if (!m || !real(m)) return;
    var md = (navigator.mediaSession && navigator.mediaSession.metadata) || {};
    var art = md.artwork && md.artwork.length ? md.artwork[md.artwork.length - 1].src : '';
    if (!art) { var og = document.querySelector('meta[property="og:image"]'); if (og) art = og.content; }
    console.log('__cwm:' + JSON.stringify({ p: !m.paused && !m.ended, t: md.title || document.title,
      a: md.artist || '', i: art, pos: m.currentTime || 0, d: isFinite(m.duration) ? m.duration : 0 }));
  }
  function add(m) {
    if (list.indexOf(m) >= 0) return;
    list.push(m);
    ['playing', 'pause', 'ended', 'loadedmetadata'].forEach(function (n) {
      m.addEventListener(n, function () {
        if (n === 'playing') cur = m;
        setTimeout(send, 300);
        if (!timer) timer = setInterval(function () { if (cur && !cur.paused) send(); }, 5000);
      });
    });
  }
  var play = HTMLMediaElement.prototype.play;
  HTMLMediaElement.prototype.play = function () { add(this); return play.apply(this, arguments); };
  document.addEventListener('playing', function (e) {
    if (e.target instanceof HTMLMediaElement) { add(e.target); cur = e.target; setTimeout(send, 300); }
  }, true);
  function skip(action, selectors) {
    if (handlers[action]) { handlers[action]({ action: action }); return; }
    var b = document.querySelector(selectors);
    if (b) (b.closest('button') || b).click();
  }
  window.__cwm = {
    toggle: function () { if (cur) { if (cur.paused) cur.play(); else cur.pause(); } },
    pause: function () { list.forEach(function (m) { try { m.pause(); } catch (e) {} }); },
    seek: function (t) { if (cur) cur.currentTime = t; },
    next: function () { skip('nexttrack', '[data-testid="control-button-skip-forward"],[aria-label*="Next" i],[aria-label*="Bài tiếp" i],.ic-next,.btn-next,[class*="btn-next" i]'); },
    prev: function () { skip('previoustrack', '[data-testid="control-button-skip-back"],[aria-label*="Previous" i],[aria-label*="Bài trước" i],.ic-pre,.btn-prev,[class*="btn-prev" i]'); }
  };
})();
''';
}

/// Khung nhạc nổi của trang web: ảnh, tên bài, lùi / phát / tới, tắt.
class WebNowCard extends StatelessWidget {
  const WebNowCard({super.key});

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final n = WebNow.instance;
    return ListenableBuilder(
      listenable: n,
      builder: (context, _) {
        if (!n.active) return const SizedBox.shrink();
        Widget btn(PhosphorDuotoneIconData i, VoidCallback f, [double size = 26]) => GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: f,
              child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 6),
                  child: PhosphorIcon(i, size: size, color: cs.onSurface)),
            );
        final note = PhosphorIcon(PhosphorIconsDuotone.musicNote, color: cs.primary);
        // Vuốt ngang để tắt và cất thanh nhạc.
        return Dismissible(
          key: const ValueKey('webnow'),
          confirmDismiss: (_) async {
            n.close();
            return false;
          },
          child: GlassBox(
          radius: 22,
          blur: 0,
          density: 1.08,
          padding: const EdgeInsets.fromLTRB(8, 4, 6, 4),
          child: Row(children: [
            ClipRRect(
              borderRadius: BorderRadius.circular(12),
              child: SizedBox(
                width: 40,
                height: 40,
                child: n.art.startsWith('http')
                    ? Image.network(n.art,
                        fit: BoxFit.cover, cacheWidth: 120, errorBuilder: (_, __, ___) => note)
                    : note,
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(n.title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w800)),
                  if (n.artist.isNotEmpty)
                    Text(n.artist,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(fontSize: 11.5, color: cs.onSurface.withValues(alpha: 0.7))),
                ],
              ),
            ),
            btn(PhosphorIconsDuotone.skipBack, n.prev),
            btn(n.playing ? PhosphorIconsDuotone.pauseCircle : PhosphorIconsDuotone.playCircle, n.toggle, 34),
            btn(PhosphorIconsDuotone.skipForward, n.next),
            btn(PhosphorIconsDuotone.x, n.close, 20),
          ]),
        ));
      },
    );
  }
}
