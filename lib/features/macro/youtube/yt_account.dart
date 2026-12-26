import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_inappwebview/flutter_inappwebview.dart';

import 'yt_fast.dart';
import 'yt_native_player.dart';

/// Một đoạn danh sách theo tài khoản; [next] rỗng là hết.
class YtFeedPage {
  const YtFeedPage(this.items, this.next);
  final List<YtVideo> items;
  final String next;
}

/// Video theo tài khoản YouTube đang đăng nhập trong app (đề xuất ở trang chủ, kênh đăng ký).
///
/// Một WebView ẩn mở m.youtube.com bằng chính phiên đăng nhập đó rồi gọi lệnh nội bộ của trang (cách làm như
/// YtSync, KaraFeed). Cookie và SAPISID không rời WebView: Dart chỉ nhận danh sách video, không lưu gì thêm.
/// Lệnh nội bộ không công khai, YouTube đổi thì phần đọc trong [reader] phải sửa theo.
class YtAccount extends ChangeNotifier {
  YtAccount._();
  static final YtAccount i = YtAccount._();

  static const home = 'FEwhat_to_watch';
  static const subscriptions = 'FEsubscriptions';

  HeadlessInAppWebView? _web;
  Future<InAppWebViewController>? _open;
  Timer? _idle;

  /// Trong app đang có phiên đăng nhập YouTube hay không (chỉ xem tên cookie, không dùng giá trị).
  Future<bool> hasSession() async {
    try {
      final list = await CookieManager.instance().getCookies(url: WebUri('https://m.youtube.com'));
      return list.any((c) => c.name == 'SAPISID' || c.name == '__Secure-3PAPISID');
    } catch (_) {
      return false;
    }
  }

  /// Đăng nhập / đăng xuất xong: bỏ trang ẩn còn giữ phiên cũ và báo màn hình nạp lại.
  void changed() {
    _drop();
    notifyListeners();
  }

  void _drop() {
    _idle?.cancel();
    _idle = null;
    final web = _web;
    _web = null;
    _open = null;
    web?.dispose();
  }

  Future<InAppWebViewController> _start() async {
    final ready = Completer<InAppWebViewController>();
    ready.future.ignore();
    final web = HeadlessInAppWebView(
      initialUrlRequest: URLRequest(url: WebUri('https://m.youtube.com/')),
      initialSettings: InAppWebViewSettings(
        javaScriptEnabled: true,
        userAgent: YtFast.mobileUa,
        mediaPlaybackRequiresUserGesture: true,
        // Trang ẩn chỉ để lấy dữ liệu: khỏi tải ảnh cho đỡ tốn mạng.
        blockNetworkImage: true,
        allowFileAccess: false,
        allowContentAccess: false,
        saveFormData: false,
        safeBrowsingEnabled: true,
        supportMultipleWindows: false,
      ),
      onLoadStop: (c, _) {
        if (!ready.isCompleted) ready.complete(c);
      },
      onReceivedError: (c, req, err) {
        if (req.isForMainFrame == true && !ready.isCompleted) {
          ready.completeError('Không tải được YouTube: ${err.description}');
        }
      },
    );
    _web = web;
    await web.run();
    return ready.future.timeout(const Duration(seconds: 25), onTimeout: () => throw 'Quá thời gian tải YouTube.');
  }

  /// Lấy [browseId] ([home] hoặc [subscriptions]); đưa lại [token] để lấy đoạn kế.
  Future<YtFeedPage> feed(String browseId, {String token = ''}) async {
    _idle?.cancel();
    await YtFast.init();
    final opening = _open ??= _start();
    try {
      final c = await opening;
      for (var n = 0; n < 8; n++) {
        final r = await c.callAsyncJavaScript(functionBody: '$reader\n$_call', arguments: {
          'a': {'browse': browseId, 'token': token}
        }).timeout(const Duration(seconds: 25), onTimeout: () => throw 'Mạng chậm quá, thử lại sau.');
        if (r == null) throw 'Không chạy được lệnh trong trang.';
        if (r.error != null) throw '${r.error}';
        final v = r.value;
        if (v is! Map) throw 'YouTube trả lời lạ.';
        if (v['ok'] == true) {
          return YtFeedPage([for (final e in (v['items'] as List)) video(e as Map)], '${v['next'] ?? ''}');
        }
        final error = '${v['error']}';
        // Trang nạp xong chưa chắc đã có cấu hình ngay: chờ một chút rồi thử lại.
        if (error != 'no-ytcfg') throw error;
        await Future<void>.delayed(const Duration(milliseconds: 500));
      }
      throw 'Trang YouTube chưa sẵn sàng, thử lại sau.';
    } catch (_) {
      // Chỉ bỏ đúng trang ẩn của lần gọi này (có thể đã có trang mới sau khi đổi tài khoản).
      if (identical(_open, opening)) _drop();
      rethrow;
    } finally {
      // Không dùng nữa thì đóng trang ẩn để nhẹ máy.
      if (_web != null) _idle = Timer(const Duration(minutes: 3), _drop);
    }
  }

  static YtVideo video(Map<dynamic, dynamic> m) {
    final id = '${m['id']}';
    var seconds = 0;
    for (final part in '${m['dur'] ?? ''}'.split(':')) {
      seconds = seconds * 60 + (int.tryParse(part.trim()) ?? 0);
    }
    final thumb = '${m['thumb'] ?? ''}';
    return YtVideo(
      url: 'https://www.youtube.com/watch?v=$id',
      title: '${m['title'] ?? ''}',
      uploader: '${m['author'] ?? ''}',
      thumb: thumb.isEmpty ? 'https://i.ytimg.com/vi/$id/mqdefault.jpg' : thumb,
      avatar: '${m['avatar'] ?? ''}',
      // YouTube trả sẵn chữ tiếng Việt ("1,2 N lượt xem", "2 ngày trước").
      date: [m['views'], m['pub']].map((e) => '${e ?? ''}').where((s) => s.isNotEmpty).join(' · '),
      duration: seconds,
      live: m['live'] == true,
    );
  }

  static String friendly(Object e) {
    final s = '$e';
    if (s.contains('not-logged') || s.contains('http 401') || s.contains('http 403')) {
      return 'Phiên đăng nhập đã hết hạn. Hãy đăng nhập lại.';
    }
    if (s.contains('http 429')) return 'YouTube đang giới hạn tạm thời, thử lại sau ít phút.';
    return s;
  }

  // Chạy trong trang youtube.com đã đăng nhập: trang tự ký bằng cookie của nó rồi gọi lệnh "browse".
  static const _call = r'''
try {
  const cfg = (window.ytcfg && window.ytcfg.get) ? window.ytcfg : null;
  if (!cfg) return { ok: false, error: 'no-ytcfg' };
  const key = cfg.get('INNERTUBE_API_KEY');
  const ctx0 = cfg.get('INNERTUBE_CONTEXT');
  if (!key || !ctx0) return { ok: false, error: 'no-ytcfg' };
  function cookie(n) { const m = document.cookie.match(new RegExp('(?:^|; )' + n + '=([^;]*)')); return m ? m[1] : ''; }
  const sid = cookie('SAPISID') || cookie('__Secure-3PAPISID');
  if (!sid) return { ok: false, error: 'not-logged' };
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
  const ts = Math.floor(Date.now() / 1000);
  const sum = await crypto.subtle.digest('SHA-1', new TextEncoder().encode(ts + ' ' + sid + ' ' + location.origin));
  const hash = Array.from(new Uint8Array(sum)).map(function (x) { return x.toString(16).padStart(2, '0'); }).join('');
  const headers = {
    'Content-Type': 'application/json',
    'Authorization': 'SAPISIDHASH ' + ts + '_' + hash,
    'X-Origin': location.origin,
    'X-Goog-AuthUser': String(cfg.get('SESSION_INDEX') || 0),
    'X-Youtube-Client-Name': '1',
    'X-Youtube-Client-Version': ver
  };
  const channel = cfg.get('DELEGATED_SESSION_ID');
  if (channel) headers['X-Goog-PageId'] = channel;
  const body = a.token ? { context: ctx, continuation: a.token } : { context: ctx, browseId: a.browse };
  const r = await fetch('/youtubei/v1/browse?key=' + key + '&prettyPrint=false',
    { method: 'POST', credentials: 'include', headers: headers, body: JSON.stringify(body) });
  if (!r.ok) return { ok: false, error: 'http ' + r.status };
  return readFeed(await r.json());
} catch (e) {
  return { ok: false, error: String(e && e.message ? e.message : e) };
}
''';

  /// Đọc dữ liệu YouTube trả về thành danh sách video; bỏ quảng cáo và Shorts.
  static const reader = r'''
function readFeed(data) {
  function text(t) {
    if (!t) return '';
    if (typeof t === 'string') return t;
    if (t.simpleText) return t.simpleText;
    if (t.runs) return t.runs.map(function (x) { return x.text; }).join('');
    return t.content || '';
  }
  function pick(list) {
    if (!list || !list.length) return '';
    let best = list[0];
    list.forEach(function (x) {
      const w = x.width || 0, b = best.width || 0;
      if (w <= 720 ? (b > 720 || w >= b) : (b > 720 && w < b)) best = x;
    });
    const u = best.url || '';
    return u.indexOf('//') === 0 ? 'https:' + u : u;
  }
  function find(o, key, out) {
    if (!o || typeof o !== 'object') return out;
    if (!Array.isArray(o) && o[key]) out.push(o[key]);
    for (const k in o) find(o[k], key, out);
    return out;
  }
  const items = [], seen = {};
  let next = '';
  function add(v) {
    if (!v.id || v.id.length !== 11 || !v.title || seen[v.id]) return;
    seen[v.id] = 1;
    items.push(v);
  }
  function classic(r) {
    if (r.navigationEndpoint && r.navigationEndpoint.reelWatchEndpoint) return;
    let dur = text(r.lengthText), live = false, short = false;
    (r.thumbnailOverlays || []).forEach(function (x) {
      const t = x.thumbnailOverlayTimeStatusRenderer;
      if (!t) return;
      if (t.style === 'LIVE') live = true;
      else if (t.style === 'SHORTS') short = true;
      else dur = dur || text(t.text);
    });
    if (short) return;
    (r.badges || []).forEach(function (b) {
      if (b.metadataBadgeRenderer && /LIVE/.test(b.metadataBadgeRenderer.style || '')) live = true;
    });
    const ch = r.channelThumbnailSupportedRenderers && r.channelThumbnailSupportedRenderers.channelThumbnailWithLinkRenderer;
    add({
      id: r.videoId,
      title: text(r.title) || text(r.headline),
      author: text(r.ownerText) || text(r.longBylineText) || text(r.shortBylineText),
      avatar: pick(ch && ch.thumbnail && ch.thumbnail.thumbnails) || pick(r.channelThumbnail && r.channelThumbnail.thumbnails),
      thumb: pick(r.thumbnail && r.thumbnail.thumbnails),
      dur: dur,
      views: text(r.shortViewCountText) || text(r.viewCountText),
      pub: text(r.publishedTimeText),
      live: live
    });
  }
  function lockup(l) {
    if (l.contentType !== 'LOCKUP_CONTENT_TYPE_VIDEO') return;
    const m = (l.metadata && l.metadata.lockupMetadataViewModel) || {};
    const rows = ((m.metadata || {}).contentMetadataViewModel || {}).metadataRows || [];
    let author = '', info = [];
    rows.forEach(function (row, i) {
      const parts = (row.metadataParts || []).map(function (p) { return text(p.text); }).filter(Boolean);
      if (i === 0 && rows.length > 1) author = parts[0] || '';
      else info = info.concat(parts);
    });
    let dur = '', live = false;
    find(l.contentImage, 'thumbnailBadgeViewModel', []).forEach(function (b) {
      const t = text(b.text);
      if (/LIVE/.test(b.badgeStyle || '')) live = true;
      else if (/\d:\d\d/.test(t)) dur = dur || t;
    });
    const av = find(m.image, 'avatarViewModel', [])[0];
    const img = find(l.contentImage, 'thumbnailViewModel', [])[0];
    add({
      id: l.contentId,
      title: text(m.title),
      author: author,
      avatar: pick(av && av.image && av.image.sources),
      thumb: pick(img && img.image && img.image.sources),
      dur: dur,
      views: info[0] || '',
      pub: info[1] || '',
      live: live
    });
  }
  const skip = /^(adSlotRenderer|promotedVideoRenderer|promotedSparklesWebRenderer|searchPyvRenderer|reelShelfRenderer|shortsLockupViewModel|reelItemRenderer|feedFilterChipBarRenderer)$/;
  const video = /^(videoRenderer|compactVideoRenderer|gridVideoRenderer|videoWithContextRenderer|playlistVideoRenderer)$/;
  (function walk(o) {
    if (!o || typeof o !== 'object') return;
    if (Array.isArray(o)) { o.forEach(walk); return; }
    for (const k in o) {
      const v = o[k];
      if (!v || typeof v !== 'object' || skip.test(k)) continue;
      if (video.test(k)) classic(v);
      else if (k === 'lockupViewModel') lockup(v);
      else if (k === 'continuationItemRenderer' || k === 'continuationItemViewModel') {
        find(v, 'continuationCommand', []).forEach(function (c) { if (c.token) next = c.token; });
      } else walk(v);
    }
  })(data);
  return { ok: true, items: items, next: next };
}
''';
}
