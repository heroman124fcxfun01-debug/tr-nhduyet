import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_inappwebview/flutter_inappwebview.dart';

/// Nghe nền cho tiếng của trang web (YouTube...): trang báo "đang phát" qua console,
/// app bật dịch vụ chạy nền kèm thông báo có nút, và giữ WebView không bị ngưng.
// [KOTLIN-IOS-3] dịch vụ nền nằm ở android_native/BgAudio.kt
class BgAudio with WidgetsBindingObserver {
  BgAudio._();
  static final BgAudio instance = BgAudio._();

  static const _ch = MethodChannel('cubix/bgaudio');
  static const prefix = '__cw:media:';

  /// Bật/tắt do người dùng (đặt từ WebState).
  bool enabled = true;

  InAppWebViewController? _ctrl;

  /// Cùng một khung web hay không. Gói webview đưa một đối tượng điều khiển ở onWebViewCreated và một
  /// đối tượng khác ở các sự kiện của cùng khung đó, nên phải so phần lõi (platform), không so đối tượng.
  static bool _same(InAppWebViewController? a, InAppWebViewController? b) =>
      a != null && b != null && identical(a.platform, b.platform);
  String _title = '';
  bool _playing = false;
  bool _active = false;
  bool _asked = false;
  bool _background = false;
  Timer? _keep;
  Timer? _idle;
  Timer? _tick;
  // Người dùng đang muốn phát: nếu hệ thống tự dừng lúc ở nền thì phát lại.
  bool _want = false;
  int _retry = 0;

  /// Trình phát nhạc riêng của mục Music mượn thông báo nền này: khi có, các nút trên thông báo
  /// (phát/dừng, tua, tắt) chuyển cho nó thay vì cho trang web.
  Future<void> Function(String action)? external;

  /// Gọi khi một trang web bắt đầu phát tiếng, để trình phát nhạc nhường chỗ.
  VoidCallback? onWebAudio;
  bool _askedExt = false;

  /// Hiện/cập nhật thông báo nền cho trình phát nhạc.
  Future<void> showExternal(String title, bool playing, int pos, int dur, {bool skip = false}) async {
    try {
      if (!_askedExt) {
        _askedExt = true;
        await _ch.invokeMethod('requestNotif');
      }
      await _ch.invokeMethod('show',
          {'title': title, 'playing': playing, 'pos': pos, 'dur': dur, 'skip': skip});
    } catch (_) {}
  }

  Future<void> stopExternal() async {
    try {
      await _ch.invokeMethod('stop');
    } catch (_) {}
  }

  void init() {
    WidgetsBinding.instance.addObserver(this);
    _ch.setMethodCallHandler((call) async {
      if (call.method != 'action') return;
      final a = '${call.arguments}';
      final ex = external;
      if (ex != null) {
        await ex(a);
        return;
      }
      if (a == 'toggle') {
        await _toggle();
      } else if (a == 'back') {
        await _skip(-10);
      } else if (a == 'fwd') {
        await _skip(10);
      } else if (a.startsWith('seek:')) {
        final ms = int.tryParse(a.substring(5)) ?? 0;
        await _seekTo(ms / 1000);
      } else if (a == 'stop') {
        await _pause();
        _shutdown(native: false);
      }
    });
  }

  /// Nhận tin từ trang: `__cw:media:play` hoặc `__cw:media:pause`.
  Future<void> onMessage(InAppWebViewController c, String msg) async {
    if (!msg.startsWith(prefix) || !enabled) return;
    final playing = msg.substring(prefix.length) == 'play';
    if (playing && external != null) {
      // Trang web bắt đầu phát tiếng: nhạc trong app nhường chỗ.
      final h = onWebAudio;
      external = null;
      if (h != null) h();
    }
    if (!playing && !_same(_ctrl, c)) return;
    _ctrl = c;
    if (playing) {
      _want = true;
      _retry = 0;
    } else if (_background && _want && _active && _retry < 6) {
      // Hệ thống tự dừng khi app xuống nền: phát lại, không coi là người dùng dừng.
      _retry++;
      Timer(const Duration(milliseconds: 500), () => _replay());
      return;
    } else {
      _want = false;
    }
    try {
      final t = await c.getTitle();
      if (t != null && t.trim().isNotEmpty) _title = t.trim();
    } catch (_) {}
    _playing = playing;
    _idle?.cancel();
    if (playing) {
      if (!_asked) {
        _asked = true;
        unawaited(_ch.invokeMethod('requestNotif'));
      }
      await _show();
      _active = true;
    } else if (_active) {
      await _show();
      // Dừng quá lâu thì tắt dịch vụ để khỏi chạy ngầm (dịch vụ Android cũng tự tắt sau 3 phút).
      _idle = Timer(const Duration(minutes: 3), () => _shutdown());
    }
    _syncKeep();
  }

  Future<void> _show() async {
    var pos = 0, dur = 0;
    try {
      final r = '${await _ctrl?.evaluateJavascript(source: _posJs)}'.split('|');
      if (r.length == 2) {
        pos = ((double.tryParse(r[0]) ?? 0) * 1000).round();
        dur = ((double.tryParse(r[1]) ?? 0) * 1000).round();
      }
    } catch (_) {}
    try {
      await _ch.invokeMethod('show',
          {'title': _title, 'playing': _playing, 'pos': pos, 'dur': dur});
    } catch (_) {}
  }

  // Đọc vị trí / độ dài của video chính (độ dài 0 nếu là phát trực tiếp).
  static const _posJs = r'''
(function () {
  var m = [].slice.call(document.querySelectorAll('video,audio'));
  var t = m.filter(function (v) { return !v.paused && v.readyState > 0; })[0] ||
          m.filter(function (v) { return v.readyState > 0 && (!isFinite(v.duration) || v.duration > 45); })[0] || m[0];
  if (!t) return '0|0';
  return (t.currentTime || 0) + '|' + (isFinite(t.duration) ? t.duration : 0);
})()
''';

  Future<void> _skip(int sec) async {
    try {
      await _ctrl?.evaluateJavascript(source: '''
(function () {
  var m = [].slice.call(document.querySelectorAll('video,audio'));
  var t = m.filter(function (v) { return v.readyState > 0 && (!isFinite(v.duration) || v.duration > 45); })[0];
  if (t) t.currentTime = Math.max(0, t.currentTime + ($sec));
})()
''');
    } catch (_) {}
    await _show();
  }

  Future<void> _seekTo(double sec) async {
    try {
      await _ctrl?.evaluateJavascript(source: '''
(function () {
  var m = [].slice.call(document.querySelectorAll('video,audio'));
  var t = m.filter(function (v) { return v.readyState > 0 && (!isFinite(v.duration) || v.duration > 45); })[0];
  if (t) t.currentTime = $sec;
})()
''');
    } catch (_) {}
    await _show();
  }

  void _shutdown({bool native = true}) {
    _active = false;
    _playing = false;
    _idle?.cancel();
    _keep?.cancel();
    _keep = null;
    _tick?.cancel();
    _tick = null;
    if (native) {
      unawaited(_ch.invokeMethod('stop').catchError((_) => null));
    }
  }

  static const _toggleJs = r'''
(function () {
  var m = [].slice.call(document.querySelectorAll('video,audio'));
  var on = m.filter(function (v) { return !v.paused && !v.ended; });
  if (on.length) { window.__ytpAllow = Date.now(); on.forEach(function (v) { v.pause(); }); return 'paused'; }
  var t = m.filter(function (v) { return v.readyState > 0; })[0] || m[0];
  if (t) { t.play(); return 'playing'; }
  return 'none';
})()
''';

  static const _playJs = r'''
(function () {
  var m = [].slice.call(document.querySelectorAll('video,audio'));
  var t = m.filter(function (v) { return v.readyState > 0 && (!isFinite(v.duration) || v.duration > 45); })[0];
  if (t && t.paused) { var p = t.play(); if (p && p.catch) p.catch(function () {}); }
})()
''';

  Future<void> _replay() async {
    if (!_want || !_active) return;
    try {
      await _ctrl?.resume();
      await _ctrl?.resumeTimers();
      await _ctrl?.evaluateJavascript(source: _playJs);
    } catch (_) {}
  }

  /// Một WebView khác (cùng trang đang phát) nhận lại quyền điều khiển nghe nền.
  void adopt(InAppWebViewController c) {
    if (_active) _ctrl = c;
  }

  /// Trang trong khung [c] vừa được thay bằng trang khác: tiếng cũ không còn (trang cũ không kịp báo
  /// dừng) nên bỏ thông báo. Đang ở nền thì để yên, trang mới còn có thể phát tiếp.
  void pageGone(InAppWebViewController c) {
    if (!_background) release(c);
  }

  /// Màn hình xem phim rời đi: tắt nghe nền nếu là của WebView này.
  void release(InAppWebViewController? c) {
    if (_same(_ctrl, c)) {
      _want = false;
      _shutdown();
      _ctrl = null;
    }
  }

  Future<void> _toggle() async {
    try {
      final r = await _ctrl?.evaluateJavascript(source: _toggleJs);
      _want = '$r'.contains('playing');
    } catch (_) {}
  }

  Future<void> _pause() async {
    _want = false;
    try {
      await _ctrl?.evaluateJavascript(
          source:
              "window.__ytpAllow=Date.now();document.querySelectorAll('video,audio').forEach(function(v){v.pause();})");
    } catch (_) {}
  }

  /// Ở nền mà đang phát: cứ vài giây đánh thức lại WebView và bộ đếm giờ của nó.
  void _syncKeep() {
    // Cứ 5 giây chỉnh lại vị trí trên thông báo cho khớp (hệ thống tự chạy thanh giữa hai lần).
    if (_active && _playing) {
      _tick ??= Timer.periodic(const Duration(seconds: 5), (_) => _show());
    } else {
      _tick?.cancel();
      _tick = null;
    }
    final need = _active && _playing && _background;
    if (!need) {
      _keep?.cancel();
      _keep = null;
      return;
    }
    _keep ??= Timer.periodic(const Duration(seconds: 2), (_) async {
      final c = _ctrl;
      if (c == null) return;
      try {
        await c.resume();
        await c.resumeTimers();
      } catch (_) {}
    });
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    _background = state == AppLifecycleState.paused ||
        state == AppLifecycleState.hidden ||
        state == AppLifecycleState.inactive;
    if (_background) {
      final c = _ctrl;
      if (_active && _playing && c != null) {
        c.resume().catchError((_) {});
        c.resumeTimers().catchError((_) {});
      }
      if (_active && _want) {
        _retry = 0;
        Timer(const Duration(milliseconds: 900), () => _replay());
      }
    }
    _syncKeep();
  }

  /// Script chạy trong trang: giả là trang luôn hiện, và báo khi có âm thanh phát/dừng.
  static const js = r'''
(function () {
  if (window.__cwBgInstalled) return;
  window.__cwBgInstalled = true;
  try {
    Object.defineProperty(Document.prototype, 'hidden', { configurable: true, get: function () { return false; } });
    Object.defineProperty(Document.prototype, 'visibilityState', { configurable: true, get: function () { return 'visible'; } });
    Object.defineProperty(Document.prototype, 'webkitHidden', { configurable: true, get: function () { return false; } });
    Object.defineProperty(Document.prototype, 'webkitVisibilityState', { configurable: true, get: function () { return 'visible'; } });
    document.hasFocus = function () { return true; };
  } catch (e) {}
  ['visibilitychange', 'webkitvisibilitychange', 'pagehide', 'blur'].forEach(function (n) {
    window.addEventListener(n, function (e) { e.stopImmediatePropagation(); }, true);
    document.addEventListener(n, function (e) { e.stopImmediatePropagation(); }, true);
  });
  function real(v) {
    return !v.muted && v.volume > 0 && (!isFinite(v.duration) || v.duration > 45);
  }
  function anyPlaying() {
    var m = document.querySelectorAll('video,audio');
    for (var i = 0; i < m.length; i++) {
      if (!m[i].paused && !m[i].ended && real(m[i])) return true;
    }
    return false;
  }
  var last = '';
  function report(s) {
    if (s === last) return;
    last = s;
    console.log('__cw:media:' + s);
  }
  ['playing', 'play'].forEach(function (n) {
    document.addEventListener(n, function (e) {
      var v = e.target;
      if (v && v.tagName && /VIDEO|AUDIO/.test(v.tagName) && real(v)) report('play');
    }, true);
  });
  ['pause', 'ended', 'emptied'].forEach(function (n) {
    document.addEventListener(n, function (e) {
      setTimeout(function () { if (!anyPlaying()) report('pause'); }, 300);
    }, true);
  });
})();
''';
}
