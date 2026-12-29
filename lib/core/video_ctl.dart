import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter_inappwebview/flutter_inappwebview.dart';
import 'package:shared_preferences/shared_preferences.dart';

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
  static const learnPrefix = '__cw:learn:';

  /// Nút phóng to đã dạy cho từng trình phát: tên miền của khung chứa video → bộ chọn CSS.
  /// (Mỗi site một kiểu, nên để người dùng chỉ một lần rồi app nhớ và tự bấm.)
  static final Map<String, String> profiles = {};
  static const _prefKey = 'vc_profiles_v1';

  /// Tự phóng to khi video bắt đầu phát (tìm nút phóng to của trang, hoặc phóng thẳng video).
  static bool auto = true;

  static Future<void> setAuto(bool v) async {
    auto = v;
    final p = await SharedPreferences.getInstance();
    await p.setBool('vc_auto', v);
  }

  static Future<void> loadProfiles() async {
    try {
      final p = await SharedPreferences.getInstance();
      auto = p.getBool('vc_auto') ?? true;
      final raw = p.getString(_prefKey);
      if (raw == null) return;
      final m = jsonDecode(raw) as Map<String, dynamic>;
      profiles
        ..clear()
        ..addAll({for (final e in m.entries) e.key: '${e.value}'});
    } catch (_) {}
  }

  static Future<void> _saveProfiles() async {
    final p = await SharedPreferences.getInstance();
    await p.setString(_prefKey, jsonEncode(profiles));
  }

  static Future<void> forget() async {
    profiles.clear();
    await _saveProfiles();
  }

  /// Mã chèn vào trang: kèm các nút phóng to đã dạy.
  static String get source =>
      'window.__cwProf = ${jsonEncode(profiles)};\nwindow.__cwAuto = $auto;\n$js';

  /// Bắt đầu chế độ dạy: lần chạm kế tiếp của người dùng lên trang được ghi lại làm nút phóng to.
  /// Đang ở chế độ dạy (do người dùng vừa bấm): cho nhận nút từ khung con (trình phát nằm trong iframe khác tên miền).
  static bool learnOn = false;

  /// Trạng thái hiển thị của chế độ dạy (null: không dạy). Bảng LearnBanner đọc giá trị này.
  static final ValueNotifier<String?> learnState = ValueNotifier<String?>(null);
  static bool learnDone = false;
  static int _learnTaps = 0;
  static Timer? _learnTimer;

  static void _setLearn(String msg) {
    learnState.value = 'Số cú chạm app nhận được: $_learnTaps\n$msg';
  }

  static Future<void> startLearn(InAppWebViewController? c) {
    learnOn = true;
    learnDone = false;
    _learnTaps = 0;
    _setLearn('Bước 1: chạm giữa video cho hiện thanh nút.\nBước 2: chạm đúng nút toàn màn hình.');
    _learnTimer?.cancel();
    _learnTimer = Timer(const Duration(seconds: 70), () {
      if (!learnOn) return;
      learnOn = false;
      send(c, 'learn', 0);
      _setLearn(_learnTaps == 0
          ? 'HẾT GIỜ: trang không báo cú chạm nào về app. Bấm ✕ rồi thử lại.'
          : 'HẾT GIỜ: chưa nhận được nút phóng to nào. Bấm ✕ rồi thử lại.');
    });
    return send(c, 'learn', 1);
  }

  static Future<void> stopLearn(InAppWebViewController? c) {
    learnOn = false;
    learnDone = false;
    _learnTimer?.cancel();
    learnState.value = null;
    return send(c, 'learn', 0);
  }

  bool has = false;
  bool playing = false;
  double pos = 0;
  double dur = 0;
  double rate = 1;
  bool fullscreen = false;

  /// Tăng mỗi khi người dùng chạm vào trang lúc toàn màn hình (để thanh app hiện lại).
  int tapTick = 0;

  /// Xử lý một dòng console của trang. Trả true nếu là thông điệp của script này.
  /// [onFullscreen] được gọi khi trang vào hoặc thoát toàn màn hình giả.
  bool handle(String msg, void Function(bool on) onFullscreen,
      {void Function(String host, String sel)? onLearned,
      void Function(String note)? onLearnNote,
      InAppWebViewController? controller}) {
    if (msg.startsWith(learnPrefix)) {
      try {
        final j = jsonDecode(msg.substring(learnPrefix.length)) as Map<String, dynamic>;
        final host = '${j['host']}', sel = '${j['sel']}';
        // Chống trang giả tin nhắn: chỉ nhận khi đúng host của trang đang mở, gọn và không quá nhiều mục.
        final valid = host.isNotEmpty &&
            sel.isNotEmpty &&
            sel.length <= 300 &&
            host.length <= 120 &&
            (profiles.length < 300 || profiles.containsKey(host));
        if (valid && controller != null) {
          controller.getUrl().then((u) {
            final h = u?.host ?? '';
            if (!learnOn && h != host && h != 'www.$host' && 'www.$h' != host) return;
            learnOn = false;
            learnDone = true;
            _learnTimer?.cancel();
            _setLearn('✓ ĐÃ NHỚ nút phóng to của $host. Lần sau app tự bấm. Bấm "Xong".');
            profiles[host] = sel;
            _saveProfiles();
            // Tắt chế độ dạy ở mọi khung và báo các khung biết nút mới.
            send(controller, 'learn', 0);
            sendMap(controller, {'op': 'prof', 'host': host, 'sel': sel});
            onLearned?.call(host, sel);
          });
        }
      } catch (_) {}
      return true;
    }
    if (msg.startsWith('__cw:lt:')) {
      if (learnOn) {
        if (msg.endsWith('any')) {
          _learnTaps++;
          _setLearn('Đã nhận cú chạm thứ $_learnTaps. Chạm tiếp vào nút toàn màn hình nếu chưa phải.');
        } else if (msg.endsWith('big')) {
          _setLearn('Cú chạm vừa rồi vào video/vùng rộng, chưa phải nút. Giờ chạm đúng nút toàn màn hình (nhỏ).');
        } else {
          _setLearn('Đã nhận cú chạm vào nút, đang ghi nhớ...');
        }
      }
      return true;
    }
    if (msg == '__cw:tap') {
      tapTick++;
      notifyListeners();
      return true;
    }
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
      final id = '${j['i'] ?? ''}';
      final score = (j['s'] as num?)?.toInt() ?? 0;
      final now = DateTime.now().millisecondsSinceEpoch;
      final isOwner = id == _owner;
      if (!isOwner) {
        if (j['has'] != 1) return true; // khung không có video thì không được xóa trạng thái
        if (_owner != null && now - _ownerAt < 1500 && score <= _ownerScore) return true;
        _owner = id;
      }
      _ownerAt = now;
      _ownerScore = j['has'] == 1 ? score : -1;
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

  // Trang có nhiều khung/nhiều video cùng báo về: chỉ nghe một khung (khung đang toàn màn hình, hoặc đang phát),
  // không thì thanh điều khiển nhấp nháy vì hai nguồn giành nhau.
  String? _owner;
  int _ownerAt = 0;
  int _ownerScore = -1;

  void _clear() {
    _owner = null;
    _ownerScore = -1;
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

  static Future<void> sendMap(InAppWebViewController? c, Map<String, Object?> m) async {
    if (c == null) return;
    try {
      await c.evaluateJavascript(
          source: 'window.__cwBroadcast && window.__cwBroadcast(${jsonEncode(m)});');
    } catch (_) {}
  }

  /// Gửi lệnh vào video của trang: play, pause, toggle, seek, by, rate, exit, learn.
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
  var learning = false;
  var learnedPressed = false, holdFull = 0, startTries = 0;
  var prof = window.__cwProf || {};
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

  var mo = null, moBusy = false, styleEl = null;
  // Ẩn mọi phần tử khác của trang (đầu trang, chân trang, danh sách tập, thanh điều khiển của trình phát...),
  // chỉ giữ chuỗi từ video lên gốc. Chạy lại mỗi khi trang thêm phần tử mới.
  function hideOthers() {
    if (!fsEl) return;
    var anchor = fsEl;
    if (fsEl.tagName !== 'VIDEO' && fsEl.querySelector) {
      var inner = fsEl.querySelector('video');
      if (inner) anchor = inner;
    }
    for (var n = anchor; n && n !== document.documentElement; n = n.parentElement) {
      var par = n.parentElement;
      if (!par || par === document.documentElement) break;
      for (var k = 0; k < par.children.length; k++) {
        var sib = par.children[k];
        if (sib === n || sib.hasAttribute('data-cwh')) continue;
        if (/^(SCRIPT|STYLE|LINK|META|NOSCRIPT|SOURCE|TRACK)$/.test(sib.tagName)) continue;
        sib.setAttribute('data-cwh', '1');
        put(sib, 'display:none');
      }
    }
  }

  function enterFake(el) {
    if (fsEl === el) return;
    if (fsEl) exitFake(true);
    fsEl = el; saved = [];
    htmlOv = document.documentElement.style.overflow;
    document.documentElement.style.overflow = 'hidden';
    put(el, 'position:fixed;top:0;left:0;width:100vw;height:100vh;max-width:none;max-height:none;margin:0;z-index:2147483646;background:#000;transform:none');
    hideOthers();
    try {
      mo = new MutationObserver(function () {
        if (moBusy) return;
        moBusy = true;
        setTimeout(function () { moBusy = false; hideOthers(); }, 120);
      });
      mo.observe(document.documentElement, { childList: true, subtree: true });
    } catch (e) {}
    try {
      styleEl = document.createElement('style');
      styleEl.textContent = 'video::-webkit-media-controls,video::-webkit-media-controls-enclosure,video::-webkit-media-controls-panel{display:none!important;opacity:0!important}';
      (document.head || document.documentElement).appendChild(styleEl);
    } catch (e) {}
    for (var p = el.parentElement; p && p !== document.documentElement; p = p.parentElement) {
      put(p, 'transform:none;filter:none;contain:none;overflow:visible;perspective:none;backdrop-filter:none;clip-path:none;will-change:auto');
    }
    if (isTop) log('__cw:fs:1');
    else { try { window.parent.postMessage({ __cwfs: 'enter' }, '*'); } catch (e) {} }
    fireChange();
    setTimeout(function () { checkShown(0, el); }, 700);
    setTimeout(function () { checkShown(0, el); }, 2500);
  }

  // Chống màn đen: nếu giữa màn hình không phải video mà là lớp khác của trang (quảng cáo, lớp phủ đen) thì ẩn lớp đó;
  // ẩn vài lần vẫn không thấy video thì thoát toàn màn hình giả để không kẹt màn đen.
  function checkShown(tries, el) {
    if (!fsEl || fsEl !== el) return;
    try {
      var top = document.elementFromPoint(window.innerWidth / 2, window.innerHeight / 2);
      if (!top || el === top || (el.contains && el.contains(top))) return;
      if (top === document.documentElement || top === document.body || tries >= 4) { exitFake(); return; }
      put(top, 'display:none');
      setTimeout(function () { checkShown(tries + 1, el); }, 250);
    } catch (e) {}
  }

  function exitFake(silent) {
    if (!fsEl) return;
    for (var i = saved.length - 1; i >= 0; i--) {
      var n = saved[i][0], old = saved[i][1];
      if (old === null) n.removeAttribute('style'); else n.setAttribute('style', old);
    }
    saved = []; fsEl = null;
    try { if (mo) mo.disconnect(); } catch (e) {}
    mo = null;
    try { if (styleEl && styleEl.parentNode) styleEl.parentNode.removeChild(styleEl); } catch (e) {}
    styleEl = null;
    try {
      var hs = document.querySelectorAll('[data-cwh]');
      for (var q = 0; q < hs.length; q++) hs[q].removeAttribute('data-cwh');
    } catch (e) {}
    document.documentElement.style.overflow = htmlOv;
    if (isTop) log('__cw:fs:0');
    else { try { window.parent.postMessage({ __cwfs: 'exit' }, '*'); } catch (e) {} }
    if (!silent) fireChange();
  }


  function anyVideo() {
    var best = null, area = -1;
    var list = document.querySelectorAll('video');
    for (var i = 0; i < list.length; i++) {
      var r = list[i].getBoundingClientRect();
      var a = r.width * r.height;
      if (a > area) { area = a; best = list[i]; }
    }
    return best;
  }

  // Bấm phát từ app: thử play() trực tiếp; trang đòi người dùng chạm vào nút "bắt đầu" của chính nó
  // thì giả lập cú chạm vào nút đó (giữa khung video, hoặc nút phát quen thuộc của các trình phát).
  var kickAt = 0;
  function kickStart(v) {
    var now = Date.now();
    if (now - kickAt < 700) return;
    kickAt = now;
    try {
      var p = v ? v.play() : null;
      if (p && p.catch) p.catch(function () { setTimeout(tapStart, 60, v); });
    } catch (e) {}
    setTimeout(function () { if (!v || v.paused) tapStart(v); }, 600);
  }
  function tapStart(v) {
    if (v && !v.paused) return;
    var target = null;
    // Nút bắt đầu riêng của các trình phát quen thì gọi thẳng: nó thường nằm cạnh video nên bấm vào
    // giữa khung không tới, và cú bấm bằng mã vẫn tới được nút đang bị ẩn lúc toàn màn hình giả.
    var own = ['.vjs-big-play-button', '.jw-display-icon-display', '.jw-icon-display', '.plyr__control--overlaid',
      '.dplayer-mobile-play', '.art-state', '.fp-play', '.mejs__overlay-button'];
    for (var o = 0; o < own.length && !target; o++) {
      try { target = document.querySelector(own[o]); } catch (e) {}
    }
    if (!target) try {
      var r = v ? v.getBoundingClientRect()
                : { left: 0, top: 0, width: window.innerWidth, height: window.innerHeight };
      if (r.width > 0 && r.height > 0) {
        var t = document.elementFromPoint(r.left + r.width / 2, r.top + r.height / 2);
        if (t && t !== document.documentElement && t !== document.body) target = t;
      }
    } catch (e) {}
    if (!target) {
      var sels = ['.vjs-big-play-button', '.jw-display-icon-display', '.jw-icon-display', '.plyr__control--overlaid',
        '.dplayer-mobile-play', '.art-state', '.btn-play', '.play-btn', '.play-button', '.start-btn', '[class*=big-play]',
        '[aria-label*=Play]', '[aria-label*=Phát]', '[title*=Play]', '[title*=Phát]'];
      for (var i = 0; i < sels.length && !target; i++) {
        try { target = document.querySelector(sels[i]); } catch (e) {}
      }
    }
    if (!target) return;
    press(target);
    try {
      var rr = target.getBoundingClientRect();
      var tt = new Touch({ identifier: 7, target: target, clientX: rr.left + rr.width / 2, clientY: rr.top + rr.height / 2 });
      target.dispatchEvent(new TouchEvent('touchstart', { bubbles: true, cancelable: true, touches: [tt], targetTouches: [tt], changedTouches: [tt] }));
      target.dispatchEvent(new TouchEvent('touchend', { bubbles: true, cancelable: true, touches: [], targetTouches: [], changedTouches: [tt] }));
    } catch (e) {}
  }

  // Ảnh chụp màn của app không lấy được hình video (đen thui): vẽ khung hình đang chiếu ra canvas
  // đè đúng lên video một nhịp, chụp xong app gọi gỡ.
  var snaps = [];
  function unsnap() {
    snaps.forEach(function (c) { c.remove(); });
    snaps = [];
  }
  function snap() {
    unsnap();
    var vs = document.getElementsByTagName('video');
    for (var i = 0; i < vs.length && snaps.length < 4; i++) {
      var v = vs[i], r = v.getBoundingClientRect(), vw = v.videoWidth, vh = v.videoHeight;
      if (v.readyState < 2 || !vw || !vh || r.width < 40 || r.height < 30 || !v.parentNode ||
          r.bottom <= 0 || r.top >= window.innerHeight) continue;
      try {
        var c = document.createElement('canvas');
        c.setAttribute('data-cwsnap', '');
        c.width = Math.min(vw, Math.round(r.width * Math.min(window.devicePixelRatio || 1, 2)));
        c.height = Math.max(1, Math.round(c.width * vh / vw));
        c.getContext('2d', { willReadFrequently: true }).drawImage(v, 0, 0, c.width, c.height);
        var st = getComputedStyle(v);
        c.style.cssText = 'position:absolute;margin:0;padding:0;border:0;max-width:none;max-height:none;' +
          'pointer-events:none;object-fit:' + (st.objectFit || 'contain') + ';';
        if (st.zIndex !== 'auto') c.style.zIndex = st.zIndex;
        v.parentNode.insertBefore(c, v.nextSibling);
        c.style.left = '0px';
        c.style.top = '0px';
        var r0 = c.getBoundingClientRect();
        c.style.width = r.width + 'px';
        c.style.height = r.height + 'px';
        c.style.left = (r.left - r0.left) + 'px';
        c.style.top = (r.top - r0.top) + 'px';
        snaps.push(c);
      } catch (e) {}
    }
    if (snaps.length) setTimeout(unsnap, 1500); // phòng khi app không gọi gỡ
  }

  function apply(m) {
    if (m.op === 'snap') { snap(); return; }
    if (m.op === 'unsnap') { unsnap(); return; }
    if (m.op === 'exit') { exitFake(); return; }
    if (m.op === 'page') { showPage(); return; }
    if (m.op === 'learn') { learning = !!m.v; return; }
    if (m.op === 'prof') { prof[m.host] = m.sel; return; }
    if (m.op === 'full') {
      if (learning) return;
      // Đã dạy nút phóng to cho trình phát này: bấm nút đó trước (một lần), chờ trang vào toàn màn hình rồi mới tự phóng nếu chưa được.
      if (Date.now() < holdFull) return;
      var lsel = prof[location.hostname];
      if (lsel && !fsEl && !learnedPressed) {
        var lb = null;
        try { lb = document.querySelector(lsel); } catch (e) {}
        if (lb && mainVideo()) {
          learnedPressed = true;
          holdFull = Date.now() + 2500;
          pressKeep(lb, mainVideo());
          setTimeout(function () {
            if (!fsEl) { var mv2 = mainVideo(); if (mv2) enterFake(mv2); }
          }, 2600);
          return;
        }
      }
      // App yêu cầu phóng to: video chính (đã có thời lượng) thì vào toàn màn hình giả ngay.
      var fv = mainVideo();
      // Phim chưa chạy lần nào: bấm nút bắt đầu của trang khi nó còn hiện, rồi mới phóng to.
      // Thử vài lần mà không được thì vẫn phóng (app sẽ tự mở trang cho người dùng bấm).
      if (fv && !fsEl && fv.paused && (fv.currentTime || 0) < 0.5 && startTries < 5) {
        startTries++;
        kickStart(fv);
        return;
      }
      // Trình phát của trang đôi khi tự tắt tiếng để vượt chặn tự phát: app bật tiếng lại rồi mới phóng.
      if (fv && !fsEl) {
        try {
          if (fv.muted) fv.muted = false;
          if (fv.volume === 0) fv.volume = 1;
        } catch (e) {}
        enterFake(fv);
      }
      return;
    }
    var v = mainVideo();
    // Trình phát chưa bấm "bắt đầu" thì video chưa có thời lượng nên chưa là video chính:
    // lệnh phát vẫn phải chạy được, dùng video lớn nhất trong khung này.
    var starting = false;
    if (!v && (m.op === 'play' || m.op === 'toggle')) {
      v = anyVideo();
      starting = true;
    }
    // Chưa có thẻ video nào: chỉ chạm thử trong khung con (trình phát nhúng), không chạm bậy trang ngoài.
    if (!v) { if (!isTop && (m.op === 'play' || m.op === 'toggle')) kickStart(null); return; }
    if (starting || ((m.op === 'play' || m.op === 'toggle') && v.paused)) {
      kickStart(v);
      return;
    }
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
  window.__cwSendTo = function (win, m) { m.__cwvc = 1; bc(win, m, 0); }; // chỉ một khung và các khung con của nó

  // Dự phòng: nếu trang vẫn vào được toàn màn hình gốc của hệ thống (khung không chạy được mã của app),
  // màn hình sẽ trắng xóa dù có tiếng. App gọi hàm này để thoát toàn màn hình gốc và chuyển sang giả.
  var origExit = Document.prototype.webkitExitFullscreen || Document.prototype.exitFullscreen;
  var fsDesc = Object.getOwnPropertyDescriptor(Document.prototype, 'webkitFullscreenElement') ||
               Object.getOwnPropertyDescriptor(Document.prototype, 'fullscreenElement');
  window.__cwNative = function () {
    try {
      var el = fsDesc && fsDesc.get ? fsDesc.get.call(document) : null;
      if (!el || !origExit) return false;
      origExit.call(document);
      setTimeout(function () { enterFake(el); }, 450);
      return true;
    } catch (e) { return false; }
  };

  // Thay toàn màn hình của trang bằng toàn màn hình giả.
  try {
    var rf = function () { enterFake(this); return Promise.resolve(); };
    // Trang tự gọi thoát toàn màn hình (hết quảng cáo, hết video...) thì bỏ qua; chỉ app mới được thoát.
    var ef = function () { return Promise.resolve(); };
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
    HTMLVideoElement.prototype.webkitExitFullscreen = function () {};
  } catch (e) {}

  // Lúc toàn màn hình giả: nuốt mọi cú chạm của ngón tay vào trang (điều khiển của trang không phản ứng),
  // chỉ báo cho app biết. Cú bấm do mã tạo (app bấm nút phát của trang) phải đi qua được.
  ['touchstart', 'touchmove', 'touchend', 'pointerdown', 'pointerup', 'mousedown', 'mouseup', 'click', 'dblclick', 'contextmenu']
    .forEach(function (n) {
      window.addEventListener(n, function (e) {
        if (!fsEl || learning || !e.isTrusted) return;
        e.stopImmediatePropagation();
        if (e.cancelable) e.preventDefault();
        if (n === 'click') log('__cw:tap');
      }, { capture: true, passive: false });
    });

  // ---- Dạy nút phóng to: chạm vào nút của trình phát, app nhớ bộ chọn của nó.
  function selOf(el) {
    var t = el.closest ? el.closest('button,[role=button],a,[class*=full],[class*=Full],[aria-label*=ull],[title*=ull]') : null;
    el = t || el;
    var parts = [];
    for (var n = el, d = 0; n && n.nodeType === 1 && n !== document.body && d < 7; n = n.parentElement, d++) {
      if (n.id && /^[A-Za-z][\w-]*$/.test(n.id) && !/\d{3,}/.test(n.id)) { parts.unshift('#' + n.id); break; }
      var s = n.tagName.toLowerCase();
      var cls = (n.getAttribute('class') || '').split(/\s+/).filter(function (c) { return c && !/\d{2,}/.test(c) && c.length < 30; }).slice(0, 2);
      if (cls.length) s += '.' + cls.join('.');
      var par = n.parentElement;
      if (par) {
        var same = 0, idx = 0;
        for (var i = 0; i < par.children.length; i++) {
          if (par.children[i].tagName === n.tagName) { same++; if (par.children[i] === n) idx = same; }
        }
        if (same > 1) s += ':nth-of-type(' + idx + ')';
      }
      parts.unshift(s);
    }
    return parts.join(' > ');
  }
  var learnTap = function (e) {
    if (!learning) return;
    if (e.type === 'pointerdown') log('__cw:lt:any');
    // Cú chạm vào chính video hoặc vùng rộng (để hiện thanh nút của trình phát) thì cho qua và vẫn chờ chạm nút.
    try {
      var tg = e.target;
      var bt = tg.closest ? (tg.closest('button,[role=button],a,[class*=full],[class*=Full],[aria-label*=ull],[title*=ull]') || tg) : tg;
      var br = bt.getBoundingClientRect();
      if (tg.tagName === 'VIDEO' || bt.tagName === 'VIDEO' ||
          br.width > window.innerWidth * 0.3 || br.height > window.innerHeight * 0.3) {
        if (e.type === 'click') log('__cw:lt:big');
        return;
      }
    } catch (err0) {}
    learning = false;
    var sel = '';
    try { sel = selOf(e.target); } catch (err) {}
    if (sel) { log('__cw:lt:got'); log('__cw:learn:' + JSON.stringify({ host: location.hostname, sel: sel })); }
  };
  window.addEventListener('pointerdown', learnTap, true);
  window.addEventListener('click', learnTap, true);

  function press(b) {
    ['pointerdown', 'mousedown', 'pointerup', 'mouseup', 'click'].forEach(function (t) {
      try { b.dispatchEvent(new MouseEvent(t, { bubbles: true, cancelable: true, view: window })); } catch (e) {}
    });
  }
  // Bấm nút đã dạy; lỡ đó là nút phát/dừng làm phim đang chạy bị dừng thì cho chạy lại.
  function pressKeep(b, v) {
    var running = v && !v.paused;
    press(b);
    if (!running) return;
    setTimeout(function () {
      try { if (v.paused) { var p = v.play(); if (p && p.catch) p.catch(function () {}); } } catch (e) {}
    }, 350);
  }
  // Trả lại trang như cũ và cuộn tới khung phát, để người dùng tự chạm nút phát của trang.
  function showPage() {
    exitFake();
    setTimeout(function () {
      var best = null, area = 0;
      var list = document.querySelectorAll(isTop ? 'video,iframe' : 'video');
      for (var i = 0; i < list.length; i++) {
        var r = list[i].getBoundingClientRect();
        if (r.width * r.height > area) { area = r.width * r.height; best = list[i]; }
      }
      if (best) try { best.scrollIntoView({ block: 'center', inline: 'center' }); } catch (e) {}
    }, 120);
  }
  // Khi video bắt đầu phát: nếu đã dạy nút phóng to cho trình phát này thì tự bấm.
  var autoDone = false;
  // Không có nút đã dạy thì tự dò nút phóng to gần video: theo tên, nhãn, lớp và vị trí (nửa dưới bên phải khung video).
  function guessFsButton(v) {
    var box = v.getBoundingClientRect();
    var root = v;
    for (var i = 0; i < 5 && root.parentElement && root.parentElement !== document.body; i++) root = root.parentElement;
    var cands = root.querySelectorAll('button,[role=button],a,div,span,i,svg');
    var best = null, bestScore = 0;
    var re = /full|expand|maxim|enlarge|phóng|toàn màn|zoom/i;
    for (var j = 0; j < cands.length; j++) {
      var c = cands[j];
      var txt = (c.getAttribute('class') || '') + ' ' + (c.getAttribute('aria-label') || '') + ' ' + (c.getAttribute('title') || '') + ' ' + (c.id || '');
      if (!re.test(txt) || /exit|close|thoát|small/i.test(txt)) continue;
      var r = c.getBoundingClientRect();
      if (r.width < 8 || r.height < 8 || r.width > 160 || r.height > 120) continue;
      var score = 1;
      if (r.top > box.top + box.height * 0.5) score += 2;
      if (r.left > box.left + box.width * 0.5) score += 2;
      if (c.tagName === 'BUTTON' || c.getAttribute('role') === 'button') score += 1;
      if (score > bestScore) { bestScore = score; best = c; }
    }
    return best;
  }

  document.addEventListener('playing', function (e) {
    if (autoDone || fsEl) return;
    var v = e.target;
    if (!(v && v.tagName === 'VIDEO')) return;
    var sel = prof[location.hostname];
    if (!sel) {
      if (!window.__cwAuto) return;
      if (/(^|\.)(youtube\.com|youtu\.be)$/.test(location.hostname)) return;
      var long = (v.duration === Infinity) || (isFinite(v.duration) && v.duration > 20);
      if (!long || v.muted) return;
    }
    autoDone = true;
    setTimeout(function () {
      if (fsEl) return;
      var b = null;
      try { b = sel ? document.querySelector(sel) : guessFsButton(v); } catch (err) {}
      if (b) pressKeep(b, v);
      setTimeout(function () {
        if (!fsEl) { var mv = mainVideo(); if (mv) enterFake(mv); }
      }, 1200);
    }, 600);
  }, true);

  var was = false;
  var fid = Math.random().toString(36).slice(2);
  setInterval(function () {
    var v = mainVideo();
    if (!v) {
      if (was) { was = false; log('__cw:vc:' + JSON.stringify({ has: 0, i: fid })); }
      return;
    }
    was = true;
    log('__cw:vc:' + JSON.stringify({
      i: fid,
      s: (fsEl ? 2 : 0) + (v.paused ? 0 : 1),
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
