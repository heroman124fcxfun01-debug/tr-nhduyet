import 'dart:convert';

import 'package:flutter_inappwebview/flutter_inappwebview.dart';

import '../../core/film_key.dart';
import '../../core/text_utils.dart';
import '../../core/video_ctl.dart';
import '../macro/library/macro_models.dart';
import '../macro/library/macro_store.dart';
import 'web_state.dart';

/// Tự lưu tập và phút đang xem cho tab mở từ trang nguồn hoặc từ bìa trong Tủ phim,
/// và tua lại đúng phút đó khi mở lại. Dựa vào tin báo video của [VideoCtl]
/// (nên cần bật điều khiển video của app).
class WatchTracker {
  WatchTracker._();

  /// Video ngắn hơn 5 phút coi là quảng cáo hay đoạn clip, không lưu.
  static const _minSeconds = 300;

  /// Phải xem được chừng này mới tạo bìa mới (lướt qua thì không lưu).
  static const _newAfter = 30;

  static const _metaJs = r'''
(function () {
  function m(p) {
    var e = document.querySelector('meta[property="' + p + '"],meta[name="' + p + '"]');
    return e ? (e.content || '') : '';
  }
  var img = m('og:image') || m('twitter:image');
  if (!img) { var v = document.querySelector('video[poster]'); if (v) img = v.poster; }
  if (!img) {
    var best = null, area = 0;
    document.querySelectorAll('img').forEach(function (i) {
      var a = (i.naturalWidth || 0) * (i.naturalHeight || 0);
      if (a > area) { area = a; best = i; }
    });
    if (best) img = best.currentSrc || best.src;
  }
  try { if (img) img = new URL(img, location.href).href; } catch (e) {}
  return JSON.stringify({ title: m('og:title') || document.title || '', cover: img || '' });
})()
''';

  /// Tên và ảnh bìa của trang đang mở.
  static Future<({String title, String cover})> pageMeta(
      InAppWebViewController c, String fallbackTitle) async {
    try {
      final raw = await c.evaluateJavascript(source: _metaJs);
      if (raw is String) {
        final j = jsonDecode(raw) as Map<String, dynamic>;
        final title = '${j['title'] ?? ''}'.trim();
        return (title: title.isEmpty ? fallbackTitle : title, cover: '${j['cover'] ?? ''}');
      }
    } catch (_) {}
    return (title: fallbackTitle, cover: '');
  }

  static bool _tracks(BrowserTab t) =>
      !t.incognito &&
      (t.fromSource || (t.shelfKey != null && !t.shelfKey!.startsWith('m:')));

  /// Gọi cho mọi dòng console của tab. [toast] báo cho người dùng khi tua lại.
  static Future<void> onConsole(BrowserTab t, InAppWebViewController c, String message,
      {required void Function(String) toast}) async {
    if (!message.startsWith(VideoCtl.vcPrefix) || !_tracks(t)) return;
    final url = t.url;
    if (!url.startsWith('http')) return;
    final double pos, dur;
    final bool playing;
    try {
      final j = jsonDecode(message.substring(VideoCtl.vcPrefix.length)) as Map<String, dynamic>;
      if (j['has'] != 1) return;
      pos = (j['t'] as num?)?.toDouble() ?? 0;
      dur = (j['d'] as num?)?.toDouble() ?? 0;
      playing = j['p'] == true;
    } catch (_) {
      return;
    }
    if (dur < _minSeconds) return;
    final store = MacroStore.instance;
    await store.load();
    final now = DateTime.now().millisecondsSinceEpoch;

    // Trang (tập) mới: xem có phút đã lưu cho đúng link này không.
    if (t.watchUrl != url) {
      t.watchUrl = url;
      t.resumeAt = 0;
      t.resumeTries = 0;
      t.savedAt = 0;
      final item = store.webFilm(t.title, url, preferKey: t.shelfKey);
      if (item != null && item.resumeUrl.split('#').first == url.split('#').first) {
        final saved = item.positionMs / 1000;
        final length = item.durationMs / 1000;
        if (saved > _newAfter &&
            saved < length * 0.95 &&
            (dur - length).abs() < length * 0.1 &&
            pos < saved - 15) {
          t.resumeAt = saved;
        }
      }
    }

    // Đang tua lại: chờ tới nơi rồi mới ghi, kẻo phút đầu phim đè mất phút đã lưu.
    if (t.resumeAt > 0) {
      if (pos >= t.resumeAt - 5) {
        t.resumeAt = 0;
      } else if (!playing || now - t.resumeSentAt < 2000) {
        return;
      } else if (t.resumeTries < 4) {
        if (t.resumeTries == 0) toast('Xem tiếp từ ${formatClock((t.resumeAt * 1000).round())}');
        t.resumeTries++;
        t.resumeSentAt = now;
        await VideoCtl.send(c, 'seek', t.resumeAt);
        return;
      } else {
        t.resumeAt = 0; // trình phát không cho tua: thôi, lưu theo chỗ đang xem
      }
    }

    if (pos < 10 || t.watchBusy || now - t.savedAt < (playing ? 5000 : 1000)) return;
    t.watchBusy = true;
    try {
      var item = store.webFilm(t.title, url, preferKey: t.shelfKey);
      if (item == null) {
        if (pos < _newAfter) return;
        final meta = await pageMeta(c, t.title);
        if (t.url != url) return; // đã sang trang khác trong lúc đọc tên
        item = store.shelf['web|$url'] ??
            MovieItem(
                extId: 'web',
                url: url,
                title: meta.title.isEmpty ? Uri.parse(url).host : cleanTitle(meta.title),
                cover: meta.cover);
      }
      t.shelfKey = item.key;
      t.savedAt = now;
      await store.saveWebProgress(item,
          url: url,
          pageTitle: t.title,
          positionMs: (pos * 1000).round(),
          durationMs: (dur * 1000).round());
    } finally {
      t.watchBusy = false;
    }
  }
}
