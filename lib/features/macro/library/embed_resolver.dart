import 'dart:async';
import 'dart:collection';
import 'dart:convert';
import 'dart:io';

import 'dart:ui' show Size;
import 'package:flutter_inappwebview/flutter_inappwebview.dart';

import '../../../core/cookies.dart';
import '../../web/web_state.dart';
import 'macro_models.dart';

/// Luồng phát lấy được từ một trang nhúng.
class ResolveResult {
  const ResolveResult({
    required this.sources,
    required this.headers,
    required this.hls,
  });

  /// Nguồn đầu là "Tự động"; HLS có nhiều độ phân giải thì kèm 4K/2K/1080p...
  final List<StreamSource> sources;
  final Map<String, String> headers;
  final bool hls;
}

class _Hit {
  _Hit(this.url, this.referer, this.at);
  final String url;
  final String referer;
  final DateTime at;
}

class _Run {
  final List<_Hit> hits = [];
  final List<String> options = [];
  final List<String> seen = [];
  final List<String> clicked = [];
  String userAgent = '';
}

/// Chạy trang tập phim trong một WebView ẩn (không hiện ra, không vào web) để
/// bắt đường link video thật, rồi app phát bằng trình phát riêng.
/// Viết hoàn toàn bằng Flutter.
class EmbedResolver {
  EmbedResolver._();

  /// Ghi chú lần chạy gần nhất (để biết vì sao không bắt được luồng phát).
  static String lastLog = '';

  static final _mediaRe =
      RegExp(r'\.(m3u8|mp4|mpd)(\?|#|$)', caseSensitive: false);

  // Tên lựa chọn máy chủ/chất lượng thường gặp: "VIETSUB 4K V1", "4K"...
  static final _optionRe = RegExp(
      r'^(vietsub|thuyết minh|thuyet minh|lồng tiếng|long tieng)\s+(4k|2k|1080p?|720p?|480p?|360p?)(\s+v\d)?$|^(4k|2k|1080p?|720p?)$',
      caseSensitive: false);

  /// Gắn vào mọi khung của trang: bắt link video do trình phát yêu cầu và tự
  /// bấm nút phát.
  static const _hook = r'''
(function () {
  if (window.__cwHook) return;
  window.__cwHook = true;
  var re = /\.(m3u8|mp4|mpd)(\?|#|$)/i;
  function rep(u) {
    try {
      u = String(u);
      if (!re.test(u)) return;
      window.flutter_inappwebview.callHandler('cwMedia', u, location.href);
    } catch (e) {}
  }
  try {
    var of = window.fetch;
    if (of) window.fetch = function () {
      var u0 = ''; try { u0 = arguments[0] && arguments[0].url || arguments[0]; rep(u0); } catch (e) {}
      var p = of.apply(this, arguments);
      try {
        p.then(function (r) {
          try {
            var ct = (r.headers.get('content-type') || '').toLowerCase();
            if (ct.indexOf('mpegurl') >= 0 || ct.indexOf('video/') >= 0) {
              window.flutter_inappwebview.callHandler('cwMedia', String(r.url || u0) + '#ct.m3u8', location.href);
            }
          } catch (e) {}
        });
      } catch (e) {}
      return p;
    };
    var oo = XMLHttpRequest.prototype.open;
    XMLHttpRequest.prototype.open = function (m, u) {
      try { rep(u); } catch (e) {}
      try {
        var self = this, uu = String(u);
        this.addEventListener('readystatechange', function () {
          try {
            if (self.readyState === 2) {
              var ct = (self.getResponseHeader('content-type') || '').toLowerCase();
              if (ct.indexOf('mpegurl') >= 0) {
                window.flutter_inappwebview.callHandler('cwMedia', uu + '#ct.m3u8', location.href);
              }
            }
          } catch (e) {}
        });
      } catch (e) {}
      return oo.apply(this, arguments);
    };
    var d = Object.getOwnPropertyDescriptor(HTMLMediaElement.prototype, 'src');
    if (d && d.set) {
      Object.defineProperty(HTMLMediaElement.prototype, 'src', {
        get: d.get,
        set: function (v) { try { rep(v); } catch (e) {} return d.set.call(this, v); },
        configurable: true
      });
    }
  } catch (e) {}
  function scan() {
    try {
      document.querySelectorAll('video,source').forEach(function (e) {
        rep(e.currentSrc || e.src);
      });
    } catch (e) {}
  }
  var sel = ['.vjs-big-play-button', '.jw-icon-display', '.plyr__control--overlaid',
    '.play-button', '.btn-play', '.fp-play', '[aria-label="Play"]', '.mejs__overlay-button',
    'button.play', '.play'];
  function play() {
    try {
      sel.forEach(function (s) {
        var e = document.querySelector(s);
        if (e && e.offsetParent !== null) { try { e.click(); } catch (_) {} }
      });
      document.querySelectorAll('video').forEach(function (v) {
        try { v.muted = true; var p = v.play(); if (p && p.catch) p.catch(function () {}); } catch (_) {}
      });
    } catch (e) {}
  }
  setInterval(scan, 700);
  setInterval(play, 1300);
})();
''';

  static const _embedJs = r'''(function (pick) {
  if (window.__cwEmbed) return;
  window.__cwEmbed = true;
  var re = /^(vietsub|thuyết minh|thuyet minh|lồng tiếng|long tieng)\s+(4k|2k|1080p?|720p?|480p?|360p?)(\s+v\d)?$|^(4k|2k|1080p?|720p?)$/i;
  var n = function (s) { return (s || '').replace(/\s+/g, ' ').trim().toLowerCase(); };
  var tried = [];
  function score(t) {
    var l = t.toLowerCase(), v = 0;
    if (l.indexOf('vietsub') >= 0) v += 4;
    if (l.indexOf('1080') >= 0) v += 3;
    if (l.indexOf('v1') >= 0) v += 2;
    return v;
  }
  function options() {
    var out = [];
    document.querySelectorAll('a,button,li,span,div,option').forEach(function (e) {
      if (e.children.length > 1) return;
      var t = (e.textContent || '').replace(/\s+/g, ' ').trim();
      if (t.length < 2 || t.length > 30 || !re.test(t)) return;
      out.push({t: t, e: e});
    });
    return out;
  }
  function hasPlayer() {
    var f = document.querySelectorAll('iframe');
    for (var i = 0; i < f.length; i++) {
      var s = f[i].getAttribute('src') || '';
      if (s && s !== 'about:blank') return true;
    }
    return !!document.querySelector('video');
  }
  var clickedAt = 0;
  function pickOption() {
    if (hasPlayer() && clickedAt) return;
    var now = Date.now();
    if (clickedAt && now - clickedAt < 11000) return;
    var cand = options().filter(function (x) { return tried.indexOf(x.t) < 0; });
    if (!cand.length) return;
    var chosen = null;
    if (pick) {
      cand.forEach(function (x) { if (!chosen && n(x.t) === n(pick)) chosen = x; });
    }
    if (!chosen) {
      cand.sort(function (a, b) { return score(b.t) - score(a.t); });
      chosen = cand[0];
    }
    tried.push(chosen.t);
    var c = chosen.e.closest('a,button,li') || chosen.e;
    try { c.click(); clickedAt = now; } catch (e) {}
  }
  window.__cwGo = function () { try { window.postMessage('cwplay:' + Date.now(), '*'); } catch (e) {} };
  window.__cwStatus = function () { return hasPlayer() ? 'pinned' : ''; };
  // Địa chỉ của khung phát (iframe lớn nhất đã có nguồn), để app mở thẳng trang phát.
  window.__cwSrc = function () {
    var best = null, area = 0;
    document.querySelectorAll('iframe').forEach(function (f) {
      var s = f.src || '';
      if (!s || s === 'about:blank') return;
      var r = f.getBoundingClientRect();
      var a = r.width * r.height;
      if (a >= area) { area = a; best = f; }
    });
    return best ? best.src : '';
  };
  setInterval(function () { try { pickOption(); } catch (e) {} }, 700);
})(__PICK__);
''';

  /// Gắn vào mọi khung (kể cả iframe khác miền): chỉ phát khi nhận lệnh
  /// "cwplay" từ trang cha, rồi truyền tiếp xuống các khung con.
  static const frameHook = r'''
(function () {
  if (window.__cwFrame) return;
  window.__cwFrame = true;
  var go = false, goT = 0, doneT = 0;
  var sel = ['.vjs-big-play-button', '.jw-icon-display', '.plyr__control--overlaid',
    '.play-button', '.btn-play', '.fp-play', '[aria-label="Play"]', '.mejs__overlay-button',
    'button.play', '.play'];
  function msg() { return 'cwplay:' + goT; }
  function relay() {
    try {
      var f = document.querySelectorAll('iframe');
      for (var i = 0; i < f.length; i++) {
        try { f[i].contentWindow.postMessage(msg(), '*'); } catch (e) {}
      }
    } catch (e) {}
  }
  function play() {
    try {
      var vids = document.querySelectorAll('video');
      var playing = false;
      vids.forEach(function (v) { if (!v.paused && !v.ended) playing = true; });
      // Đã phát thì dừng hẳn lệnh này, để nút tạm dừng của người xem còn tác dụng.
      if (playing) { doneT = goT; go = false; return; }
      sel.forEach(function (s) {
        var e = document.querySelector(s);
        if (e && e.offsetParent !== null) { try { e.click(); } catch (_) {} }
      });
      vids.forEach(function (v) {
        try { var p = v.play(); if (p && p.catch) p.catch(function () {}); } catch (_) {}
      });
    } catch (e) {}
  }
  var fsSel = ['.vjs-fullscreen-control', '.jw-icon-fullscreen', '.plyr [data-plyr="fullscreen"]',
    '.fp-fullscreen', '.mejs__fullscreen-button button', 'button[title*="ull" i]',
    'button[aria-label*="ull" i]', '[class*="fullscreen" i]'];
  function full() {
    try {
      for (var i = 0; i < fsSel.length; i++) {
        var e = document.querySelector(fsSel[i]);
        if (e && e.offsetParent !== null) { e.click(); return; }
      }
      var v = document.querySelector('video');
      if (v && v.requestFullscreen) v.requestFullscreen();
    } catch (x) {}
  }
  window.addEventListener('message', function (e) {
    var d = e.data;
    if (typeof d === 'string' && d.indexOf('cwseek:') === 0) {
      var dl = +d.slice(7);
      try {
        var fr = document.querySelectorAll('iframe');
        for (var k = 0; k < fr.length; k++) { try { fr[k].contentWindow.postMessage(d, '*'); } catch (x) {} }
      } catch (x) {}
      try {
        document.querySelectorAll('video').forEach(function (v) {
          var end = isFinite(v.duration) ? v.duration : 1e9;
          v.currentTime = Math.max(0, Math.min(end, v.currentTime + dl));
        });
      } catch (x) {}
      return;
    }
    if (d === 'cwfull') {
      try {
        var f = document.querySelectorAll('iframe');
        for (var i = 0; i < f.length; i++) { try { f[i].contentWindow.postMessage('cwfull', '*'); } catch (x) {} }
      } catch (x) {}
      full();
      return;
    }
    if (typeof d !== 'string' || d.indexOf('cwplay:') !== 0) return;
    var t = +d.slice(7);
    // Bỏ qua lệnh đã xử lý xong hoặc quá cũ (tối đa 8 giây).
    if (!t || t <= doneT || Date.now() - t > 8000) return;
    go = true; goT = t;
    relay(); play();
  });
  setInterval(function () {
    if (!go) return;
    if (Date.now() - goT > 8000) { go = false; return; }
    play(); if (go) relay();
  }, 900);
  // Khi trang phát được mở thẳng (không nằm trong trang tập), app dùng hai hàm này.
  window.__cwSeek = function (d) { try { window.postMessage('cwseek:' + d, '*'); } catch (e) {} };
  window.__cwFull = function () { try { window.postMessage('cwfull', '*'); } catch (e) {} };
  if (!window.__cwGo) window.__cwGo = function () { try { window.postMessage('cwplay:' + Date.now(), '*'); } catch (e) {} };
  if (!window.__cwStatus) window.__cwStatus = function () { return document.querySelector('video') ? 'pinned' : ''; };
})();
''';


  /// Chạy trong trang nhúng hiện trong app: tự bấm chọn máy chủ, rồi ghim khung
  /// video phủ kín màn hình và ẩn mọi thứ còn lại của trang web.
  static String embedScript(String pick) =>
      _embedJs.replaceFirst('__PICK__', jsonEncode(pick));

  /// Liệt kê các lựa chọn máy chủ/chất lượng có trên trang (nếu có).
  static const optionsJs = r'''
(function () {
  var re = /^(vietsub|thuyết minh|thuyet minh|lồng tiếng|long tieng)\s+(4k|2k|1080p?|720p?|480p?|360p?)(\s+v\d)?$|^(4k|2k|1080p?|720p?)$/i;
  var out = [];
  document.querySelectorAll('a,button,li,span,div,option').forEach(function (e) {
    if (e.children.length > 1) return;
    var t = (e.textContent || '').replace(/\s+/g, ' ').trim();
    if (t.length < 2 || t.length > 30 || !re.test(t)) return;
    if (out.indexOf(t) < 0) out.push(t);
  });
  return out;
})();
''';

  static String _clickJs(String label) => '''
(function (label) {
  var n = function (s) { return (s || '').replace(/\\s+/g, ' ').trim().toLowerCase(); };
  var want = n(label);
  var els = document.querySelectorAll('a,button,li,span,div,option');
  for (var i = 0; i < els.length; i++) {
    var e = els[i];
    if (e.children.length <= 1 && n(e.textContent) === want) {
      var c = e.closest('a,button,li') || e;
      try { c.click(); return true; } catch (_) {}
    }
  }
  return false;
})(${jsonEncode(label)});
''';

  /// Các lựa chọn máy chủ/chất lượng của trang tập phim. Rỗng nếu không có.
  static Future<List<String>> options(String pageUrl,
      {bool Function()? cancelled}) async {
    final r = await _run(pageUrl,
        pick: '',
        wantMedia: false,
        timeout: const Duration(seconds: 14),
        cancelled: cancelled);
    return r.options;
  }

  /// Chạy ẩn trang tập phim và lấy link video. Null nếu không bắt được.
  static Future<ResolveResult?> resolve(String pageUrl,
      {String pick = '',
      Duration timeout = const Duration(seconds: 40),
      bool Function()? cancelled}) async {
    final run = await _run(pageUrl,
        pick: pick, wantMedia: true, timeout: timeout, cancelled: cancelled);
    final best = _best(run.hits);
    if (best == null) return null;
    final headers = <String, String>{
      'Referer': best.referer.isEmpty ? pageUrl : best.referer,
      if (run.userAgent.isNotEmpty) 'User-Agent': run.userAgent,
    };
    final origin = Uri.tryParse(headers['Referer']!);
    if (origin != null && origin.hasScheme && origin.host.isNotEmpty) {
      headers['Origin'] = '${origin.scheme}://${origin.host}';
    }
    // Cookie của chính WebView đã tải trang: nhiều nguồn khóa link theo phiên.
    final cookie = await _cookieFor([best.url, headers['Referer']!, pageUrl]);
    if (cookie.isNotEmpty) headers['Cookie'] = cookie;
    final hls = best.url.toLowerCase().contains('.m3u8');
    final sources = <StreamSource>[StreamSource('Tự động', best.url)];
    if (hls) {
      sources.addAll(await _variants(best.url, headers));
    }
    return ResolveResult(sources: sources, headers: headers, hls: hls);
  }

  /// Gộp cookie của WebView cho các địa chỉ liên quan thành một dòng `a=1; b=2`.
  static Future<String> _cookieFor(List<String> urls) async {
    final jar = <String, String>{};
    for (final u in urls) {
      try {
        // Cookie tài khoản (Google, YouTube...) không bao giờ gửi kèm sang máy chủ phim.
        if (!u.startsWith('http') || isAccountSite(u)) continue;
        final list = await CookieManager.instance().getCookies(url: WebUri(u));
        for (final c in list) {
          jar[c.name] = '${c.value}';
        }
      } catch (_) {}
    }
    return jar.entries.map((e) => '${e.key}=${e.value}').join('; ');
  }

  static _Hit? _best(List<_Hit> hits) {
    if (hits.isEmpty) return null;
    final hls = hits.where((h) => h.url.toLowerCase().contains('.m3u8')).toList();
    final pool = hls.isNotEmpty ? hls : hits;
    for (final h in pool) {
      final u = h.url.toLowerCase();
      if (u.contains('master') || u.contains('playlist') || u.contains('index')) {
        return h;
      }
    }
    return pool.first;
  }

  /// Đọc danh sách độ phân giải trong playlist chính của HLS.
  static Future<List<StreamSource>> _variants(
      String url, Map<String, String> headers) async {
    try {
      final client = HttpClient()
        ..connectionTimeout = const Duration(seconds: 8);
      final req = await client.getUrl(Uri.parse(url));
      headers.forEach(req.headers.set);
      final res = await req.close().timeout(const Duration(seconds: 10));
      if (res.statusCode != 200) {
        client.close();
        return const [];
      }
      final text = await res.transform(utf8.decoder).join();
      client.close();
      if (!text.contains('#EXT-X-STREAM-INF')) return const [];
      final base = Uri.parse(url);
      final out = <int, StreamSource>{};
      final lines = const LineSplitter().convert(text);
      for (var i = 0; i < lines.length; i++) {
        final l = lines[i];
        if (!l.startsWith('#EXT-X-STREAM-INF')) continue;
        final m = RegExp(r'RESOLUTION=(\d+)x(\d+)').firstMatch(l);
        var j = i + 1;
        while (j < lines.length && (lines[j].trim().isEmpty || lines[j].startsWith('#'))) {
          j++;
        }
        if (m == null || j >= lines.length) continue;
        final h = int.parse(m.group(2)!);
        final w = int.parse(m.group(1)!);
        final big = h > w ? h : w;
        final label = big >= 3000
            ? '4K'
            : big >= 2200
                ? '2K'
                : '${h > w ? w : h}p';
        out[big] = StreamSource(label, base.resolve(lines[j].trim()).toString());
      }
      final keys = out.keys.toList()..sort((a, b) => b.compareTo(a));
      return [for (final k in keys) out[k]!];
    } catch (_) {
      return const [];
    }
  }

  static Future<_Run> _run(
    String pageUrl, {
    required String pick,
    required bool wantMedia,
    required Duration timeout,
    bool Function()? cancelled,
  }) async {
    final out = _Run();
    final done = Completer<void>();
    final started = DateTime.now();
    DateTime? clickedAt;
    DateTime? firstAt;
    final pageHost = Uri.tryParse(pageUrl)?.host ?? '';

    // Trang có nút chọn máy chủ thì chỉ nhận link sau khi đã bấm một nút.
    void accept(String u, String ref) {
      if (!wantMedia) return;
      final isMedia = _mediaRe.hasMatch(u) || u.endsWith('#ct.m3u8');
      if (!isMedia) return;
      final now = DateTime.now();
      // Người xem chưa chọn máy chủ thì nhận luôn luồng của máy chủ mặc định
      // (khỏi bấm lại làm trang tải lần hai); đã chọn thì chờ bấm đúng nút.
      if (pick.isNotEmpty && out.options.isNotEmpty && clickedAt == null) return;
      if (clickedAt != null && now.isBefore(clickedAt!)) return;
      final clean = u.endsWith('#ct.m3u8') ? u.substring(0, u.length - 8) : u;
      if (out.hits.any((h) => h.url == clean)) return;
      out.hits.add(_Hit(clean, ref, now));
      firstAt ??= now;
    }

    final headless = HeadlessInAppWebView(
      initialSize: const Size(412, 760),
      initialUrlRequest: URLRequest(url: WebUri(pageUrl)),
      initialSettings: InAppWebViewSettings(
        javaScriptEnabled: true,
        javaScriptCanOpenWindowsAutomatically: false,
        supportMultipleWindows: false,
        // Cứng hóa: trang phim không đọc được tệp trong máy, bật cảnh báo trang độc hại.
        allowFileAccess: false,
        allowContentAccess: false,
        allowFileAccessFromFileURLs: false,
        allowUniversalAccessFromFileURLs: false,
        safeBrowsingEnabled: true,
        saveFormData: false,
        mediaPlaybackRequiresUserGesture: false,
        allowsInlineMediaPlayback: true,
        useOnLoadResource: true,
        // Trang ẩn chỉ cần lấy link video: không tải ảnh (poster, banner, ảnh bình luận) cho nhanh.
        blockNetworkImage: true,
        contentBlockers: WebState.instance.rules,
      ),
      initialUserScripts: UnmodifiableListView<UserScript>([
        UserScript(
          source: _hook,
          injectionTime: UserScriptInjectionTime.AT_DOCUMENT_START,
          forMainFrameOnly: false,
        ),
      ]),
      onWebViewCreated: (c) {
        c.addJavaScriptHandler(
          handlerName: 'cwMedia',
          callback: (args) {
            if (args.isNotEmpty) {
              accept('${args[0]}', args.length > 1 ? '${args[1]}' : pageUrl);
            }
            return null;
          },
        );
      },
      onLoadResource: (c, r) {
        final u = r.url?.toString() ?? '';
        if (out.seen.length < 300) out.seen.add(u);
        accept(u, pageUrl);
      },
      // Trang nhúng không được tự chuyển sang trang khác hay mở ứng dụng khác.
      shouldOverrideUrlLoading: (c, action) async {
        final u = action.request.url;
        if (u == null || !u.scheme.startsWith('http')) {
          return NavigationActionPolicy.CANCEL;
        }
        if (action.isForMainFrame &&
            !(action.hasGesture ?? false) &&
            pageHost.isNotEmpty &&
            u.host != pageHost &&
            started.difference(DateTime.now()).inSeconds.abs() > 2) {
          return NavigationActionPolicy.CANCEL;
        }
        return NavigationActionPolicy.ALLOW;
      },
      onCreateWindow: (c, a) async => false,
      onPermissionRequest: (c, r) async => PermissionResponse(
          resources: r.resources, action: PermissionResponseAction.DENY),
    );

    Timer? tick;
    var busy = false;
    void finish() {
      if (!done.isCompleted) done.complete();
    }

    try {
      await headless.run();
      tick = Timer.periodic(const Duration(milliseconds: 500), (_) async {
        if (done.isCompleted || busy) return;
        final now = DateTime.now();
        final elapsed = now.difference(started);
        if ((cancelled?.call() ?? false) || elapsed > timeout) {
          finish();
          return;
        }
        if (wantMedia &&
            firstAt != null &&
            now.difference(firstAt!) > const Duration(milliseconds: 1600)) {
          finish();
          return;
        }
        final c = headless.webViewController;
        if (c == null) return;
        busy = true;
        try {
          // Liệt kê tùy chọn máy chủ/chất lượng.
          final raw = await c.evaluateJavascript(source: optionsJs);
          if (raw is List) {
            for (final o in raw) {
              final s = '$o';
              if (_optionRe.hasMatch(s) && !out.options.contains(s)) {
                out.options.add(s);
              }
            }
          }
          if (out.userAgent.isEmpty) {
            final ua = await c.evaluateJavascript(source: 'navigator.userAgent');
            if (ua is String) out.userAgent = ua;
          }
          // Bấm tùy chọn đã chọn; không chọn thì tự thử lần lượt các máy chủ.
          if (wantMedia && out.options.isNotEmpty) {
            final stale = clickedAt != null &&
                out.hits.isEmpty &&
                now.difference(clickedAt!) > const Duration(seconds: 8);
            if (clickedAt == null || stale) {
              final next = _nextOption(out.options, pick, out.clicked);
              if (next != null) {
                final ok = await c.evaluateJavascript(source: _clickJs(next));
                out.clicked.add(next);
                if (ok == true) clickedAt = DateTime.now();
              }
            }
          }
          if (!wantMedia &&
              out.options.isNotEmpty &&
              elapsed > const Duration(seconds: 5)) {
            finish();
          }
        } catch (_) {
          // Trang đang tải lại: thử lần sau.
        }
        busy = false;
      });
      await done.future;
    } catch (_) {
      // Không chạy được WebView ẩn: coi như không bắt được link.
    } finally {
      tick?.cancel();
      try {
        await headless.dispose();
      } catch (_) {}
    }
    lastLog = _describe(out, pageUrl);
    return out;
  }

  /// Chọn tùy chọn để bấm: cái người dùng chọn trước, rồi ưu tiên 1080 V1...
  static String? _nextOption(
      List<String> options, String pick, List<String> tried) {
    if (pick.isNotEmpty && !tried.contains(pick)) return pick;
    int score(String o) {
      final l = o.toLowerCase();
      var v = 0;
      if (l.contains('vietsub')) v += 4;
      if (l.contains('1080')) v += 3;
      if (l.contains('v1')) v += 2;
      return v;
    }

    final rest = options.where((o) => !tried.contains(o)).toList()
      ..sort((a, b) => score(b).compareTo(score(a)));
    return rest.isEmpty ? null : rest.first;
  }

  static String _describe(_Run r, String pageUrl) {
    final hosts = <String>{};
    for (final u in r.seen) {
      final uri = Uri.tryParse(u);
      if (uri == null || uri.host.isEmpty) continue;
      final l = uri.path.toLowerCase();
      if (RegExp(r'\.(png|jpe?g|gif|webp|svg|css|woff2?|ico)$').hasMatch(l)) {
        continue;
      }
      hosts.add('${uri.host}${uri.path.length > 28 ? uri.path.substring(0, 28) : uri.path}');
    }
    final shown = hosts.take(10).join('\n');
    return 'Trang: $pageUrl\n'
        'Tùy chọn thấy: ${r.options.length}\n'
        'Đã bấm: ${r.clicked.isEmpty ? "chưa" : r.clicked.join(", ")}\n'
        'Link video bắt được: ${r.hits.length}\n'
        'Yêu cầu mạng: ${r.seen.length}\n$shown';
  }
}
