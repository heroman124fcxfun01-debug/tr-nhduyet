/// Script gắn vào trang để biết người dùng đang chạm vào đâu.
library;

/// Ghi lại link THẬT (có chữ, nhìn thấy được, không phủ nửa màn hình) người dùng vừa chạm,
/// để phân biệt với bẫy "bấm đâu cũng nhảy quảng cáo". Chỉ nhận sự kiện do ngón tay tạo ra.
const String linkTapJs = r'''
(function () {
  if (window.__cwTap) return;
  window.__cwTap = true;
  document.addEventListener('pointerdown', function (e) {
    if (!e.isTrusted) return;
    var a = e.target && e.target.closest && e.target.closest('a[href]');
    if (!a || !/^https?:/i.test(a.href)) return;
    var r = a.getBoundingClientRect();
    if (r.width * r.height > 0.4 * window.innerWidth * window.innerHeight) return;
    if ((a.innerText || '').trim().length < 2) return;
    var cs = getComputedStyle(a);
    if (cs.visibility === 'hidden' || +cs.opacity < 0.3) return;
    try { window.flutter_inappwebview.callHandler('cubixTapLink', a.href); } catch (err) {}
  }, true);
})();
''';

/// Đang chạm vào link/nút thì tô sáng và lún xuống một chút, để biết là đã ấn.
/// Vuốt để cuộn thì bỏ ngay.
const String pressJs = r'''
(function () {
  if (window.__cwPress) return;
  window.__cwPress = true;
  var ATTR = 'data-cw-press';
  var CSS = '[data-cw-press]{background-color:rgba(201,162,39,.24)!important;' +
    'outline:2px solid rgba(201,162,39,.7)!important;outline-offset:-2px!important;' +
    'filter:brightness(.86)!important;transform:scale(.97)!important;' +
    'transition:transform .08s ease-out,filter .08s ease-out!important}';
  var styled = false, el = null, waiting = null, timer = 0, x = 0, y = 0;
  function style() {
    if (styled) return;
    styled = true;
    try {
      var s = new CSSStyleSheet();
      s.replaceSync(CSS);
      document.adoptedStyleSheets = Array.prototype.slice.call(document.adoptedStyleSheets).concat([s]);
    } catch (e) {
      var st = document.createElement('style');
      st.textContent = CSS;
      (document.head || document.documentElement).appendChild(st);
    }
  }
  function off(node, delay) {
    if (node) setTimeout(function () { node.removeAttribute(ATTR); }, delay);
  }
  function cancel() {
    clearTimeout(timer);
    waiting = null;
    off(el, 0);
    el = null;
  }
  function on() {
    if (!waiting) return;
    style();
    el = waiting;
    waiting = null;
    el.setAttribute(ATTR, '');
  }
  var o = { capture: true, passive: true };
  document.addEventListener('touchstart', function (ev) {
    cancel();
    if (ev.touches.length !== 1) return;
    var t = ev.target && ev.target.closest && ev.target.closest(
      'a[href],button,[role="button"],[role="link"],[role="tab"],[role="menuitem"],summary,[onclick],input[type="submit"],input[type="button"]');
    if (!t) return;
    var r = t.getBoundingClientRect();
    if (r.width * r.height > 0.5 * window.innerWidth * window.innerHeight) return;
    x = ev.touches[0].clientX;
    y = ev.touches[0].clientY;
    waiting = t;
    timer = setTimeout(on, 50);
  }, o);
  document.addEventListener('touchmove', function (ev) {
    var p = ev.touches[0];
    if (Math.abs(p.clientX - x) > 8 || Math.abs(p.clientY - y) > 8) cancel();
  }, o);
  document.addEventListener('touchend', function () {
    clearTimeout(timer);
    on();
    off(el, 320);
    el = null;
  }, o);
  document.addEventListener('touchcancel', cancel, o);
  window.addEventListener('pageshow', function () {
    var all = document.querySelectorAll('[' + ATTR + ']');
    for (var i = 0; i < all.length; i++) all[i].removeAttribute(ATTR);
  });
})();
''';
