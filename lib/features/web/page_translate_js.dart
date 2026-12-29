/// Script dịch đè chạy trong trang web: thay chữ ngay tại chỗ, và đắp ô chữ đã dịch lên ảnh (truyện).
///
/// Nói chuyện với app qua handler `cwTr`: `{t:'text', items, lang}` nhận lại mảng bản dịch (null = để nguyên),
/// `{t:'idle'}` báo vừa dừng cuộn / có ảnh mới để app nhận diện chữ trong ảnh.
/// App gọi `__cwtr.shotInfo()` trước khi chụp màn, `__cwtr.paint(json)` để đắp chữ, `__cwtr.stop()` để tắt.
library;

const String pageTranslateJs = r'''
(function () {
  if (window.__cwtr) { window.__cwtr.start(); return; }

  var on = false, busy = false, mo = null;
  var textTimer = 0, idleTimer = 0, sizeTimer = 0;
  var recs = new WeakMap(), touched = new Set();
  var ids = new WeakMap(), els = {}, done = {}, boxes = [], nextId = 1;
  var SKIP = /^(SCRIPT|STYLE|NOSCRIPT|TEXTAREA|INPUT|SELECT|CODE|PRE|SVG|MATH)$/i;

  function send(msg) {
    try { return Promise.resolve(window.flutter_inappwebview.callHandler('cwTr', JSON.stringify(msg))); }
    catch (e) { return Promise.resolve(null); }
  }

  // ---------------- chữ

  function skipped(el) {
    for (; el && el !== document.body; el = el.parentElement) {
      if (SKIP.test(el.nodeName) || el.isContentEditable || el.hasAttribute('data-cwtr-box') ||
          el.getAttribute('translate') === 'no' || el.classList.contains('notranslate')) return true;
    }
    return false;
  }

  function near(el) {
    var r = el.getBoundingClientRect(), h = window.innerHeight;
    return r.width > 0 && r.height > 0 && r.bottom > -h && r.top < h * 2.5;
  }

  function collect() {
    var out = [], chars = 0;
    if (!document.body) return out;
    var w = document.createTreeWalker(document.body, NodeFilter.SHOW_TEXT);
    var n;
    while ((n = w.nextNode()) && out.length < 40 && chars < 2500) {
      var v = n.nodeValue;
      var rec = recs.get(n);
      if (rec && (v === rec.out || rec.pending === v)) continue;
      var s = v.trim();
      if (!s || s.length > 2000 || !/\p{L}/u.test(s)) continue;
      var p = n.parentElement;
      if (!p || skipped(p) || !near(p)) continue;
      out.push(n);
      chars += s.length;
    }
    return out;
  }

  function pump() {
    if (!on || busy) return;
    var batch = collect();
    if (!batch.length) return;
    busy = true;
    var src = batch.map(function (n) {
      recs.set(n, { src: n.nodeValue, out: null, pending: n.nodeValue });
      return n.nodeValue;
    });
    send({ t: 'text', items: src.map(function (s) { return s.trim(); }), lang: document.documentElement.lang || '' })
      .then(function (reply) {
        var list = null;
        try { list = typeof reply === 'string' ? JSON.parse(reply) : reply; } catch (e) {}
        for (var i = 0; i < batch.length; i++) {
          var n = batch[i], rec = recs.get(n);
          if (!rec) continue;
          if (!on || n.nodeValue !== src[i]) { recs.delete(n); continue; }
          var t = list && list[i];
          rec.pending = null;
          if (t) {
            var lead = src[i].match(/^\s*/)[0], tail = src[i].match(/\s*$/)[0];
            rec.out = lead + t + tail;
            n.nodeValue = rec.out;
            touched.add(n);
          } else {
            rec.out = src[i]; // để nguyên, không hỏi lại
          }
        }
        busy = false;
        later(30);
      }, function () { busy = false; });
  }

  function later(ms) { clearTimeout(textTimer); textTimer = setTimeout(pump, ms); }
  function idle(ms) {
    clearTimeout(idleTimer);
    idleTimer = setTimeout(function () { if (on) send({ t: 'idle' }); }, ms);
  }

  // ---------------- ảnh

  function view() {
    var v = window.visualViewport;
    return v ? { x: v.offsetLeft, y: v.offsetTop, w: v.width, h: v.height }
             : { x: 0, y: 0, w: window.innerWidth, h: window.innerHeight };
  }

  function idOf(el) {
    var id = ids.get(el);
    if (!id) { id = nextId++; ids.set(el, id); els[id] = el; }
    return id;
  }

  function covered(list, a, b, tol) {
    if (b - a <= tol) return true;
    var s = (list || []).slice().sort(function (p, q) { return p[0] - q[0]; });
    var at = a;
    for (var i = 0; i < s.length; i++) {
      if (s[i][0] <= at + tol) at = Math.max(at, s[i][1]);
    }
    return at >= b - tol;
  }

  function shotInfo() {
    var v = view(), out = [];
    var list = document.querySelectorAll('img, canvas');
    for (var i = 0; i < list.length && out.length < 12; i++) {
      var el = list[i], r = el.getBoundingClientRect();
      if (r.width < 150 || r.height < 100 || el.hasAttribute('data-cwsnap')) continue;
      if (r.bottom <= v.y || r.top >= v.y + v.h || r.right <= v.x || r.left >= v.x + v.w) continue;
      var st = getComputedStyle(el);
      if (st.visibility === 'hidden' || st.opacity === '0') continue;
      var from = Math.max(0, (v.y - r.top) / r.height), to = Math.min(1, (v.y + v.h - r.top) / r.height);
      // Chừa mép bị màn hình cắt: chữ nằm đó được nhận diện lại khi cuộn tới giữa màn.
      var m = v.h * 0.06 / r.height;
      if (from > 0) from += m;
      if (to < 1) to -= m;
      var id = idOf(el);
      if (covered(done[id], from, to, 24 / r.height)) continue;
      out.push({ id: id, l: r.left, t: r.top, r: r.right, b: r.bottom, from: from, to: to });
    }
    return JSON.stringify({ vv: v, imgs: out });
  }

  function place(b) {
    var ir = b.el.getBoundingClientRect(), d = b.d;
    d.style.left = '0px';
    d.style.top = '0px';
    var r0 = d.getBoundingClientRect();
    d.style.left = (ir.left - r0.left + b.x * ir.width) + 'px';
    d.style.top = (ir.top - r0.top + b.y * ir.height) + 'px';
    var w = b.w * ir.width, h = b.h * ir.height;
    d.style.width = w + 'px';
    d.style.height = h + 'px';
    var span = d.firstChild;
    var size = Math.max(9, Math.min(20, Math.round(h * 0.55)));
    d.style.fontSize = size + 'px';
    while (size > 8 && (span.offsetHeight > d.clientHeight || span.scrollWidth > d.clientWidth)) {
      size--;
      d.style.fontSize = size + 'px';
    }
    if (span.offsetHeight > d.clientHeight) { d.style.height = 'auto'; d.style.minHeight = h + 'px'; }
    else d.style.minHeight = '0';
  }

  function paint(json) {
    if (!on) return;
    var data = typeof json === 'string' ? JSON.parse(json) : json;
    (data.boxes || []).forEach(function (o) {
      var el = els[o.id];
      if (!el || !el.isConnected) return;
      // Ô đè lên nhau là cùng một câu: giữ ô đủ chữ hơn (lần trước có thể chỉ thấy nửa câu ở mép màn).
      function inside(p, q) {
        var cx = p.x + p.w / 2, cy = p.y + p.h / 2;
        return cx >= q.x && cx <= q.x + q.w && cy >= q.y && cy <= q.y + q.h;
      }
      var same = boxes.filter(function (b) { return b.el === el && (inside(o, b) || inside(b, o)); });
      if (same.some(function (b) { return b.w * b.h >= o.w * o.h * 0.75; })) return;
      same.forEach(function (b) { b.d.remove(); });
      boxes = boxes.filter(function (b) { return same.indexOf(b) < 0; });
      var parent = el.parentElement;
      if (parent && parent.nodeName === 'PICTURE') parent = parent.parentElement;
      if (!parent) return;
      var d = document.createElement('div');
      d.setAttribute('data-cwtr-box', '');
      d.setAttribute('translate', 'no');
      d.style.cssText = 'position:absolute;box-sizing:border-box;margin:0;padding:0 2px;border:0;border-radius:7px;' +
        'display:flex;align-items:center;justify-content:center;text-align:center;overflow:hidden;' +
        'font-family:sans-serif;font-weight:600;font-style:normal;line-height:1.12;letter-spacing:0;' +
        'text-transform:none;white-space:normal;pointer-events:none;z-index:2147483000;' +
        'background:' + o.bg + ';color:' + o.fg + ';';
      var span = document.createElement('span');
      span.style.cssText = 'display:block;max-width:100%;overflow-wrap:break-word;';
      span.textContent = o.text;
      d.appendChild(span);
      parent.appendChild(d);
      var b = { el: el, id: o.id, src: el.currentSrc || el.src || '', d: d, x: o.x, y: o.y, w: o.w, h: o.h };
      boxes.push(b);
      place(b);
    });
    (data.done || []).forEach(function (s) {
      (done[s.id] = done[s.id] || []).push([s.from, s.to]);
    });
  }

  function drop(el) {
    var id = ids.get(el);
    if (!id) return;
    delete done[id];
    boxes = boxes.filter(function (b) {
      if (b.el !== el) return true;
      b.d.remove();
      return false;
    });
  }

  function replace() {
    boxes.forEach(function (b) { if (b.el.isConnected) place(b); else b.d.remove(); });
    boxes = boxes.filter(function (b) { return b.el.isConnected; });
  }

  // ---------------- bật / tắt

  function onScroll() { later(250); idle(550); }
  function onResize() {
    clearTimeout(sizeTimer);
    sizeTimer = setTimeout(function () { replace(); later(50); idle(400); }, 120);
  }
  function onLoad(e) {
    var t = e.target;
    if (t && t.nodeName === 'IMG') {
      if (boxes.some(function (b) { return b.el === t; })) replace();
      idle(400);
    }
  }

  function onMutate(list) {
    var text = false;
    for (var i = 0; i < list.length; i++) {
      var m = list[i];
      if (m.type === 'attributes') {
        if (m.target.nodeName === 'IMG') { drop(m.target); idle(500); }
        continue;
      }
      text = true;
      for (var j = 0; j < m.addedNodes.length; j++) {
        var n = m.addedNodes[j];
        if (n.nodeName === 'IMG' || (n.nodeName === 'CANVAS' && !n.hasAttribute('data-cwsnap'))) idle(600);
      }
    }
    if (text) later(350);
  }

  function start() {
    if (on || !document.body) return;
    on = true;
    busy = false;
    mo = new MutationObserver(onMutate);
    mo.observe(document.body, { subtree: true, childList: true, characterData: true,
                                attributes: true, attributeFilter: ['src', 'srcset'] });
    document.addEventListener('scroll', onScroll, true);
    document.addEventListener('load', onLoad, true);
    window.addEventListener('resize', onResize);
    later(0);
    idle(700);
  }

  function stop() {
    on = false;
    if (mo) mo.disconnect();
    clearTimeout(textTimer);
    clearTimeout(idleTimer);
    clearTimeout(sizeTimer);
    document.removeEventListener('scroll', onScroll, true);
    document.removeEventListener('load', onLoad, true);
    window.removeEventListener('resize', onResize);
    touched.forEach(function (n) {
      var rec = recs.get(n);
      if (rec && n.nodeValue === rec.out) n.nodeValue = rec.src;
    });
    touched = new Set();
    recs = new WeakMap();
    boxes.forEach(function (b) { b.d.remove(); });
    boxes = [];
    done = {};
  }

  // Đổi thứ tiếng nguồn: trả chữ gốc rồi dịch lại từ đầu.
  function redo() { stop(); start(); }

  window.__cwtr = { start: start, stop: stop, redo: redo, shotInfo: shotInfo, paint: paint };
  if (document.body) start();
  else document.addEventListener('DOMContentLoaded', start, { once: true });
})();
''';
