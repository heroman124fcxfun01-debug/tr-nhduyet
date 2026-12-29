import 'package:flutter_inappwebview/flutter_inappwebview.dart';

import 'yt_library.dart';

/// Đồng bộ thư viện riêng với danh sách phát của tài khoản YouTube đang đăng nhập trong màn Xem.
/// App làm thay người dùng: đọc danh sách phát, đối chiếu với bộ sưu tập, rồi thêm/bớt video hai phía.
/// Dùng các lệnh nội bộ của chính trang YouTube (không công khai, YouTube đổi là có thể hỏng).
class YtSync {
  static bool busy = false;

  /// Rời app thì bật cờ này: lượt đang chạy dừng ở ranh giới giữa hai danh sách (không bỏ dở một danh sách).
  static bool stop = false;
  static const stopped = 'Đã tạm dừng đồng bộ vì bạn rời app.';

  // Chạy trong trang youtube.com đã đăng nhập: ký yêu cầu bằng cookie đăng nhập của trang rồi gọi lệnh.
  static const _body = r'''
try {
  const cfg = (window.ytcfg && window.ytcfg.get) ? window.ytcfg : null;
  if (!cfg) return { ok: false, error: 'no-ytcfg' };
  const key = cfg.get('INNERTUBE_API_KEY');
  const ctx0 = cfg.get('INNERTUBE_CONTEXT');
  if (!key || !ctx0) return { ok: false, error: 'no-ctx' };
  // Trang điện thoại trả dữ liệu khác; luôn hỏi bằng ngữ cảnh "WEB" để đọc được như bản máy tính.
  const ctx = JSON.parse(JSON.stringify(ctx0));
  const d = new Date();
  const ver = '2.' + d.getUTCFullYear() + String(d.getUTCMonth() + 1).padStart(2, '0') + String(d.getUTCDate()).padStart(2, '0') + '.00.00';
  ctx.client.clientName = 'WEB';
  ctx.client.clientVersion = ver;
  ctx.client.platform = 'DESKTOP';
  ctx.client.clientFormFactor = 'UNKNOWN_FORM_FACTOR';
  delete ctx.client.userAgent;
  delete ctx.client.mainAppWebInfo;
  function cookie(n) { const m = document.cookie.match(new RegExp('(?:^|; )' + n + '=([^;]*)')); return m ? m[1] : ''; }
  const sid = cookie('SAPISID') || cookie('__Secure-3PAPISID');
  if (!sid) return { ok: false, error: 'not-logged' };
  async function sha1(s) {
    const b = await crypto.subtle.digest('SHA-1', new TextEncoder().encode(s));
    return Array.from(new Uint8Array(b)).map(function (x) { return x.toString(16).padStart(2, '0'); }).join('');
  }
  async function call(path, body) {
    const origin = location.origin;
    const ts = Math.floor(Date.now() / 1000);
    const hash = await sha1(ts + ' ' + sid + ' ' + origin);
    const r = await fetch('/youtubei/v1/' + path + '?key=' + key + '&prettyPrint=false', {
      method: 'POST',
      credentials: 'include',
      headers: {
        'Content-Type': 'application/json',
        'Authorization': 'SAPISIDHASH ' + ts + '_' + hash,
        'X-Origin': origin,
        'X-Goog-AuthUser': '0',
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
  if (op === 'lists') {
    const out = {};
    function grab(d) {
      walk(d, function (o) {
        if (o.playlistId && o.title && !o.videoId && !o.watchEndpoint) {
          const t = text(o.title);
          if (t) out[o.playlistId] = t;
        }
        const l = o.lockupViewModel;
        if (l && l.contentType === 'LOCKUP_CONTENT_TYPE_PLAYLIST' && l.contentId) {
          const m = l.metadata && l.metadata.lockupMetadataViewModel;
          const t = m ? text(m.title) : '';
          if (t) out[l.contentId] = t;
        }
      });
    }
    grab(await call('browse', { browseId: 'FEplaylist_aggregation' }));
    if (!Object.keys(out).length) grab(await call('browse', { browseId: 'FElibrary' }));
    const lists = Object.keys(out)
      .filter(function (id) { return !/^(RD|LL|WL|UU|OL)/.test(id); })
      .map(function (id) { return { id: id, title: out[id] }; });
    return { ok: true, lists: lists };
  }
  if (op === 'items') {
    let d = await call('browse', { browseId: 'VL' + a.id });
    const first = d;
    const items = [];
    let pages = 0;
    while (d && pages < 15) {
      pages++;
      let tok = '';
      walk(d, function (o) {
        const p = o.playlistVideoRenderer;
        if (p && p.videoId) items.push({ id: p.videoId, title: text(p.title) });
        const l = o.lockupViewModel;
        const g = o.gridVideoRenderer || o.videoRenderer || o.compactVideoRenderer || o.playlistPanelVideoRenderer;
        if (g && typeof g.videoId === 'string' && g.videoId.length === 11) {
          items.push({ id: g.videoId, title: text(g.title) });
        }
        if (l && /VIDEO/.test(l.contentType || '') && typeof l.contentId === 'string' && l.contentId.length === 11) {
          const m = l.metadata && l.metadata.lockupMetadataViewModel;
          items.push({ id: l.contentId, title: m ? text(m.title) : '' });
        }
        const c = o.continuationItemRenderer;
        if (c && c.continuationEndpoint && c.continuationEndpoint.continuationCommand) {
          tok = c.continuationEndpoint.continuationCommand.token || tok;
        }
      });
      if (!tok) break;
      d = await call('browse', { continuation: tok });
    }
    if (!items.length) {
      // Dự phòng khi YouTube đổi cấu trúc: lấy mọi mục có mã video 11 ký tự (kèm tiêu đề) hoặc liên kết phát trong chính danh sách này.
      walk(first, function (o) {
        if (typeof o.videoId === 'string' && o.videoId.length === 11 && o.title) {
          items.push({ id: o.videoId, title: text(o.title) });
        }
        const w = o.watchEndpoint;
        if (w && typeof w.videoId === 'string' && w.videoId.length === 11 && w.playlistId === a.id) {
          items.push({ id: w.videoId, title: '' });
        }
      });
    }
    const seen = {};
    return { ok: true, items: items.filter(function (x) { if (seen[x.id]) return false; seen[x.id] = 1; return true; }) };
  }
  if (op === 'edit') {
    const acts = [];
    if (a.name) acts.push({ action: 'ACTION_SET_PLAYLIST_NAME', playlistName: a.name });
    (a.add || []).forEach(function (v) { acts.push({ action: 'ACTION_ADD_VIDEO', addedVideoId: v }); });
    (a.del || []).forEach(function (v) { acts.push({ action: 'ACTION_REMOVE_VIDEO_BY_VIDEO_ID', removedVideoId: v }); });
    for (let i = 0; i < acts.length; i += 25) {
      const d = await call('browse/edit_playlist', { playlistId: a.id, actions: acts.slice(i, i + 25) });
      if (d.status && d.status !== 'STATUS_SUCCEEDED') return { ok: false, error: 'edit-failed' };
    }
    return { ok: true };
  }
  if (op === 'create') {
    const d = await call('playlist/create', { title: a.title, privacyStatus: 'PRIVATE', videoIds: a.ids || [] });
    if (!d.playlistId) return { ok: false, error: 'create-failed' };
    return { ok: true, id: d.playlistId };
  }
  return { ok: false, error: 'bad-op' };
} catch (e) {
  return { ok: false, error: String(e && e.message ? e.message : e) };
}
''';

  static Future<Map<String, dynamic>> _js(InAppWebViewController c, String op,
      [Map<String, dynamic>? a]) async {
    final r = await c.callAsyncJavaScript(
        functionBody: _body, arguments: {'op': op, 'a': a ?? <String, dynamic>{}});
    if (r == null) throw 'Không chạy được lệnh trong trang.';
    if (r.error != null) throw '${r.error}';
    final v = r.value;
    if (v is! Map) throw 'YouTube trả lời lạ.';
    final m = Map<String, dynamic>.from(v);
    if (m['ok'] != true) throw '${m['error']}';
    return m;
  }

  static String friendly(Object e) {
    final s = '$e';
    if (s.contains('not-logged')) return 'Chưa đăng nhập Google ở mục YouTube.';
    if (s.contains('no-ytcfg') || s.contains('no-ctx')) {
      return 'Trang chưa sẵn sàng. Mở trang chủ YouTube rồi thử lại.';
    }
    if (s.contains('http 401') || s.contains('http 403')) {
      return 'YouTube từ chối. Thử đăng nhập lại.';
    }
    if (s.contains('edit-failed')) return 'YouTube không nhận thao tác thêm/bớt video.';
    return 'Đồng bộ lỗi: $s';
  }

  /// Chạy một lượt đồng bộ; trả về dòng tóm tắt để báo người dùng.
  static Future<String> run(InAppWebViewController c, YtLibrary lib) async {
    if (busy) return 'Đang đồng bộ...';
    busy = true;
    try {
      final host = (await c.getUrl())?.host ?? '';
      if (!host.contains('youtube.com')) {
        return 'Trang chưa sẵn sàng, thử lại sau.';
      }
      final lr = await _js(c, 'lists');
      final remote = [
        for (final e in (lr['lists'] as List))
          (id: '${(e as Map)['id']}', title: '${e['title']}')
      ];
      final noItems = <String>[];
      var renamed = 0, created = 0, pulled = 0, pushed = 0, removedL = 0, removedR = 0, madeRemote = 0;

      for (final r in remote) {
        if (stop) {
          lib.changed(); // giữ phần đã làm xong
          return stopped;
        }
        YtColl? coll;
        for (final x in lib.colls) {
          if (x.plId == r.id) coll = x;
        }
        if (coll == null) {
          for (final x in lib.colls) {
            if (x.plId.isEmpty && x.name.toLowerCase() == r.title.toLowerCase()) {
              coll = x;
              break;
            }
          }
        }
        if (coll == null) {
          coll = YtColl(r.title);
          lib.colls.add(coll);
          created++;
        }
        coll.plId = r.id;

        // Đổi tên: bên nào đổi so với lần đồng bộ trước thì bên kia theo.
        var renameRemote = '';
        final sn = coll.snapName ?? r.title;
        if (coll.name != sn) {
          renameRemote = coll.name;
          renamed++;
        } else if (r.title != sn) {
          coll.name = r.title;
          renamed++;
        }
        coll.snapName = coll.name;

        final ir = await _js(c, 'items', {'id': r.id});
        final ritems = [
          for (final e in (ir['items'] as List))
            (id: '${(e as Map)['id']}', title: '${e['title']}')
        ];
        if (ritems.isEmpty) noItems.add(r.title);
        final R = [for (final x in ritems) x.id];
        final L = [for (final x in coll.items) x.id];
        final rset = R.toSet(), lset = L.toSet();
        final S = coll.snap;
        List<String> addLocal, delLocal = [], addRemote, delRemote = [];
        if (S == null) {
          addLocal = [for (final x in R) if (!lset.contains(x)) x];
          addRemote = [for (final x in L) if (!rset.contains(x)) x];
        } else {
          final sset = S.toSet();
          addLocal = [
            for (final x in R) if (!sset.contains(x) && !lset.contains(x)) x
          ];
          delLocal = [
            for (final x in S) if (!rset.contains(x) && lset.contains(x)) x
          ];
          addRemote = [
            for (final x in L) if (!sset.contains(x) && !rset.contains(x)) x
          ];
          delRemote = [
            for (final x in S) if (!lset.contains(x) && rset.contains(x)) x
          ];
        }
        if (addRemote.isNotEmpty || delRemote.isNotEmpty || renameRemote.isNotEmpty) {
          await _js(c, 'edit', {
            'id': r.id,
            'add': addRemote,
            'del': delRemote,
            if (renameRemote.isNotEmpty) 'name': renameRemote,
          });
        }
        coll.items.removeWhere((x) => delLocal.contains(x.id));
        final titles = {for (final x in ritems) x.id: x.title};
        for (final id in addLocal) {
          coll.items.add(YtItem(id, titles[id] ?? ''));
        }
        coll.snap = [for (final x in coll.items) x.id];
        pulled += addLocal.length;
        pushed += addRemote.length;
        removedL += delLocal.length;
        removedR += delRemote.length;
      }

      // Bộ sưu tập chỉ có ở app: tạo danh sách phát riêng tư tương ứng trên YouTube.
      for (final coll in lib.colls.toList()) {
        if (coll.plId.isNotEmpty || coll.items.isEmpty) continue;
        if (stop) {
          lib.changed();
          return stopped;
        }
        final ids = [for (final x in coll.items) x.id];
        final cr = await _js(c, 'create', {'title': coll.name, 'ids': ids});
        coll.plId = '${cr['id']}';
        coll.snap = ids;
        coll.snapName = coll.name;
        madeRemote++;
        pushed += ids.length;
      }
      lib.changed();

      final parts = <String>[];
      if (created > 0) parts.add('thêm $created bộ sưu tập từ YouTube');
      if (madeRemote > 0) parts.add('tạo $madeRemote danh sách phát trên YouTube');
      if (pulled > 0) parts.add('nhận $pulled video');
      if (pushed > 0) parts.add('đẩy $pushed video lên');
      if (renamed > 0) parts.add('đổi tên $renamed bộ sưu tập');
      if (removedL + removedR > 0) parts.add('xóa ${removedL + removedR} video');
      if (noItems.isNotEmpty) {
        parts.add('không đọc được video của: ${noItems.join(', ')}');
      }
      return parts.isEmpty
          ? 'Đã đồng bộ, hai bên đã khớp nhau.'
          : 'Đã đồng bộ: ${parts.join(', ')}.';
    } catch (e) {
      return friendly(e);
    } finally {
      busy = false;
    }
  }
}
