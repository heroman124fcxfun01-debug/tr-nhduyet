import 'dart:convert';

/// Trang web theo phong cách app và ẩn banner quảng cáo nổi. Chỉ là JavaScript chạy trong trang,
/// dùng chung cho mọi trang web. Trang đăng nhập / tài khoản thì không đụng vào
/// (điều kiện chặn giống isSignInPage và isAccountSite).

/// Đổi nền trang sang nền của app (màu giấy hoặc tối + 4 đốm màu như trong app). Trang chữ sáng nền
/// tối thì dùng nền tối, để chữ vẫn đọc được. Chỉ làm trong suốt các khối rộng cả màn; thẻ phim,
/// thanh đầu trang, khung video giữ nguyên.
const String pageSkinOnJs = r'''
(function () {
  var h = location.hostname;
  if (/(^|\.)(google(\.[a-z]{2,3}){1,2}|youtube\.com|youtube-nocookie\.com|youtu\.be|gmail\.com|googlemail\.com|facebook\.com|zalo\.me|apple\.com|icloud\.com|microsoft\.com|live\.com)\.?$/.test(h)) return;
  if (/^(accounts?|login|signin|sso|auth|id)\./.test(h) || /\/(log-?in|sign-?in|dang-?nhap|oauth2?|checkpoint)(\/|\.|$)/i.test(location.pathname)) return;
  if (!document.body || window.__cwSkin) return;

  function rgba(c) {
    var m = /rgba?\(([^)]+)\)/.exec(c || '');
    if (!m) return null;
    var p = m[1].split(/[\s,\/]+/).map(Number);
    return { r: p[0], g: p[1], b: p[2], a: p.length > 3 ? p[3] : 1 };
  }
  function lum(c) { return (0.299 * c.r + 0.587 * c.g + 0.114 * c.b) / 255; }
  function pageIsDark() {
    var els = [document.body, document.documentElement];
    for (var i = 0; i < els.length; i++) {
      var c = rgba(getComputedStyle(els[i]).backgroundColor);
      if (c && c.a > 0.5) return lum(c) < 0.5;
    }
    var t = rgba(getComputedStyle(document.body).color);
    return !!t && lum(t) > 0.6;
  }

  var dark = pageIsDark(), done = [], timer = 0;
  var k = dark ? 0.22 : 0.32;
  function blob(at, size, rgb) {
    return 'radial-gradient(circle ' + size + 'px at ' + at + ', rgba(' + rgb + ',' + k + '), rgba(' + rgb + ',0))';
  }
  var style = document.createElement('style');
  style.id = '__cwSkin';
  style.textContent =
    'html{background:' + (dark ? '#141416' : '#F3EFE6') + ' !important}' +
    'html::before{content:"";position:fixed;left:0;top:0;right:0;bottom:0;z-index:-1;pointer-events:none;background:' +
    [blob('-5% 15%', 190, '127,181,255'), blob('105% 75%', 180, '255,179,217'),
     blob('5% 100%', 160, '201,182,255'), blob('95% 0%', 140, '255,214,168')].join(',') + '}' +
    'body{background:transparent !important}' +
    '[data-cw-skin]{background-color:transparent !important}';
  (document.head || document.documentElement).appendChild(style);

  // Khung chỉ để chứa trình phát (cao xấp xỉ video) thì giữ nền đen của nó.
  function playerBox(el, r) {
    var m = el.querySelector('video,iframe');
    return !!m && r.height <= m.getBoundingClientRect().height * 1.3 + 1;
  }
  function walk(el, depth) {
    for (var i = 0; i < el.children.length; i++) {
      var child = el.children[i];
      if (/^(SCRIPT|STYLE|VIDEO|IFRAME|IMG|CANVAS|SVG|INPUT|TEXTAREA|SELECT|BUTTON)$/i.test(child.tagName)) continue;
      var r = child.getBoundingClientRect();
      if (r.width < innerWidth * 0.9) continue;
      var s = getComputedStyle(child);
      if (s.position === 'fixed' || s.position === 'sticky') continue;
      var c = rgba(s.backgroundColor);
      // Khối khác tông (chân trang tối trên trang sáng) để nguyên, không thì mất chữ.
      if (c && c.a > 0.5 && (lum(c) < 0.5) === dark && !playerBox(child, r)) {
        child.setAttribute('data-cw-skin', '');
        done.push(child);
      }
      if (depth < 6) walk(child, depth + 1);
    }
  }
  function paint() { timer = 0; walk(document.body, 0); }
  paint();
  // Trang tải thêm nội dung thì tô tiếp (gộp lại, không chạy liên tục).
  var observer = new MutationObserver(function () { if (!timer) timer = setTimeout(paint, 900); });
  observer.observe(document.body, { childList: true, subtree: true });
  window.__cwSkin = {
    off: function () {
      observer.disconnect();
      clearTimeout(timer);
      style.remove();
      done.forEach(function (e) { e.removeAttribute('data-cw-skin'); });
      delete window.__cwSkin;
    }
  };
})();
''';

const String pageSkinOffJs = "if(window.__cwSkin)window.__cwSkin.off();";

/// Ẩn banner, nút nổi và lớp trong suốt phủ màn hình dẫn sang trang khác.
const String floatingAdJs = r'''
(function () {
  var h = location.hostname;
  if (/(^|\.)(google(\.[a-z]{2,3}){1,2}|youtube\.com|youtube-nocookie\.com|youtu\.be|gmail\.com|googlemail\.com|facebook\.com|zalo\.me|apple\.com|icloud\.com|microsoft\.com|live\.com)\.?$/.test(h)) return;
  if (/^(accounts?|login|signin|sso|auth|id)\./.test(h) || /\/(log-?in|sign-?in|dang-?nhap|oauth2?|checkpoint)(\/|\.|$)/i.test(location.pathname)) return;
  var ex = window.__cwAdEx || [];
  for (var i = 0; i < ex.length; i++) {
    if (h === ex[i] || h.slice(-ex[i].length - 1) === '.' + ex[i]) return;
  }
  if (window.__cwFloat) return;
  window.__cwFloat = true;

  function site(x) {
    var p = x.split('.');
    if (p.length <= 2 || /^\d+$/.test(p[p.length - 1])) return x;
    var two = p[p.length - 2].length <= 3 && p[p.length - 1].length === 2;
    return p.slice(two ? -3 : -2).join('.');
  }
  function web(a) { return /^https?:$/.test(a.protocol); }
  function external(a) { return web(a) && site(a.hostname) !== site(h); }
  function floating(el) {
    var s = getComputedStyle(el);
    return s.position === 'fixed' || ((s.position === 'absolute' || s.position === 'sticky') && +s.zIndex >= 999);
  }
  // Khối có trình phát, ô nhập, nhiều chữ hay link trong trang thì là nội dung thật.
  function real(box) {
    if (box.querySelector('video,iframe,input,textarea,select,form')) return true;
    if ((box.textContent || '').trim().length > 300) return true;
    var list = box.querySelectorAll('a[href]');
    for (var i = 0; i < list.length; i++) {
      var raw = list[i].getAttribute('href') || '';
      if (!raw || raw.charAt(0) === '#' || /^javascript:/i.test(raw)) continue;
      if (web(list[i]) && !external(list[i])) return true;
    }
    return false;
  }
  function adLink(a) {
    if (!external(a)) return false;
    if (a.querySelector('img,picture,svg')) return true;
    var r = a.getBoundingClientRect();
    return r.width * r.height > innerWidth * innerHeight * 0.5;
  }
  function hide(el) { el.style.setProperty('display', 'none', 'important'); }

  function sweep() {
    if (!document.body) return;
    var links = document.querySelectorAll('a[href]');
    for (var i = 0; i < links.length; i++) {
      if (!adLink(links[i])) continue;
      var el = links[i], box = null;
      while (el && el !== document.body && el !== document.documentElement) {
        if (floating(el)) box = el;
        el = el.parentElement;
      }
      if (box && !real(box)) hide(box);
    }
    // Lớp trong suốt phủ cả màn: bấm đâu cũng ra quảng cáo.
    var kids = document.body.children;
    for (var j = 0; j < kids.length; j++) {
      var k = kids[j];
      // Chính trình phát / hình vẽ phóng cả màn thì không phải lớp phủ quảng cáo.
      if (/^(IFRAME|VIDEO|CANVAS|IMG|SVG|DIALOG)$/i.test(k.tagName)) continue;
      var s = getComputedStyle(k);
      if (s.position !== 'fixed' || !(+s.zIndex >= 999)) continue;
      var r = k.getBoundingClientRect();
      if (r.width < innerWidth * 0.9 || r.height < innerHeight * 0.9) continue;
      if ((k.textContent || '').trim() || k.querySelector('img,video,iframe,canvas,svg,input')) continue;
      var m = /rgba?\(([^)]+)\)/.exec(s.backgroundColor);
      var p = m ? m[1].split(/[\s,\/]+/).map(Number) : [];
      if ((p.length > 3 && p[3] < 0.05) || +s.opacity < 0.05) hide(k);
    }
  }

  var timer = 0;
  function soon() { if (!timer) timer = setTimeout(function () { timer = 0; sweep(); }, 600); }
  function start() {
    sweep();
    new MutationObserver(soon).observe(document.documentElement, { childList: true, subtree: true });
  }
  if (document.body) start(); else document.addEventListener('DOMContentLoaded', start);
})();
''';

/// [floatingAdJs] kèm các trang người dùng đã tắt chặn quảng cáo.
String floatingAdScript(List<String> except) => 'window.__cwAdEx = ${jsonEncode(except)};\n$floatingAdJs';
