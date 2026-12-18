import 'dart:async';
import 'dart:collection';
import 'dart:convert';
import 'dart:io';

import 'dart:ui' show Size;
import 'package:flutter_inappwebview/flutter_inappwebview.dart';

import '../web/web_state.dart';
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
  String userAgent = '';
}

/// Chạy trang tập phim trong một WebView ẩn (không hiện ra, không vào web) để
/// bắt đường link video thật, rồi app phát bằng trình phát riêng.
/// Viết hoàn toàn bằng Flutter.
class EmbedResolver {
  EmbedResolver._();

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
      try { rep(arguments[0] && arguments[0].url || arguments[0]); } catch (e) {}
      return of.apply(this, arguments);
    };
    var oo = XMLHttpRequest.prototype.open;
    XMLHttpRequest.prototype.open = function (m, u) {
      try { rep(u); } catch (e) {}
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

  /// Liệt kê các lựa chọn máy chủ/chất lượng có trên trang (nếu có).
  static const _optionsJs = r'''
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
    final hls = best.url.toLowerCase().contains('.m3u8');
    final sources = <StreamSource>[StreamSource('Tự động', best.url)];
    if (hls) {
      sources.addAll(await _variants(best.url, headers));
    }
    return ResolveResult(sources: sources, headers: headers, hls: hls);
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

    void accept(String u, String ref) {
      if (!wantMedia || !_mediaRe.hasMatch(u)) return;
      final now = DateTime.now();
      // Đã chọn một tùy chọn thì chỉ nhận link sau khi bấm (trừ khi chờ quá lâu).
      if (pick.isNotEmpty &&
          clickedAt == null &&
          now.difference(started) < const Duration(seconds: 18)) {
        return;
      }
      if (clickedAt != null && now.isBefore(clickedAt!)) return;
      if (out.hits.any((h) => h.url == u)) return;
      out.hits.add(_Hit(u, ref, now));
      firstAt ??= now;
    }

    final headless = HeadlessInAppWebView(
      initialSize: const Size(412, 760),
      initialUrlRequest: URLRequest(url: WebUri(pageUrl)),
      initialSettings: InAppWebViewSettings(
        javaScriptEnabled: true,
        javaScriptCanOpenWindowsAutomatically: false,
        supportMultipleWindows: false,
        mediaPlaybackRequiresUserGesture: false,
        allowsInlineMediaPlayback: true,
        useOnLoadResource: true,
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
      onLoadResource: (c, r) => accept(r.url?.toString() ?? '', pageUrl),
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
          final raw = await c.evaluateJavascript(source: _optionsJs);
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
          // Bấm vào tùy chọn người dùng đã chọn.
          if (wantMedia && pick.isNotEmpty && clickedAt == null) {
            final ok = await c.evaluateJavascript(source: _clickJs(pick));
            if (ok == true) clickedAt = DateTime.now();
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
    return out;
  }
}
