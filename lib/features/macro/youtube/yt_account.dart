import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_inappwebview/flutter_inappwebview.dart';

import '../../../core/cookies.dart';
import '../../music/ytm/ytm_session.dart';
import 'yt_fast.dart';
import 'yt_native_player.dart';

/// Một đoạn danh sách theo tài khoản; [next] rỗng là hết. [shorts] là các video ngắn nằm xen trong đó.
class YtFeedPage {
  const YtFeedPage(this.items, this.next, [this.shorts = const [], this.note = '']);

  /// Danh sách trống: lời nhắn của YouTube (hoặc tên khối nhận được) để biết vì sao.
  final String note;
  final List<YtVideo> items;
  final List<YtVideo> shorts;
  final String next;
}

/// Một danh sách phát trong thư viện của tài khoản.
class YtPlaylist {
  const YtPlaylist(this.id, this.title, this.sub, this.thumb);
  final String id;
  final String title;

  /// Số video ("12 video"), có thể rỗng.
  final String sub;
  final String thumb;
}

/// Tên, tên kênh (@...) và ảnh của tài khoản đang đăng nhập.
class YtProfile {
  const YtProfile({required this.name, this.handle = '', this.photo = ''});
  final String name;
  final String handle;
  final String photo;
}

/// Dữ liệu theo tài khoản YouTube đang đăng nhập trong app (đề xuất, đăng ký, thư viện, Shorts).
///
/// Một WebView ẩn mở m.youtube.com bằng chính phiên đăng nhập đó rồi gọi lệnh nội bộ của trang (cách làm như
/// YtSync, KaraFeed). Cookie và SAPISID không rời WebView: Dart chỉ nhận danh sách video, không lưu gì thêm.
/// Lệnh nội bộ không công khai, YouTube đổi thì phần đọc trong [reader] phải sửa theo.
class YtAccount extends ChangeNotifier {
  YtAccount._();
  static final YtAccount i = YtAccount._();

  static const home = 'FEwhat_to_watch';
  static const subscriptions = 'FEsubscriptions';
  static const history = 'FEhistory';
  static const liked = 'VLLL';
  static const watchLater = 'VLWL';

  HeadlessInAppWebView? _web;
  Future<InAppWebViewController>? _open;
  Timer? _idle;

  /// Trong app đang có phiên đăng nhập YouTube hay không (chỉ xem tên cookie, không dùng giá trị).
  Future<bool> hasSession() async {
    final list = await siteCookies('https://m.youtube.com');
    return list.any((c) => c.name == 'SAPISID' || c.name == '__Secure-3PAPISID');
  }

  /// Đăng nhập / đăng xuất xong: bỏ trang ẩn còn giữ phiên cũ và báo màn hình nạp lại.
  void changed() {
    _drop();
    notifyListeners();
  }

  /// Đăng xuất Google khỏi cả app (tab web và YouTube Music dùng chung kho cookie này).
  Future<void> signOut() async {
    _drop();
    await wipeSites(googleSites);
    await YtmSession.i.clear();
    changed();
  }

  void _drop() {
    _idle?.cancel();
    _idle = null;
    final web = _web;
    _web = null;
    _open = null;
    web?.dispose();
  }

  /// Chạy [f] trong trang youtube.com ẩn (đồng bộ thư viện dùng chung trang này).
  Future<T> withPage<T>(Future<T> Function(InAppWebViewController c) f) async {
    _idle?.cancel();
    await YtFast.init();
    final opening = _open ??= _start();
    try {
      return await f(await opening);
    } catch (_) {
      if (identical(_open, opening)) _drop();
      rethrow;
    } finally {
      if (_web != null) {
        _idle?.cancel();
        _idle = Timer(const Duration(minutes: 3), _drop);
      }
    }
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

  /// Chạy lệnh [op] trong trang ẩn, trả về kết quả khi lệnh báo thành công.
  Future<Map<dynamic, dynamic>> _run(String op, [Map<String, dynamic> args = const {}]) async {
    _idle?.cancel();
    await YtFast.init();
    final opening = _open ??= _start();
    var broken = true;
    try {
      final c = await opening;
      for (var n = 0; n < 8; n++) {
        final r = await c.callAsyncJavaScript(functionBody: '$reader\n$_call', arguments: {
          'a': {'op': op, ...args}
        }).timeout(const Duration(seconds: 25), onTimeout: () => throw 'Mạng chậm quá, thử lại sau.');
        if (r == null) throw 'Không chạy được lệnh trong trang.';
        if (r.error != null) throw '${r.error}';
        final v = r.value;
        if (v is! Map) throw 'YouTube trả lời lạ.';
        if (v['ok'] == true) return v;
        final error = '${v['error']}';
        // Trang nạp xong chưa chắc đã có cấu hình ngay: chờ một chút rồi thử lại.
        if (error != 'no-ytcfg') {
          broken = false; // trang vẫn tốt, chỉ là YouTube từ chối lệnh này
          throw error;
        }
        await Future<void>.delayed(const Duration(milliseconds: 500));
      }
      throw 'Trang YouTube chưa sẵn sàng, thử lại sau.';
    } catch (_) {
      // Chỉ bỏ đúng trang ẩn của lần gọi này (có thể đã có trang mới sau khi đổi tài khoản).
      if (broken && identical(_open, opening)) _drop();
      rethrow;
    } finally {
      // Không dùng nữa thì đóng trang ẩn để nhẹ máy.
      if (_web != null) {
        _idle?.cancel();
        _idle = Timer(const Duration(minutes: 3), _drop);
      }
    }
  }

  static List<YtVideo> _videos(Object? list) => [for (final e in (list as List? ?? [])) video(e as Map)];

  /// Lấy danh sách [browseId] ([home], [subscriptions], [history]...); đưa lại [token] để lấy đoạn kế.
  Future<YtFeedPage> feed(String browseId, {String token = ''}) async {
    final v = await _run('feed', {'browse': browseId, 'token': token});
    return YtFeedPage(_videos(v['items']), '${v['next'] ?? ''}', _videos(v['shorts']), '${v['note'] ?? ''}');
  }

  /// Các danh sách phát của tài khoản (mục "Danh sách phát" trong Thư viện của YouTube).
  /// Xem sau và Video đã thích đã có ô riêng nên bỏ ra; "danh sách kết hợp" tự sinh (RD...) cũng bỏ.
  Future<List<YtPlaylist>> playlists() async {
    final v = await _run('feed', {'browse': 'FEplaylist_aggregation', 'token': ''});
    return [
      for (final e in (v['lists'] as List? ?? []))
        if (e is Map && !const ['WL', 'LL'].contains('${e['id']}') && !'${e['id']}'.startsWith('RD'))
          YtPlaylist('${e['id']}', '${e['title'] ?? ''}', '${e['sub'] ?? ''}', '${e['thumb'] ?? ''}'),
    ];
  }

  /// Dãy Shorts như mục Shorts của YouTube (đã đăng nhập thì theo tài khoản); có [seed] thì là dãy phát
  /// sau video đó; [token] để lấy đoạn kế. Chưa đăng nhập vẫn lấy được.
  Future<YtFeedPage> reel({String seed = '', String token = ''}) async {
    final v = await _run('reel', {'seed': seed, 'token': token});
    return YtFeedPage(const [], '${v['next'] ?? ''}', _videos(v['shorts']));
  }

  Future<YtProfile> me() async {
    final v = await _run('me');
    return YtProfile(name: '${v['name'] ?? ''}', handle: '${v['handle'] ?? ''}', photo: '${v['photo'] ?? ''}');
  }

  static String videoId(String url) => Uri.tryParse(url)?.queryParameters['v'] ?? '';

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
    if (s.contains('no-account')) return 'YouTube chưa nhận phiên đăng nhập này. Hãy đăng nhập lại.';
    if (s.contains('not-logged') || s.contains('http 401') || s.contains('http 403')) {
      return 'Phiên đăng nhập đã hết hạn. Hãy đăng nhập lại.';
    }
    if (s.contains('http 429')) return 'YouTube đang giới hạn tạm thời, thử lại sau ít phút.';
    return s;
  }

  // Chạy trong trang youtube.com: đã đăng nhập thì trang tự ký bằng cookie của nó rồi gọi lệnh nội bộ.
  static const _call = r'''
try {
  const cfg = (window.ytcfg && window.ytcfg.get) ? window.ytcfg : null;
  if (!cfg) return { ok: false, error: 'no-ytcfg' };
  const key = cfg.get('INNERTUBE_API_KEY');
  const ctx0 = cfg.get('INNERTUBE_CONTEXT');
  if (!key || !ctx0) return { ok: false, error: 'no-ytcfg' };
  function cookie(n) { const m = document.cookie.match(new RegExp('(?:^|; )' + n + '=([^;]*)')); return m ? m[1] : ''; }
  const sid = cookie('SAPISID') || cookie('__Secure-3PAPISID');
  // Dãy Shorts xem được cả khi chưa đăng nhập; còn lại đều cần phiên.
  if (!sid && a.op !== 'reel') return { ok: false, error: 'not-logged' };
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
  const headers = {
    'Content-Type': 'application/json',
    'X-Youtube-Client-Name': '1',
    'X-Youtube-Client-Version': ver
  };
  if (sid) {
    const ts = Math.floor(Date.now() / 1000);
    const sum = await crypto.subtle.digest('SHA-1', new TextEncoder().encode(ts + ' ' + sid + ' ' + location.origin));
    const hash = Array.from(new Uint8Array(sum)).map(function (x) { return x.toString(16).padStart(2, '0'); }).join('');
    headers['Authorization'] = 'SAPISIDHASH ' + ts + '_' + hash;
    headers['X-Origin'] = location.origin;
    headers['X-Goog-AuthUser'] = String(cfg.get('SESSION_INDEX') || 0);
    const channel = cfg.get('DELEGATED_SESSION_ID');
    if (channel) headers['X-Goog-PageId'] = channel;
  }
  async function call(path, body) {
    const r = await fetch('/youtubei/v1/' + path + '?key=' + key + '&prettyPrint=false', {
      method: 'POST', credentials: 'include', headers: headers,
      body: JSON.stringify(Object.assign({ context: ctx }, body))
    });
    if (!r.ok) throw new Error('http ' + r.status);
    return await r.json();
  }
  if (a.op === 'me') {
    const h = find(await call('account/account_menu', {}), 'activeAccountHeaderRenderer', [])[0];
    if (!h) return { ok: false, error: 'no-account' };
    return { ok: true, name: text(h.accountName), handle: text(h.channelHandle) || text(h.email),
      photo: pick(h.accountPhoto && h.accountPhoto.thumbnails) };
  }
  if (a.op === 'reel') {
    // Tham số mở dãy (protobuf: mã video và mấy cờ cố định), đúng dạng trình xem Shorts trên web gửi.
    let params = a.token, first = null;
    if (!params && !a.seed) {
      // Như bấm mục Shorts: xin video đầu rồi tới dãy phát sau nó.
      const d1 = await call('reel/reel_item_watch',
        { inputType: 'REEL_WATCH_INPUT_TYPE_SEEDLESS', params: 'CA8%3D', disablePlayerResponse: true });
      const w = d1.replacementEndpoint && d1.replacementEndpoint.reelWatchEndpoint;
      if (w && w.videoId) first = { id: w.videoId, thumb: pick(w.thumbnail && w.thumbnail.thumbnails) };
      params = d1.sequenceContinuation || (w && w.sequenceParams);
      if (!params) return { ok: true, shorts: first ? [first] : [], next: '' };
    }
    if (!params) {
      const bytes = [0x0a, a.seed.length];
      for (let i = 0; i < a.seed.length; i++) bytes.push(a.seed.charCodeAt(i));
      bytes.push(0x2a, 2, 0x18, 5, 0x50, 25, 0x68, 0);
      params = encodeURIComponent(btoa(String.fromCharCode.apply(null, bytes)));
    }
    const d2 = await call('reel/reel_watch_sequence', { sequenceParams: params });
    const shorts = first ? [first] : [];
    (d2.entries || []).forEach(function (e) {
      const w = e.command && e.command.reelWatchEndpoint;
      if (!w || !w.videoId || (w.adClientParams && w.adClientParams.isAd)) return;
      shorts.push({ id: w.videoId, thumb: pick(w.thumbnail && w.thumbnail.thumbnails) });
    });
    let next = '';
    find(d2.continuationEndpoint, 'continuationCommand', []).forEach(function (c) { if (c.token) next = c.token; });
    return { ok: true, shorts: shorts, next: next };
  }
  const body = a.token ? { continuation: a.token } : { browseId: a.browse };
  return readFeed(await call('browse', body));
} catch (e) {
  return { ok: false, error: String(e && e.message ? e.message : e) };
}
''';

  /// Đọc dữ liệu YouTube trả về thành danh sách video và Shorts; bỏ quảng cáo.
  static const reader = r'''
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
function readFeed(data) {
  const items = [], shorts = [], lists = [], seen = {};
  let next = '';
  function addList(id, title, sub, thumb) {
    if (!id || !title || seen['list ' + id]) return;
    seen['list ' + id] = 1;
    lists.push({ id: id, title: title, sub: sub, thumb: thumb });
  }
  function add(list, v) {
    if (!v.id || v.id.length !== 11 || seen[v.id] || (list === items && !v.title)) return;
    seen[v.id] = 1;
    list.push(v);
  }
  function classic(r) {
    let dur = text(r.lengthText), live = false,
      short = !!(r.navigationEndpoint && r.navigationEndpoint.reelWatchEndpoint);
    (r.thumbnailOverlays || []).forEach(function (x) {
      const t = x.thumbnailOverlayTimeStatusRenderer;
      if (!t) return;
      if (t.style === 'LIVE') live = true;
      else if (t.style === 'SHORTS') short = true;
      else dur = dur || text(t.text);
    });
    (r.badges || []).forEach(function (b) {
      if (b.metadataBadgeRenderer && /LIVE/.test(b.metadataBadgeRenderer.style || '')) live = true;
    });
    const ch = r.channelThumbnailSupportedRenderers && r.channelThumbnailSupportedRenderers.channelThumbnailWithLinkRenderer;
    add(short ? shorts : items, {
      id: r.videoId,
      title: text(r.title) || text(r.headline),
      author: text(r.ownerText) || text(r.longBylineText) || text(r.shortBylineText),
      avatar: pick(ch && ch.thumbnail && ch.thumbnail.thumbnails) || pick(r.channelThumbnail && r.channelThumbnail.thumbnails),
      thumb: pick(r.thumbnail && r.thumbnail.thumbnails),
      dur: dur,
      views: text(r.shortViewCountText) || text(r.viewCountText) || text(r.videoInfo),
      pub: text(r.publishedTimeText),
      live: live
    });
  }
  function lockup(l) {
    if (l.contentType === 'LOCKUP_CONTENT_TYPE_PLAYLIST') {
      const md = (l.metadata && l.metadata.lockupMetadataViewModel) || {};
      const badge = find(l.contentImage, 'thumbnailBadgeViewModel', [])[0];
      const cover = find(l.contentImage, 'thumbnailViewModel', [])[0];
      addList(l.contentId, text(md.title), badge ? text(badge.text) : '',
        pick(cover && cover.image && cover.image.sources));
      return;
    }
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
    add(items, {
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
  function reelItem(r) {
    add(shorts, { id: r.videoId, title: text(r.headline), views: text(r.viewCountText),
      thumb: pick(r.thumbnail && r.thumbnail.thumbnails) });
  }
  function shortsLockup(l) {
    const tap = find(l.onTap, 'reelWatchEndpoint', [])[0];
    if (!tap) return;
    const over = l.overlayMetadata || {};
    const row = (over.secondRow && over.secondRow.metadataParts) || [];
    const img = find(l.thumbnailViewModel || l.thumbnail, 'sources', [])[0];
    add(shorts, { id: tap.videoId, title: text(over.primaryText),
      views: text(over.secondaryText) || (row[0] ? text(row[0].text) : ''),
      thumb: pick(img) || pick(tap.thumbnail && tap.thumbnail.thumbnails) });
  }
  const skip = /^(adSlotRenderer|promotedVideoRenderer|promotedSparklesWebRenderer|searchPyvRenderer|feedFilterChipBarRenderer)$/;
  const video = /^(videoRenderer|compactVideoRenderer|gridVideoRenderer|videoWithContextRenderer|playlistVideoRenderer)$/;
  const shelf = /^(reelShelfRenderer|richShelfRenderer|shelfRenderer)$/;
  (function walk(o, inShelf) {
    if (!o || typeof o !== 'object') return;
    if (Array.isArray(o)) { o.forEach(function (x) { walk(x, inShelf); }); return; }
    for (const k in o) {
      const v = o[k];
      if (!v || typeof v !== 'object' || skip.test(k)) continue;
      if (video.test(k)) classic(v);
      else if (k === 'lockupViewModel') lockup(v);
      else if (k === 'gridPlaylistRenderer' || k === 'playlistRenderer') {
        addList(v.playlistId, text(v.title), text(v.videoCountShortText) || text(v.videoCountText),
          pick(v.thumbnail && v.thumbnail.thumbnails));
      } else if (k === 'reelItemRenderer') reelItem(v);
      else if (k === 'shortsLockupViewModel') shortsLockup(v);
      else if (k === 'continuationItemRenderer' || k === 'continuationItemViewModel') {
        // "Xem thêm" bên trong một dãy ngang không phải đoạn kế của cả danh sách.
        if (!inShelf) find(v, 'continuationCommand', []).forEach(function (c) { if (c.token) next = c.token; });
      } else walk(v, inShelf || shelf.test(k));
    }
  })(data, false);
  let note = '';
  if (!items.length && !shorts.length && !lists.length) {
    // Dạng lạ: vớt mọi mục có mã video và tên.
    (function dig(o) {
      if (!o || typeof o !== 'object') return;
      if (Array.isArray(o)) { o.forEach(dig); return; }
      if (o.contentId && o.metadata) lockup(Object.assign({}, o, { contentType: 'LOCKUP_CONTENT_TYPE_VIDEO' }));
      else if (typeof o.videoId === 'string' && (o.title || o.headline)) classic(o);
      for (const k in o) if (!skip.test(k)) dig(o[k]);
    })(data);
  }
  if (!items.length && !shorts.length && !lists.length) {
    // Vẫn trống: lấy lời nhắn YouTube gửi kèm, không có thì ghi tên các khối để còn biết đường sửa.
    const msg = find(data, 'messageRenderer', []).concat(find(data, 'backgroundPromoRenderer', []))[0];
    if (msg) note = text(msg.text) || text(msg.title);
    if (!note) {
      const kinds = {};
      (function names(o) {
        if (!o || typeof o !== 'object') return;
        for (const k in o) {
          if (/(Renderer|ViewModel)$/.test(k)) kinds[k.replace(/(Renderer|ViewModel)$/, '')] = 1;
          names(o[k]);
        }
      })(data.contents || data);
      if (Object.keys(kinds).length) note = 'mã: ' + Object.keys(kinds).slice(0, 8).join(', ');
    }
  }
  return { ok: true, items: items, shorts: shorts, lists: lists, next: next, note: note };
}
''';
}
