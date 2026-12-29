import 'dart:async';
import 'dart:convert';

import 'package:flutter_inappwebview/flutter_inappwebview.dart';

import '../../core/video_ctl.dart';
import 'web_state.dart';

/// Bấm bìa trong Tủ phim để xem tiếp: tự bấm nút "Xem phim" / nút Play của trang, video chạy được
/// thì phóng to bằng thanh điều khiển của app. Chỉ bấm hộ như người dùng bấm, video vẫn do trang phát.
/// Người dùng chạm vào trang là thôi ngay.
class AutoWatch {
  AutoWatch._();

  static const _life = Duration(seconds: 35);

  /// Video ngắn hơn mức này coi là quảng cáo, chưa phóng to.
  static const _minSeconds = 120;

  static void start(BrowserTab t, {required bool Function() isCurrent}) {
    stop(t);
    t.autoUntil = DateTime.now().add(_life);
    t.autoClicked.clear();
    t.autoTimer = Timer.periodic(const Duration(milliseconds: 1500), (_) => _tick(t, isCurrent));
  }

  static void stop(BrowserTab t) {
    t.autoTimer?.cancel();
    t.autoTimer = null;
    t.autoUntil = null;
  }

  static Future<void> _tick(BrowserTab t, bool Function() isCurrent) async {
    final until = t.autoUntil;
    // Sang tab khác rồi thì không tự phát nữa (khỏi kêu ở tab ẩn).
    if (until == null || DateTime.now().isAfter(until) || !isCurrent()) return stop(t);
    final c = t.controller;
    if (c == null || !t.url.startsWith('http')) return;
    // Tối đa 2 lần bấm nút (trang giới thiệu rồi trang xem), mỗi địa chỉ một lần.
    final click = t.autoClicked.length < 2 && !t.autoClicked.contains(t.url);
    try {
      final url = t.url;
      final r = await c.evaluateJavascript(source: '(function (CLICK) {$_watchButtonBody})($click)');
      if (t.autoUntil == null) return;
      if (r == 'user') return stop(t);
      if (r is String && r.startsWith('clicked')) {
        t.autoClicked.add(url);
      }
    } catch (_) {
      // Tab vừa đóng hoặc trang đang chuyển: lượt sau thử lại.
    }
  }

  /// Nhận báo cáo của video: phim đã chạy thì phóng to rồi thôi.
  static void onConsole(BrowserTab t, InAppWebViewController c, String message) {
    if (t.autoUntil == null || !message.startsWith(VideoCtl.vcPrefix)) return;
    try {
      final j = jsonDecode(message.substring(VideoCtl.vcPrefix.length)) as Map<String, dynamic>;
      final d = (j['d'] as num?)?.toDouble() ?? 0;
      if (j['p'] != true || d < _minSeconds) return;
    } catch (_) {
      return;
    }
    stop(t);
    VideoCtl.send(c, 'full');
  }
}

/// Thân hàm (tham số CLICK): bấm nút xem phim / nút play ở giữa trang nếu trang chưa có trình phát.
/// Trả về 'user' (người dùng đã chạm), 'video' / 'frame' (đã có trình phát), 'wait', 'none'
/// hoặc 'clicked:chữ trên nút'.
const String _watchButtonBody = r'''
  if (!window.__cwAW) {
    window.__cwAW = { touched: false };
    document.addEventListener('pointerdown', function (e) { if (e.isTrusted) window.__cwAW.touched = true; }, true);
  }
  if (window.__cwAW.touched) return 'user';
  if (document.readyState === 'loading') return 'wait';
  // Đã có trình phát: chỉ bảo đúng nó chạy, khung khác trên trang (quảng cáo) không bị chạm tới.
  function play(kind, frame) {
    if (!frame) window.postMessage({ __cwvc: 1, op: 'play' }, '*');
    else if (window.__cwSendTo) window.__cwSendTo(frame.contentWindow, { op: 'play' });
    return kind;
  }
  var vids = document.querySelectorAll('video');
  for (var i = 0; i < vids.length; i++) if (vids[i].getBoundingClientRect().width > innerWidth * 0.5) return play('video');
  // Trình phát nhúng: khung đủ rộng cho phóng to, không thì khung nằm ngang (quảng cáo thường gần vuông).
  // Khung YouTube trên trang giới thiệu thường chỉ là trailer: còn nút "Xem phim" thì bấm nút trước.
  var frs = document.querySelectorAll('iframe'), trailer = null, player = null, score = 0;
  for (var f = 0; f < frs.length; f++) {
    var el0 = frs[f], fr = el0.getBoundingClientRect();
    if (fr.height < 150 || fr.width < innerWidth * 0.6) continue;
    var full = el0.hasAttribute('allowfullscreen') || /fullscreen/.test(el0.getAttribute('allow') || '');
    if (!full && (fr.width < innerWidth * 0.8 || fr.width < fr.height * 1.3)) continue;
    if (/youtube(-nocookie)?\.com\/|youtu\.be\//i.test(el0.src)) { trailer = el0; continue; }
    var area0 = fr.width * fr.height + (full ? 1e9 : 0);
    if (area0 > score) { score = area0; player = el0; }
  }
  if (player) return play('frame', player);
  if (!CLICK) return trailer ? 'trailer' : 'wait';

  function site(x) {
    var p = x.split('.');
    if (p.length <= 2 || /^\d+$/.test(p[p.length - 1])) return x;
    var two = p[p.length - 2].length <= 3 && p[p.length - 1].length === 2;
    return p.slice(two ? -3 : -2).join('.');
  }
  function shown(el) {
    var r = el.getBoundingClientRect(), s = getComputedStyle(el);
    return r.width > 10 && r.height > 10 && s.visibility !== 'hidden' && s.display !== 'none' && +s.opacity > 0.1;
  }
  // Link sang trang khác tên miền thường là quảng cáo: không bấm.
  function outside(el) {
    var a = el.closest('a[href]');
    if (!a) return false;
    var raw = a.getAttribute('href') || '';
    if (!raw || raw.charAt(0) === '#' || /^javascript:/i.test(raw)) return false;
    return !/^https?:$/.test(a.protocol) || site(a.hostname) !== site(location.hostname);
  }
  var words = ['xem phim', 'xem ngay', 'xem online', 'xem full', 'watch now', 'play', 'watch', 'xem'];
  var els = document.querySelectorAll('a,button,[role=button],input[type=button],input[type=submit],[onclick],[class*=btn]');
  var best = null, rank = words.length, label = '';
  for (var j = 0; j < els.length; j++) {
    var el = els[j];
    var text = (el.innerText || el.value || el.getAttribute('aria-label') || el.title || '')
      .replace(/[▶►⏵]/g, '').replace(/\s+/g, ' ').trim().toLowerCase();
    var n = words.indexOf(text);
    if (n < 0 || n >= rank || !shown(el) || outside(el)) continue;
    best = el; rank = n; label = text;
  }
  // Không có nút chữ: tìm biểu tượng play ở giữa trang.
  if (!best) {
    var icons = document.querySelectorAll('[class*=play i],[id*=play i],[aria-label*=play i],[title*=play i],[aria-label*="phát" i]');
    var area = 0;
    for (var k = 0; k < icons.length; k++) {
      var p = icons[k], r = p.getBoundingClientRect();
      var cls = ((p.getAttribute('class') || '') + ' ' + (p.id || '')).toLowerCase();
      // "display", "playlist", "player-help"... không phải nút play.
      if (!/(^|[^a-z])play($|[^a-z])|(^|[^a-z])(ico|icon|btn|button|big)[-_]?play|play[-_]?(btn|button|icon|overlay)/.test(cls + ' ' +
          (p.getAttribute('aria-label') || '').toLowerCase() + ' ' + (p.title || '').toLowerCase())) continue;
      var mid = r.left + r.width / 2;
      if (r.width < 40 || r.height < 40 || mid < innerWidth * 0.2 || mid > innerWidth * 0.8) continue;
      if (!shown(p) || outside(p) || r.width * r.height <= area) continue;
      best = p; area = r.width * r.height; label = 'play';
    }
  }
  // Không có nút nào: khung YouTube chính là trình phát.
  if (!best) return trailer ? play('frame', trailer) : 'none';
  best.click();
  return 'clicked:' + label;
''';
