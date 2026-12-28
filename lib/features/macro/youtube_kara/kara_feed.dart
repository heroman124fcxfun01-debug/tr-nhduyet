import 'dart:async';

import 'package:flutter_inappwebview/flutter_inappwebview.dart';

import 'kara_models.dart';
import '../../../core/yt_jar.dart';

/// Lấy danh sách video từ YouTube: một WebView ẩn mở m.youtube.com, rồi gọi lệnh nội bộ của chính trang đó
/// (tìm kiếm, trang chủ) và đọc kết quả thành danh sách để app tự vẽ bằng Flutter.
/// Không cần đăng nhập. YouTube đổi cách trả dữ liệu thì chỉ phải sửa phần đọc trong script bên dưới.
class KaraFeed {
  KaraFeed._();
  static final KaraFeed i = KaraFeed._();

  static const _ua =
      'Mozilla/5.0 (Linux; Android 14; Pixel 8) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/124.0.0.0 Mobile Safari/537.36';

  HeadlessInAppWebView? _h;
  InAppWebViewController? _c;
  Completer<void>? _ready;

  static const _body = r'''
try {
  const cfg = (window.ytcfg && window.ytcfg.get) ? window.ytcfg : null;
  if (!cfg) return { ok: false, error: 'no-ytcfg' };
  const key = cfg.get('INNERTUBE_API_KEY');
  const ctx0 = cfg.get('INNERTUBE_CONTEXT');
  if (!key || !ctx0) return { ok: false, error: 'no-ctx' };
  const ctx = JSON.parse(JSON.stringify(ctx0));
  const d = new Date();
  const ver = '2.' + d.getUTCFullYear() + String(d.getUTCMonth() + 1).padStart(2, '0') + String(d.getUTCDate()).padStart(2, '0') + '.00.00';
  ctx.client.clientName = 'WEB';
  ctx.client.clientVersion = ver;
  ctx.client.platform = 'DESKTOP';
  ctx.client.clientFormFactor = 'UNKNOWN_FORM_FACTOR';
  ctx.client.hl = 'vi';
  ctx.client.gl = 'VN';
  delete ctx.client.userAgent;
  delete ctx.client.mainAppWebInfo;
  async function call(path, body) {
    const r = await fetch('/youtubei/v1/' + path + '?key=' + key + '&prettyPrint=false', {
      method: 'POST',
      credentials: 'include',
      headers: {
        'Content-Type': 'application/json',
        'X-Youtube-Client-Name': '1',
        'X-Youtube-Client-Version': ver
      },
      body: JSON.stringify(Object.assign({ context: ctx }, body))
    });
    if (!r.ok) throw new Error('http ' + r.status);
    return await r.json();
  }
  function text(t) {
    if (!t) return '';
    if (typeof t === 'string') return t;
    if (t.simpleText) return t.simpleText;
    if (t.runs) return t.runs.map(function (x) { return x.text; }).join('');
    if (t.content) return t.content;
    return '';
  }
  function walk(o, f) {
    if (!o || typeof o !== 'object') return;
    if (Array.isArray(o)) { o.forEach(function (x) { walk(x, f); }); return; }
    f(o);
    for (const k in o) walk(o[k], f);
  }
  const items = [];
  let next = '';
  function grab(data) {
    walk(data, function (o) {
      const r = o.videoRenderer || o.compactVideoRenderer || o.gridVideoRenderer || o.videoWithContextRenderer;
      if (r && r.videoId) {
        let dur = text(r.lengthText);
        if (!dur && r.thumbnailOverlays) {
          r.thumbnailOverlays.forEach(function (x) {
            if (x.thumbnailOverlayTimeStatusRenderer) dur = dur || text(x.thumbnailOverlayTimeStatusRenderer.text);
          });
        }
        let live = false;
        try { live = JSON.stringify(r.badges || []).indexOf('LIVE') >= 0; } catch (e) {}
        items.push({
          id: r.videoId,
          title: text(r.title) || text(r.headline),
          author: text(r.ownerText) || text(r.longBylineText) || text(r.shortBylineText),
          dur: dur,
          views: text(r.shortViewCountText) || text(r.viewCountText),
          pub: text(r.publishedTimeText),
          live: live
        });
      }
      const l = o.lockupViewModel;
      if (l && l.contentType === 'LOCKUP_CONTENT_TYPE_VIDEO' && l.contentId) {
        const m = l.metadata && l.metadata.lockupMetadataViewModel;
        let author = '', views = '', pub = '', dur = '';
        const rows = (m && m.metadata && m.metadata.contentMetadataViewModel && m.metadata.contentMetadataViewModel.metadataRows) || [];
        rows.forEach(function (row, i) {
          const parts = (row.metadataParts || []).map(function (p) { return p.text ? text(p.text) : ''; });
          if (i === 0 && parts[0]) author = parts[0];
          else { views = views || parts[0] || ''; pub = pub || parts[1] || ''; }
        });
        walk(l.contentImage, function (q) {
          const b = q.thumbnailBadgeViewModel;
          if (b && !dur) { const t = text(b.text); if (/\d:\d\d/.test(t)) dur = t; }
        });
        items.push({ id: l.contentId, title: m ? text(m.title) : '', author: author, dur: dur, views: views, pub: pub, live: false });
      }
      const c = o.continuationItemRenderer;
      if (c && c.continuationEndpoint && c.continuationEndpoint.continuationCommand) {
        next = c.continuationEndpoint.continuationCommand.token || next;
      }
    });
  }
  let data;
  if (a.token) data = await call(a.path, { continuation: a.token });
  else if (a.path === 'search') data = await call('search', { query: a.q, params: 'EgIQAQ==' });
  else data = await call('browse', { browseId: 'FEwhat_to_watch' });
  grab(data);
  const seen = {};
  const out = items.filter(function (x) {
    if (!x.title || seen[x.id]) return false;
    seen[x.id] = 1;
    return true;
  });
  return { ok: true, items: out, next: next };
} catch (e) {
  return { ok: false, error: String(e && e.message ? e.message : e) };
}
''';

  void _reset() {
    final h = _h;
    _h = null;
    _c = null;
    _ready = null;
    h?.dispose();
  }

  Future<InAppWebViewController> _ensure() async {
    if (_h == null) {
      final ready = Completer<void>();
      _ready = ready;
      ready.future.ignore();
      final h = HeadlessInAppWebView(
        initialUrlRequest: URLRequest(url: WebUri('https://m.youtube.com/')),
        initialSettings: YtJar.mark(InAppWebViewSettings(
          javaScriptEnabled: true,
          userAgent: _ua,
          mediaPlaybackRequiresUserGesture: true,
          allowFileAccess: false,
          allowContentAccess: false,
          allowFileAccessFromFileURLs: false,
          allowUniversalAccessFromFileURLs: false,
          saveFormData: false,
          safeBrowsingEnabled: true,
          supportMultipleWindows: false,
        )),
        onWebViewCreated: (c) => _c = c,
        onLoadStop: (c, u) {
          if (!ready.isCompleted) ready.complete();
        },
        onReceivedError: (c, req, err) {
          if (req.isForMainFrame == true && !ready.isCompleted) {
            ready.completeError('Không tải được trang YouTube: ${err.description}');
          }
        },
      );
      _h = h;
      await h.run();
    }
    try {
      await _ready!.future.timeout(const Duration(seconds: 25),
          onTimeout: () => throw 'Quá thời gian tải trang YouTube.');
    } catch (_) {
      _reset();
      rethrow;
    }
    final c = _c;
    if (c == null) {
      _reset();
      throw 'Trang YouTube chưa sẵn sàng.';
    }
    return c;
  }

  Future<KPage> _run(Map<String, dynamic> args) async {
    final c = await _ensure();
    Map<String, dynamic>? res;
    // Trang YouTube nạp xong chưa chắc đã có cấu hình sẵn: thử lại vài lần.
    for (var i = 0; i < 6; i++) {
      final r = await c.callAsyncJavaScript(functionBody: _body, arguments: {'a': args});
      if (r == null) throw 'Không chạy được lệnh trong trang.';
      if (r.error != null) throw '${r.error}';
      final v = r.value;
      if (v is! Map) throw 'YouTube trả lời lạ.';
      final m = Map<String, dynamic>.from(v);
      if (m['ok'] == true) {
        res = m;
        break;
      }
      final err = '${m['error']}';
      if (err == 'no-ytcfg' || err == 'no-ctx') {
        await Future<void>.delayed(const Duration(milliseconds: 700));
        continue;
      }
      throw err;
    }
    if (res == null) {
      _reset();
      throw 'Trang YouTube chưa sẵn sàng, thử lại sau.';
    }
    return KPage([
      for (final e in (res['items'] as List)) KVideo.fromMap(e as Map),
    ], '${res['next'] ?? ''}');
  }

  /// Tìm video. Gọi lại với [token] để lấy trang kế.
  Future<KPage> search(String q, {String token = ''}) =>
      _run({'path': 'search', 'q': q, 'token': token});

  /// Trang chủ gợi ý.
  Future<KPage> home({String token = ''}) => _run({'path': 'browse', 'token': token});

  static String friendly(Object e) {
    final s = '$e';
    if (s.contains('http 429')) return 'YouTube đang giới hạn tạm thời, thử lại sau ít phút.';
    if (s.contains('http 4') || s.contains('http 5')) return 'YouTube từ chối ($s).';
    return s;
  }
}
