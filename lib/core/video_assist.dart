import 'package:flutter/services.dart';

/// "Trợ lý video" kiểu Samsung Internet: khi trang có video, hiện hai nút nổi
/// (phóng to, xoay) ngay trên video; bấm phóng to thì video vào toàn màn hình với
/// thanh điều khiển gốc; chạm đúp trái/phải trên video để tua 10 giây.
/// Nút nằm TRONG trang nên cú bấm là thao tác thật của người dùng, Android mới
/// cho phép vào toàn màn hình. Lệnh xoay gửi về app qua console.log('__cw:rotate').
class VideoAssist {
  VideoAssist._();

  static bool _land = false;

  static const rotateMessage = '__cw:rotate';
  static const fullFailMessage = '__cw:fsfail';

  /// Tin chẩn đoán từ script trong trang (tạm thời, để biết vì sao nút không hiện).
  static const diagPrefix = '__cw:va:';
  static int _diagShown = 0;
  static bool takeDiag() => _diagShown++ < 10;

  /// Đổi ngang/dọc theo nút xoay.
  static Future<void> toggleRotate() => setLandscape(!_land);

  static Future<void> setLandscape(bool on) async {
    _land = on;
    await SystemChrome.setPreferredOrientations(on
        ? const [DeviceOrientation.landscapeLeft, DeviceOrientation.landscapeRight]
        : const [DeviceOrientation.portraitUp]);
  }

  /// Về mặc định (tự xoay theo máy) khi thoát phóng to.
  static Future<void> reset() async {
    _land = false;
    await SystemChrome.setPreferredOrientations(DeviceOrientation.values);
  }

  static const js = r'''
(function () {
  if (window.__cwVA) return;
  window.__cwVA = true;
  var BIG = 180;
  function vids() { return Array.prototype.slice.call(document.querySelectorAll('video')); }
  function main() {
    var best = null, area = 0, W = innerWidth, H = innerHeight;
    vids().forEach(function (v) {
      var r = v.getBoundingClientRect();
      var w = Math.min(r.right, W) - Math.max(r.left, 0);
      var h = Math.min(r.bottom, H) - Math.max(r.top, 0);
      if (w > BIG && h > BIG * 0.5 && w * h > area) { area = w * h; best = v; }
    });
    return best;
  }
  function fsEl() { return document.fullscreenElement || document.webkitFullscreenElement || null; }
  function host() {
    var f = fsEl();
    return (f && f.tagName !== 'VIDEO') ? f : document.documentElement;
  }

  var box = document.createElement('div');
  box.id = '__cwva';
  box.style.cssText = 'position:fixed;z-index:2147483647;display:none;gap:8px;pointer-events:auto;';
  function mk(svg, label, fn) {
    var b = document.createElement('div');
    b.setAttribute('aria-label', label);
    b.style.cssText = 'width:38px;height:38px;border-radius:50%;background:rgba(20,20,24,.62);' +
      'border:1px solid rgba(255,255,255,.55);display:flex;align-items:center;justify-content:center;' +
      'box-shadow:0 2px 8px rgba(0,0,0,.35);';
    b.innerHTML = svg;
    var h = function (e) { e.preventDefault(); e.stopPropagation(); fn(); };
    b.addEventListener('touchend', h, { passive: false });
    b.addEventListener('click', h);
    return b;
  }
  var sw = 'width="20" height="20" viewBox="0 0 24 24" fill="none" stroke="#fff" stroke-width="2.2" stroke-linecap="round" stroke-linejoin="round"';
  var enlargeIco = '<svg ' + sw + '><path d="M4 9V4h5M20 9V4h-5M4 15v5h5M20 15v5h-5"/></svg>';
  var rotateIco = '<svg ' + sw + '><path d="M20 12a8 8 0 1 1-2.6-5.9"/><path d="M20 4v5h-5"/></svg>';

  var ctrlBackup = null, ctrlVideo = null;
  function enlarge(auto) {
    var v = main();
    if (!v) return;
    try {
      ctrlVideo = v; ctrlBackup = v.controls;
      v.controls = true;           // thanh điều khiển gốc của trình phát hệ thống
      var p = (v.requestFullscreen || v.webkitRequestFullscreen || v.webkitEnterFullscreen).call(v);
      if (p && p.catch) p.catch(function () {
        try { v.controls = ctrlBackup; } catch (x) {}
        if (auto) console.log('__cw:fsfail');
      });
    } catch (e) { if (auto) console.log('__cw:fsfail'); }
  }
  // App ra lệnh phóng to (vd. khi bấm Phát ở màn xem phim); chuyển xuống mọi khung.
  window.addEventListener('message', function (e) {
    if (e.data !== 'cwenlarge') return;
    try {
      var fr = document.querySelectorAll('iframe');
      for (var i = 0; i < fr.length; i++) { try { fr[i].contentWindow.postMessage('cwenlarge', '*'); } catch (x) {} }
    } catch (x) {}
    if (main()) enlarge(true);
  });
  window.__cwEnlarge = function () { try { window.postMessage('cwenlarge', '*'); } catch (e) {} };
  function onFs() {
    if (!fsEl() && ctrlVideo) {
      try { ctrlVideo.controls = ctrlBackup; } catch (e) {}
      ctrlVideo = null;
    }
  }
  document.addEventListener('fullscreenchange', onFs);
  document.addEventListener('webkitfullscreenchange', onFs);
  box.appendChild(mk(enlargeIco, 'Phóng to', function () { enlarge(false); }));
  box.appendChild(mk(rotateIco, 'Xoay', function () { console.log('__cw:rotate'); }));

  function place() {
    var v = main();
    if (!v) { box.style.display = 'none'; return; }
    var h = host();
    if (box.parentNode !== h) h.appendChild(box);
    var r = v.getBoundingClientRect();
    var right = Math.min(r.right, innerWidth);
    var top = Math.max(r.top, 0);
    box.style.display = 'flex';
    box.style.left = Math.max(4, right - 88) + 'px';
    box.style.top = (top + 8) + 'px';
  }
  setInterval(function () { place(); }, 600);
  // Chẩn đoán: báo khung nào đang chạy script và có mấy video.
  var lastDiag = '';
  function diag() {
    var vs = vids(), v = vs[0], s;
    if (!vs.length) { if (self !== top) return; s = 'chưa thấy video @' + location.host; }
    else {
      var r = v.getBoundingClientRect();
      s = vs.length + ' video, ' + Math.round(r.width) + 'x' + Math.round(r.height) +
        ', rs=' + v.readyState + ', nút=' + box.style.display + ' @' + location.host;
    }
    if (s !== lastDiag) { lastDiag = s; console.log('__cw:va:' + s); }
  }
  setInterval(diag, 2500);

  // Gợi ý tua
  var hint = document.createElement('div');
  hint.style.cssText = 'position:fixed;z-index:2147483647;display:none;pointer-events:none;' +
    'padding:9px 16px;border-radius:99px;background:rgba(0,0,0,.55);color:#fff;font:800 14px sans-serif;';
  var hintT = 0;
  function showHint(txt, x, y) {
    var h = host();
    if (hint.parentNode !== h) h.appendChild(hint);
    hint.textContent = txt;
    hint.style.display = 'block';
    hint.style.left = Math.max(4, x - 40) + 'px';
    hint.style.top = Math.max(4, y - 18) + 'px';
    clearTimeout(hintT);
    hintT = setTimeout(function () { hint.style.display = 'none'; }, 700);
  }

  // Chạm đúp trái/phải trên video = tua 10 giây (chạm tiếp ngay sau đó tua tiếp)
  var lt = 0, lx = 0, ly = 0, lside = 0, lastSeek = 0;
  document.addEventListener('touchend', function (e) {
    var t = e.changedTouches && e.changedTouches[0];
    if (!t) return;
    if (box.contains(e.target)) return;
    var v = null;
    vids().forEach(function (x) {
      var r = x.getBoundingClientRect();
      if (r.width > BIG && t.clientX >= r.left && t.clientX <= r.right &&
          t.clientY >= r.top && t.clientY <= r.bottom) v = x;
    });
    if (!v) { lt = 0; return; }
    var r = v.getBoundingClientRect();
    var rel = (t.clientX - r.left) / r.width;
    var side = rel < 0.4 ? -1 : (rel > 0.6 ? 1 : 0);
    var now = Date.now();
    var dbl = now - lt < 320 && Math.abs(t.clientX - lx) < 90 && Math.abs(t.clientY - ly) < 90;
    var chain = side !== 0 && side === lside && now - lastSeek < 700;
    lt = now; lx = t.clientX; ly = t.clientY;
    if (side === 0 || !(dbl || chain)) return;
    lt = 0; lside = side; lastSeek = now;
    try {
      var end = isFinite(v.duration) ? v.duration : 1e9;
      v.currentTime = Math.max(0, Math.min(end, v.currentTime + side * 10));
    } catch (x) {}
    showHint(side > 0 ? '+10 giây' : '-10 giây', t.clientX, t.clientY);
  }, { capture: true, passive: true });
})();
''';
}
