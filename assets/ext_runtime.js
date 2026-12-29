// Môi trường chạy tiện ích kiểu VBook (fetch đồng bộ, Html.parse giống jsoup...).
(function () {
  'use strict';

  function bytes(b64) {
    var bin = atob(b64 || ''), out = new Uint8Array(bin.length);
    for (var i = 0; i < bin.length; i++) out[i] = bin.charCodeAt(i);
    return out;
  }
  function decode(b64, charset) {
    try { return new TextDecoder(charset || 'utf-8').decode(bytes(b64)); }
    catch (e) { return new TextDecoder('utf-8').decode(bytes(b64)); }
  }
  function absolute(url, base) {
    try { return new URL(url, base).href; } catch (e) { return url; }
  }

  // ------------------------------------------------------------- jsoup
  var CUSTOM = /:(contains|containsOwn|eq|gt|lt|first|last)(?![\w-])(\(((?:[^()]|\([^()]*\))*)\))?/;

  function quoteAttrs(sel) {
    return sel.replace(/\[([\w:-]+)\s*([~|^$*]?=)\s*([^\]"']+)\]/g, '[$1$2"$3"]');
  }
  function splitTop(sel) {
    var parts = [], depth = 0, quote = '', cur = '';
    for (var i = 0; i < sel.length; i++) {
      var ch = sel[i];
      if (quote) { if (ch === quote) quote = ''; }
      else if (ch === '"' || ch === "'") quote = ch;
      else if (ch === '(' || ch === '[') depth++;
      else if (ch === ')' || ch === ']') depth--;
      else if (ch === ',' && !depth) { parts.push(cur); cur = ''; continue; }
      cur += ch;
    }
    parts.push(cur);
    return parts.map(function (p) { return p.trim(); }).filter(Boolean);
  }
  function unique(list) { return Array.from(new Set(list)); }

  function queryOne(root, sel) {
    if (/^[>+~]/.test(sel)) sel = ':scope ' + sel;
    var m = CUSTOM.exec(sel);
    // Bỏ qua khi pseudo nằm trong :has()/:not().
    if (m) {
      var before = sel.slice(0, m.index);
      if (before.split('(').length > before.split(')').length) m = null;
    }
    if (!m) {
      var found = Array.from(root.querySelectorAll(sel));
      if (sel.indexOf(':scope') < 0 && root.matches && root.matches(sel)) found.unshift(root);
      return found;
    }
    var head = sel.slice(0, m.index);
    if (!head || /[\s>+~]$/.test(head)) head += '*';
    var list = queryOne(root, head);
    var name = m[1], arg = (m[3] || '').trim().replace(/^["']|["']$/g, '');
    if (name === 'contains' || name === 'containsOwn') {
      var want = arg.toLowerCase();
      list = list.filter(function (e) {
        var t = name === 'contains' ? textOf(e) : ownText(e);
        return t.toLowerCase().indexOf(want) >= 0;
      });
    } else if (name === 'first') list = list.slice(0, 1);
    else if (name === 'last') list = list.slice(-1);
    else {
      var n = parseInt(arg, 10);
      list = list.filter(function (e) {
        var i = e.parentElement ? Array.prototype.indexOf.call(e.parentElement.children, e) : 0;
        return name === 'eq' ? i === n : name === 'gt' ? i > n : i < n;
      });
    }
    var rest = sel.slice(m.index + m[0].length);
    if (!rest) return list;
    if (/^[\s>+~]/.test(rest)) {
      var next = rest.trim();
      var out = [];
      list.forEach(function (e) { out = out.concat(queryOne(e, ':scope ' + next)); });
      return unique(out);
    }
    return list.filter(function (e) { return e.matches('*' + rest); });
  }

  function query(root, sel) {
    var out = [];
    splitTop(quoteAttrs(String(sel))).forEach(function (part) {
      try { out = out.concat(queryOne(root, part)); } catch (e) { console.log('selector: ' + part); }
    });
    return unique(out);
  }

  var BLOCK = /^(ADDRESS|ARTICLE|ASIDE|BLOCKQUOTE|BR|DD|DIV|DL|DT|FIGURE|FOOTER|H[1-6]|HEADER|HR|LI|MAIN|NAV|OL|P|PRE|SECTION|TABLE|TD|TH|TR|UL)$/;
  function textOf(node) {
    var out = '';
    (function walk(n) {
      if (n.nodeType === 3) { out += n.nodeValue; return; }
      if (n.nodeType !== 1 && n.nodeType !== 9) return;
      if (/^(SCRIPT|STYLE)$/.test(n.nodeName)) return;
      var block = BLOCK.test(n.nodeName);
      if (block) out += ' ';
      for (var c = n.firstChild; c; c = c.nextSibling) walk(c);
      if (block) out += ' ';
    })(node);
    return out.replace(/\s+/g, ' ').trim();
  }
  function ownText(e) {
    return Array.from(e.childNodes).filter(function (n) { return n.nodeType === 3; })
      .map(function (n) { return n.nodeValue; }).join('').replace(/\s+/g, ' ').trim();
  }

  function Elements(nodes, base) { this._n = nodes; this._b = base; }
  Elements.prototype = {
    _wrap: function (nodes) { return new Elements(nodes.filter(Boolean), this._b); },
    _flat: function (fn) {
      var out = [];
      this._n.forEach(function (e) { out = out.concat(fn(e)); });
      return this._wrap(unique(out));
    },
    select: function (s) { return this._flat(function (e) { return query(e, s); }); },
    selectFirst: function (s) { return this.select(s).first(); },
    get: function (i) { return this._wrap([this._n[i]]); },
    eq: function (i) { return this.get(i); },
    first: function () { return this.get(0); },
    last: function () { return this.get(this._n.length - 1); },
    size: function () { return this._n.length; },
    get length() { return this._n.length; },
    isEmpty: function () { return this._n.length === 0; },
    text: function () { return this._n.map(textOf).join(' ').trim(); },
    ownText: function () { return this._n.map(ownText).join(' ').trim(); },
    wholeText: function () { return this._n.map(function (e) { return e.textContent; }).join(''); },
    textNodes: function () {
      var out = [];
      this._n.forEach(function (e) {
        e.childNodes.forEach(function (n) {
          if (n.nodeType === 3) out.push({ text: function () { return n.nodeValue.trim(); } });
        });
      });
      return out;
    },
    html: function () { return this._n.map(function (e) { return e.innerHTML; }).join('\n'); },
    outerHtml: function () { return this._n.map(function (e) { return e.outerHTML; }).join('\n'); },
    toString: function () { return this.outerHtml(); },
    toJSON: function () { return this.text(); },
    attr: function (name) {
      var abs = name.indexOf('abs:') === 0;
      if (abs) name = name.slice(4);
      for (var i = 0; i < this._n.length; i++) {
        if (this._n[i].hasAttribute(name)) {
          var v = this._n[i].getAttribute(name);
          return abs ? absolute(v, this._b) : v;
        }
      }
      return '';
    },
    absUrl: function (name) { return this.attr('abs:' + name); },
    hasAttr: function (name) { return this._n.some(function (e) { return e.hasAttribute(name); }); },
    hasClass: function (name) { return this._n.some(function (e) { return e.classList.contains(name); }); },
    tagName: function () { return this._n.length ? this._n[0].nodeName.toLowerCase() : ''; },
    remove: function () { this._n.forEach(function (e) { e.remove(); }); return this; },
    children: function () { return this._flat(function (e) { return Array.from(e.children); }); },
    parent: function () { return this._flat(function (e) { return e.parentElement ? [e.parentElement] : []; }); },
    nextElementSibling: function () { return this._wrap([this._n[0] && this._n[0].nextElementSibling]); },
    previousElementSibling: function () { return this._wrap([this._n[0] && this._n[0].previousElementSibling]); },
    forEach: function (fn) { var s = this; this._n.forEach(function (e, i) { fn(s._wrap([e]), i); }); },
    map: function (fn) { var s = this; return this._n.map(function (e, i) { return fn(s._wrap([e]), i); }); },
    filter: function (fn) {
      var s = this;
      return this._wrap(this._n.filter(function (e, i) { return fn(s._wrap([e]), i); }));
    }
  };
  Elements.prototype[Symbol.iterator] = function () {
    var s = this;
    return this._n.map(function (e) { return s._wrap([e]); })[Symbol.iterator]();
  };

  function parse(html, base) {
    var doc = new DOMParser().parseFromString(String(html == null ? '' : html), 'text/html');
    return new Elements([doc.documentElement], base || 'https://ext.invalid/');
  }

  // ------------------------------------------------------------- mạng
  function encodeForm(obj) {
    return Object.keys(obj).map(function (k) {
      return encodeURIComponent(k) + '=' + encodeURIComponent(obj[k] == null ? '' : obj[k]);
    }).join('&');
  }

  function fetchSync(url, options) {
    options = options || {};
    var headers = Object.assign({}, options.headers || {});
    var method = (options.method || 'GET').toUpperCase();
    url = String(url);
    var q = options.queries || options.params;
    if (q) url += (url.indexOf('?') < 0 ? '?' : '&') + encodeForm(q);
    var req = { url: url, method: method, headers: headers };
    if (options.body != null) {
      var type = Object.keys(headers).filter(function (k) { return k.toLowerCase() === 'content-type'; })[0];
      var body = options.body;
      if (typeof body !== 'string') {
        body = type && /json/i.test(headers[type]) ? JSON.stringify(body) : encodeForm(body);
      }
      if (!type) headers['Content-Type'] = 'application/x-www-form-urlencoded';
      req.body = body;
    }
    var res = JSON.parse(Native.http(JSON.stringify(req)));
    var resHeaders = res.headers || {};
    function charset() {
      var m = /charset=([\w-]+)/i.exec(resHeaders['content-type'] || '');
      if (m) return m[1];
      m = /<meta[^>]+charset=["']?([\w-]+)/i.exec(decode(res.body, 'utf-8').slice(0, 3000));
      return m ? m[1] : 'utf-8';
    }
    function text(cs) { return decode(res.body, cs || charset()); }
    return {
      ok: res.status >= 200 && res.status < 300,
      status: res.status,
      statusText: res.error || '',
      url: res.url || url,
      headers: resHeaders,
      request: { url: url, headers: Object.assign({ cookie: res.cookie || '' }, headers) },
      text: text,
      string: text,
      json: function () { return JSON.parse(text('utf-8')); },
      html: function (cs) { return parse(text(cs), res.url || url); },
      base64: function () { return res.body || ''; }
    };
  }

  function builder(method, url) {
    var o = { method: method };
    var self = {
      params: function (p) { if (method === 'GET') o.queries = p; else o.body = p; return self; },
      queries: function (p) { o.queries = p; return self; },
      headers: function (h) { o.headers = h; return self; },
      body: function (b) { o.body = b; return self; },
      _go: function () { return self._r || (self._r = fetchSync(url, o)); },
      string: function (cs) { return self._go().text(cs); },
      text: function (cs) { return self._go().text(cs); },
      html: function (cs) { return self._go().html(cs); },
      json: function () { return self._go().json(); }
    };
    return self;
  }

  // ------------------------------------------------------------- trình duyệt ẩn
  function newBrowser() {
    var last = 'https://ext.invalid/';
    function doc(html) { return parse(html, last); }
    return {
      launch: function (url, t) { last = url; return doc(Native.browser('launch', url, t || 10000)); },
      launchAsync: function (url) { last = url; Native.browser('launch', url, 10000); },
      html: function (t) { if (t) Native.sleep(Math.min(t, 5000)); return doc(Native.browser('html', '', 5000)); },
      callJs: function (js, t) { return doc(Native.browser('js', js, t || 1000)); },
      urls: function () { return JSON.parse(Native.browser('urls', '', 1000) || '[]'); },
      waitUrl: function (re, t) {
        var list = [].concat(re), end = Date.now() + (t || 10000);
        while (Date.now() < end) {
          var hit = this.urls().filter(function (u) {
            return list.some(function (r) { return new RegExp(r).test(u); });
          });
          if (hit.length) return true;
          Native.sleep(300);
        }
        return false;
      },
      block: function () {},
      loadHtml: function () {},
      setUserAgent: function () {},
      close: function () { Native.browser('close', '', 1000); }
    };
  }

  // ------------------------------------------------------------- toàn cục
  var store = {
    getItem: function (k) { return Native.storageGet(String(k)); },
    setItem: function (k, v) { Native.storageSet(String(k), String(v)); },
    removeItem: function (k) { Native.storageSet(String(k), null); },
    clear: function () { Native.storageClear(); }
  };
  try { Object.defineProperty(window, 'localStorage', { value: store, configurable: true }); } catch (e) {}
  window.cacheStorage = store;
  window.localCookie = {
    getCookie: function (url) { return Native.cookie(String(url || '')); },
    setCookie: function () {}
  };
  window.fetch = fetchSync;
  window.Html = {
    parse: parse,
    clean: function (html, tags) {
      var d = parse(html), keep = (tags || []).map(function (t) { return t.toUpperCase(); });
      Array.from(d._n[0].querySelectorAll('body *')).reverse().forEach(function (e) {
        if (keep.indexOf(e.nodeName) < 0) e.replaceWith.apply(e, Array.from(e.childNodes));
      });
      return d._n[0].querySelector('body').innerHTML;
    }
  };
  window.Http = {
    get: function (u) { return builder('GET', u); },
    post: function (u) { return builder('POST', u); }
  };
  window.Engine = { newBrowser: newBrowser };
  window.Response = {
    success: function (data, data2) { return { code: 0, data: data, data2: data2 }; },
    error: function (message) { return { code: 1, data: String(message) }; },
    // Nhờ app mở trang bằng WebView ẩn, đợi [selector] hiện ra rồi chạy lại
    // script này, thêm HTML của trang vào tham số cuối.
    browse: function (url, selector) { return { code: 2, data: String(url), data2: String(selector || 'a') }; }
  };
  var agent = 'Mozilla/5.0 (Linux; Android 14) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/126.0 Mobile Safari/537.36';
  window.UserAgent = {
    android: function () { return agent; },
    system: function () { return agent; },
    chrome: function () { return 'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/126.0 Safari/537.36'; }
  };
  window.sleep = function (ms) { Native.sleep(ms | 0); };
  window.Qt = { translate: function (t) { return t; } };
  window.Console = window.Log = { log: function () {} };
  window.Script = {
    execute: function (code, name, arg) { return new Function(code + '\nreturn ' + name + '(arguments[0]);')(arg); }
  };
  window.load = function (name) { throw new Error('Thiếu tệp ' + name); };
  if (!String.format) {
    String.format = function (f) {
      var args = arguments, i = 1;
      return f.replace(/%[sd]/g, function () { return args[i++]; });
    };
  }

  var configKeys = [];
  window.__run = function (code, args, config) {
    try {
      configKeys.forEach(function (k) { delete window[k]; });
      configKeys = Object.keys(config || {});
      configKeys.forEach(function (k) { window[k] = config[k]; });
      var fn = new Function('__args', code + '\n;return execute.apply(null, __args);');
      var result = fn(args);
      if (!result) return JSON.stringify({ code: 1, data: 'Trang không trả về dữ liệu.' });
      return JSON.stringify(result);
    } catch (e) {
      return JSON.stringify({ code: 1, data: String(e && e.message || e) });
    }
  };
})();
