import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter_inappwebview/flutter_inappwebview.dart';

/// Điều khiển video của trang bằng giao diện của app (kiểu trình phát riêng của Samsung Internet).
///
/// Cách làm: script chạy trong mọi khung của trang (kể cả iframe) thay "toàn màn hình" của
/// trang bằng toàn màn hình giả (CSS), nên video vẫn ở trong WebView và giữ nguyên phiên
/// của trang. Script báo thời gian, độ dài và trạng thái phát về app qua console; app vẽ
/// thanh điều khiển đè lên, nút bấm gửi lệnh ngược vào video qua postMessage.
class VideoCtl extends ChangeNotifier {
  VideoCtl._();
  static final VideoCtl instance = VideoCtl._();

  static const vcPrefix = '__cw:vc:';
  static const fsPrefix = '__cw:fs:';

  bool has = false;
  bool playing = false;
  double pos = 0;
  double dur = 0;
  double rate = 1;
  bool fullscreen = false;

  /// Xử lý một dòng console của trang. Trả true nếu là thông điệp của script này.
  /// [onFullscreen] được gọi khi trang vào hoặc thoát toàn màn hình giả.
  bool handle(String msg, void Function(bool on) onFullscreen) {
    if (msg.startsWith(fsPrefix)) {
      final on = msg.endsWith('1');
      fullscreen = on;
      if (!on) _clear();
      onFullscreen(on);
      notifyListeners();
      return true;
    }
    if (!msg.startsWith(vcPrefix)) return false;
    try {
      final j = jsonDecode(msg.substring(vcPrefix.length)) as Map<String, dynamic>;
      has = j['has'] == 1;
      if (has) {
        pos = (j['t'] as num?)?.toDouble() ?? 0;
        dur = (j['d'] as num?)?.toDouble() ?? 0;
        playing = j['p'] == true;
        rate = (j['r'] as num?)?.toDouble() ?? 1;
      }
      notifyListeners();
    } catch (_) {}
    return true;
  }

  void _clear() {
    has = false;
    playing = false;
    pos = 0;
    dur = 0;
  }

  void reset() {
    fullscreen = false;
    _clear();
    notifyListeners();
  }

  /// Gửi lệnh vào video của trang: play, pause, toggle, seek, by, rate, exit.
  static Future<void> send(InAppWebViewController? c, String op, [num? v]) async {
    if (c == null) return;
    final msg = jsonEncode({'op': op, if (v != null) 'v': v});
    try {
      await c.evaluateJavascript(
          source: 'window.__cwBroadcast && window.__cwBroadcast($msg);');
    } catch (_) {}
  }

  static const js = r'''
(function () {
  if (window.__cwVC) return;
  window.__cwVC = true;
  var isTop = (window.top === window);
  var fsEl = null, saved = [], htmlOv = '';
  function log(s) { try { console.log(s); } catch (e) {} }

  function mainVideo() {
    var best = null, area = -1;
    var list = document.querySelectorAll('video');
    for (var i = 0; i < list.length; i++) {
      var v = list[i];
      var ok = (v.duration === Infinity) || (isFinite(v.duration) && v.duration > 20);
      if (!ok) continue;
      var r = v.getBoundingClientRect();
      var a = r.width * r.height;
      if (a > area) { area = a; best = v; }
    }
    return best;
  }

  function put(n, css) {
    saved.push([n, n.getAttribute('style')]);
    var parts = css.split(';');
    for (var i = 0; i < parts.length; i++) {
      var kv = parts[i].split(':');
      if (kv.length === 2) n.style.setProperty(kv[0].trim(), kv[1].trim(), 'important');
    }
  }

  function fireChange() {
    ['fullscreenchange', 'webkitfullscreenchange'].forEach(function (n) {
      try { document.dispatchEvent(new Event(n)); } catch (e) {}
    });
  }

  function enterFake(el) {
    if (fsEl === el) return;
    if (fsEl) exitFake(true);
    fsEl = el; saved = [];
    htmlOv = document.documentElement.style.overflow;
    document.documentElement.style.overflow = 'hidden';
    put(el, 'position:fixed;top:0;left:0;width:100vw;height:100vh;max-width:none;max-height:none;margin:0;z-index:2147483646;background:#000;transform:none');
    for (var p = el.parentElement; p && p !== document.documentElement; p = p.parentElement) {
      put(p, 'transform:none;filter:none;contain:none;overflow:visible;perspective:none;backdrop-filter:none;clip-path:none;will-change:auto');
    }
    if (isTop) log('__cw:fs:1');
    else { try { window.parent.postMessage({ __cwfs: 'enter' }, '*'); } catch (e) {} }
    fireChange();
  }

  function exitFake(silent) {
    if (!fsEl) return;
    for (var i = saved.length - 1; i >= 0; i--) {
      var n = saved[i][0], old = saved[i][1];
      if (old === null) n.removeAttribute('style'); else n.setAttribute('style', old);
    }
    saved = []; fsEl = null;
    document.documentElement.style.overflow = htmlOv;
    if (isTop) log('__cw:fs:0');
    else { try { window.parent.postMessage({ __cwfs: 'exit' }, '*'); } catch (e) {} }
    if (!silent) fireChange();
  }

  function apply(m) {
    if (m.op === 'exit') { exitFake(); return; }
    var v = mainVideo();
    if (!v) return;
    try {
      if (m.op === 'play') v.play();
      else if (m.op === 'pause') v.pause();
      else if (m.op === 'toggle') { if (v.paused) v.play(); else v.pause(); }
      else if (m.op === 'seek') v.currentTime = m.v;
      else if (m.op === 'by') v.currentTime = Math.max(0, v.currentTime + m.v);
      else if (m.op === 'rate') v.playbackRate = m.v;
    } catch (e) {}
  }

  window.addEventListener('message', function (e) {
    var d = e.data;
    if (!d || typeof d !== 'object') return;
    if (d.__cwvc) { apply(d); return; }
    if (d.__cwfs === 'enter' || d.__cwfs === 'exit') {
      var frs = document.getElementsByTagName('iframe');
      for (var i = 0; i < frs.length; i++) {
        if (frs[i].contentWindow === e.source) {
          if (d.__cwfs === 'enter') enterFake(frs[i]); else exitFake();
          return;
        }
      }
    }
  }, false);

  function bc(win, msg, depth) {
    try { win.postMessage(msg, '*'); } catch (e) {}
    try {
      for (var i = 0; i < win.frames.length && depth < 6; i++) bc(win.frames[i], msg, depth + 1);
    } catch (e) {}
  }
  window.__cwBroadcast = function (m) { m.__cwvc = 1; bc(window, m, 0); };

  // Thay toàn màn hình của trang bằng toàn màn hình giả.
  try {
    var rf = function () { enterFake(this); return Promise.resolve(); };
    var ef = function () { exitFake(); return Promise.resolve(); };
    ['requestFullscreen', 'webkitRequestFullscreen', 'webkitRequestFullScreen', 'mozRequestFullScreen']
      .forEach(function (n) { try { Element.prototype[n] = rf; } catch (e) {} });
    ['exitFullscreen', 'webkitExitFullscreen', 'webkitCancelFullScreen', 'mozCancelFullScreen']
      .forEach(function (n) { try { Document.prototype[n] = ef; } catch (e) {} });
    ['fullscreenElement', 'webkitFullscreenElement', 'webkitCurrentFullScreenElement']
      .forEach(function (n) {
        try { Object.defineProperty(Document.prototype, n, { get: function () { return fsEl; }, configurable: true }); } catch (e) {}
      });
    ['fullscreenEnabled', 'webkitFullscreenEnabled']
      .forEach(function (n) {
        try { Object.defineProperty(Document.prototype, n, { get: function () { return true; }, configurable: true }); } catch (e) {}
      });
    HTMLVideoElement.prototype.webkitEnterFullscreen = function () { enterFake(this); };
    HTMLVideoElement.prototype.webkitExitFullscreen = function () { exitFake(); };
  } catch (e) {}

  var was = false;
  setInterval(function () {
    var v = mainVideo();
    if (!v) {
      if (was) { was = false; log('__cw:vc:' + JSON.stringify({ has: 0 })); }
      return;
    }
    was = true;
    log('__cw:vc:' + JSON.stringify({
      has: 1,
      t: v.currentTime || 0,
      d: isFinite(v.duration) ? v.duration : 0,
      p: !v.paused,
      r: v.playbackRate
    }));
  }, 500);
})();
''';
}
