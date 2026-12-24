import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_inappwebview/flutter_inappwebview.dart';

import '../../core/toast.dart';
import '../../core/widgets/glass.dart';
import 'music_models.dart';
import 'music_store.dart';
import 'music_yt.dart';

/// Một nền tảng nghe nhạc có mục riêng (YouTube Music, Spotify...). Trang web của nền tảng mở trong app,
/// người dùng tự đăng nhập; app đọc danh sách phát hiện trên trang rồi đưa vào thư viện riêng.
class MusicPlatform {
  const MusicPlatform({
    required this.id,
    required this.url,
    required this.playlistHref,
    this.libraryUrl = '',
    this.trackHref = '',
    this.artistHref = '',
    this.trackSel = '',
    this.artistSel = '',
  });

  final String id;
  final String url;
  final String libraryUrl;

  /// Mẫu (regex) link tới một danh sách phát / album.
  final String playlistHref;

  /// Mẫu link tới một bài; hoặc [trackSel] là bộ chọn CSS của chữ tên bài.
  final String trackHref;
  final String artistHref;
  final String trackSel;
  final String artistSel;

  MusicSrc get src => musicSrc(id);

  Map<String, dynamic> get cfg => {
        'playlistHref': playlistHref,
        'trackHref': trackHref,
        'artistHref': artistHref,
        'trackSel': trackSel,
        'artistSel': artistSel,
      };
}

const List<MusicPlatform> kMusicPlatforms = [
  MusicPlatform(
    id: 'ytmusic',
    url: 'https://music.youtube.com',
    libraryUrl: 'https://music.youtube.com/library/playlists',
    playlistHref: r'(playlist\?list=|browse/VL)',
    trackHref: r'watch\?v=',
    artistHref: r'(channel/|browse/UC)',
  ),
  MusicPlatform(
    id: 'spotify',
    url: 'https://open.spotify.com',
    playlistHref: r'open\.spotify\.com/(playlist|album)/',
    trackHref: r'/track/',
    artistHref: r'/artist/',
  ),
  MusicPlatform(
    id: 'zing',
    url: 'https://zingmp3.vn',
    libraryUrl: 'https://zingmp3.vn/mymusic/playlist',
    playlistHref: r'zingmp3\.vn/(album|playlist)/',
    trackHref: r'/bai-hat/',
  ),
  MusicPlatform(
    id: 'soundcloud',
    url: 'https://soundcloud.com',
    libraryUrl: 'https://soundcloud.com/you/library',
    playlistHref: r'soundcloud\.com/[^/]+/sets/',
    trackSel: 'a.trackItem__trackTitle, a.soundTitle__title',
    artistSel: 'a.trackItem__username, a.soundTitle__username',
  ),
  MusicPlatform(
    id: 'deezer',
    url: 'https://www.deezer.com',
    playlistHref: r'deezer\.com/[a-z]{2}/(playlist|album)/',
    trackHref: r'/track/',
    artistHref: r'/artist/',
  ),
];

const String _uaDesktop =
    'Mozilla/5.0 (X11; Linux x86_64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/124.0.0.0 Safari/537.36';

// Gom các link danh sách phát đang hiện trong trang.
const String _listJs = r'''
const re = new RegExp(cfg.playlistHref);
const seen = new Set();
const out = [];
document.querySelectorAll('a[href]').forEach(function (a) {
  const h = a.href;
  if (!re.test(h)) return;
  const u = h.split('#')[0];
  if (seen.has(u)) return;
  let name = (a.getAttribute('aria-label') || a.textContent || '').replace(/\s+/g, ' ').trim();
  if (!name || name.length > 120) {
    const img = a.querySelector('img');
    name = img ? (img.alt || '') : '';
  }
  if (!name) return;
  seen.add(u);
  out.push({ url: u, name: name });
});
return JSON.stringify(out);
''';

// Đọc các bài trong trang, vừa đọc vừa cuộn để lấy cả danh sách dài (trang chỉ dựng phần đang nhìn thấy).
const String _scrapeJs = r'''
const trackRe = cfg.trackHref ? new RegExp(cfg.trackHref) : null;
const artistRe = cfg.artistHref ? new RegExp(cfg.artistHref) : null;
const plRe = cfg.playlistHref ? new RegExp(cfg.playlistHref) : null;
const rows = new Map();
function txt(a) {
  return (a.getAttribute('aria-label') || a.textContent || '').replace(/\s+/g, ' ').trim();
}
function rowOf(a) {
  return a.closest('[role=row],li,tr,ytmusic-responsive-list-item-renderer,[data-testid=tracklist-row],.song-item,.select-item')
    || (a.parentElement && a.parentElement.parentElement) || a;
}
function anchors() {
  if (cfg.trackSel) return Array.from(document.querySelectorAll(cfg.trackSel));
  return Array.from(document.querySelectorAll('a[href]')).filter(function (a) {
    return trackRe && trackRe.test(a.href);
  });
}
function collect() {
  anchors().forEach(function (a) {
    const href = a.href;
    const title = txt(a);
    if (!title || title.length > 200 || rows.has(href)) return;
    const row = rowOf(a);
    const arts = [];
    const cand = cfg.artistSel ? row.querySelectorAll(cfg.artistSel) : row.querySelectorAll('a[href]');
    cand.forEach(function (x) {
      if (x === a) return;
      const h = x.href || '';
      if (!cfg.artistSel) {
        if (artistRe ? !artistRe.test(h) : ((trackRe && trackRe.test(h)) || (plRe && plRe.test(h)))) return;
      }
      const t = txt(x);
      if (t && t.length < 80 && arts.indexOf(t) < 0) arts.push(t);
    });
    const img = row.querySelector('img');
    rows.set(href, { href: href, title: title, artist: arts.join(', '), cover: img ? (img.currentSrc || img.src || '') : '' });
  });
}
function scroller(el) {
  while (el && el !== document.body) {
    const s = getComputedStyle(el);
    if (/(auto|scroll)/.test(s.overflowY) && el.scrollHeight > el.clientHeight + 20) return el;
    el = el.parentElement;
  }
  return document.scrollingElement || document.documentElement;
}
let idle = 0;
for (let i = 0; i < 80 && idle < 3; i++) {
  const before = rows.size;
  collect();
  idle = rows.size === before ? idle + 1 : 0;
  const as = anchors();
  const last = as.length ? as[as.length - 1] : null;
  const sc = scroller(last);
  sc.scrollBy(0, Math.max(300, window.innerHeight * 0.8));
  await new Promise(function (r) { setTimeout(r, 450); });
}
collect();
const h1 = document.querySelector('h1');
const name = ((h1 && h1.textContent) || document.title || '').replace(/\s+/g, ' ').trim();
return JSON.stringify({ name: name, tracks: Array.from(rows.values()) });
''';

class _Got {
  _Got(this.name, this.tracks);
  final String name;
  final List<Track> tracks;
}

/// Mục của một nền tảng: trang web (đăng nhập, duyệt) và danh sách đã đồng bộ.
class PlatformPage extends StatefulWidget {
  const PlatformPage({super.key, required this.platform, required this.onOpen, required this.bottom});
  final MusicPlatform platform;
  final void Function(MusicPlaylist) onOpen;
  final double bottom;

  @override
  State<PlatformPage> createState() => _PlatformPageState();
}

class _PlatformPageState extends State<PlatformPage> {
  InAppWebViewController? _c;
  bool _web = true;
  bool _busy = false;
  String _msg = '';
  Completer<void>? _loaded;

  MusicPlatform get p => widget.platform;

  @override
  void initState() {
    super.initState();
    // Đã đồng bộ rồi thì mở thẳng danh sách.
    _web = !MusicStore.instance.playlists.any((x) => x.source == p.id);
  }

  void _say(String s) {
    if (mounted) setState(() => _msg = s);
  }

  Future<void> _goto(InAppWebViewController c, String url) async {
    final cur = (await c.getUrl())?.toString() ?? '';
    if (cur == url) return;
    _loaded = Completer<void>();
    await c.loadUrl(urlRequest: URLRequest(url: WebUri(url)));
    await _loaded!.future.timeout(const Duration(seconds: 25), onTimeout: () {});
    await Future<void>.delayed(const Duration(milliseconds: 1800));
  }

  Future<List<({String url, String name})>> _collectLists(InAppWebViewController c) async {
    final r = await c.callAsyncJavaScript(functionBody: _listJs, arguments: {'cfg': p.cfg});
    final v = r?.value;
    if (v is! String) return [];
    final list = jsonDecode(v) as List;
    return [for (final e in list) (url: '${e['url']}', name: '${e['name']}')];
  }

  Track _toTrack(Map<String, dynamic> m) {
    final href = '${m['href']}';
    var id = href.split('#').first;
    if (p.id == 'ytmusic') {
      id = Uri.tryParse(href)?.queryParameters['v'] ?? id;
    } else if (p.id == 'spotify') {
      id = href.split('?').first.split('/').last;
    } else {
      id = id.split('?').first;
    }
    return Track(
      source: p.id,
      sourceId: id,
      title: '${m['title']}',
      artist: '${m['artist'] ?? ''}',
      cover: '${m['cover'] ?? ''}',
    );
  }

  Future<_Got?> _scrape(InAppWebViewController c) async {
    final r = await c.callAsyncJavaScript(functionBody: _scrapeJs, arguments: {'cfg': p.cfg});
    final v = r?.value;
    if (v is! String) return null;
    final j = jsonDecode(v) as Map<String, dynamic>;
    final tracks = [
      for (final e in (j['tracks'] as List)) _toTrack(Map<String, dynamic>.from(e as Map))
    ];
    return _Got('${j['name']}', tracks);
  }

  /// Lấy các bài của một danh sách. YouTube Music thử đọc thẳng bằng mã danh sách (đủ và nhanh) trước.
  Future<_Got?> _getList(InAppWebViewController c, String url, String hint) async {
    if (p.id == 'ytmusic') {
      final m = RegExp(r'list=([\w-]+)').firstMatch(url) ?? RegExp(r'browse/VL([\w-]+)').firstMatch(url);
      final id = m?.group(1);
      if (id != null) {
        try {
          final r = await MusicYt.playlist(id, source: 'ytmusic');
          if (r.tracks.isNotEmpty) return _Got(r.name, r.tracks);
        } catch (_) {}
      }
    }
    await _goto(c, url);
    final g = await _scrape(c);
    if (g == null) return null;
    return _Got(hint.isNotEmpty ? hint : g.name, g.tracks);
  }

  Future<void> _sync() async {
    final c = _c;
    if (c == null) {
      showToast(context, 'Mở trang web trước rồi bấm đồng bộ.');
      return;
    }
    if (_busy) return;
    setState(() {
      _busy = true;
      _msg = 'Đang đọc trang…';
    });
    final store = MusicStore.instance;
    try {
      final url = (await c.getUrl())?.toString() ?? '';
      var done = 0;
      var total = 0;
      // Đang mở đúng một danh sách phát: lấy luôn danh sách đó.
      if (RegExp(p.playlistHref).hasMatch(url)) {
        final g = await _getList(c, url, '');
        if (g != null && g.tracks.isNotEmpty) {
          store.importPlaylist(source: p.id, name: g.name, remote: url, list: g.tracks);
          done = 1;
          total = g.tracks.length;
        }
      }
      if (done == 0) {
        var lists = await _collectLists(c);
        if (lists.isEmpty && p.libraryUrl.isNotEmpty) {
          _say('Đang mở thư viện của ${p.src.name}…');
          await _goto(c, p.libraryUrl);
          lists = await _collectLists(c);
        }
        if (lists.isEmpty) {
          _say('');
          if (mounted) {
            showToast(context,
                'Chưa thấy danh sách phát nào. Đăng nhập, mở Thư viện hoặc một danh sách phát rồi bấm đồng bộ lại.');
          }
          return;
        }
        if (!mounted) return;
        final pick = await _choose(lists);
        if (pick == null || pick.isEmpty) {
          _say('');
          return;
        }
        for (var i = 0; i < pick.length; i++) {
          _say('Đồng bộ ${i + 1}/${pick.length}: ${pick[i].name}');
          try {
            final g = await _getList(c, pick[i].url, pick[i].name);
            if (g != null && g.tracks.isNotEmpty) {
              store.importPlaylist(source: p.id, name: g.name, remote: pick[i].url, list: g.tracks);
              done++;
              total += g.tracks.length;
            }
          } catch (_) {}
        }
      }
      _say('');
      if (!mounted) return;
      if (done == 0) {
        showToast(context, 'Không đọc được bài nào. Trang có thể đã đổi cấu trúc hoặc cần đăng nhập.');
      } else {
        showToast(context, 'Đã đồng bộ $done danh sách, $total bài.');
        setState(() => _web = false);
      }
    } catch (e) {
      _say('');
      if (mounted) showToast(context, 'Đồng bộ lỗi: $e');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<List<({String url, String name})>?> _choose(List<({String url, String name})> lists) {
    final on = List<bool>.filled(lists.length, true);
    return showDialog<List<({String url, String name})>>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, set) => AlertDialog(
          title: Text('Tìm thấy ${lists.length} danh sách'),
          content: SizedBox(
            width: double.maxFinite,
            child: ListView.builder(
              shrinkWrap: true,
              itemCount: lists.length,
              itemBuilder: (_, i) => CheckboxListTile(
                value: on[i],
                onChanged: (v) => set(() => on[i] = v ?? false),
                title: Text(lists[i].name, maxLines: 2, overflow: TextOverflow.ellipsis),
                controlAffinity: ListTileControlAffinity.leading,
                dense: true,
              ),
            ),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Hủy')),
            TextButton(
              onPressed: () => Navigator.pop(ctx, [
                for (var i = 0; i < lists.length; i++)
                  if (on[i]) lists[i]
              ]),
              child: const Text('Đồng bộ'),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(14, 4, 14, 6),
          child: Row(
            children: [
              _seg('Trang web', Icons.public_rounded, _web, () => setState(() => _web = true)),
              const SizedBox(width: 8),
              _seg('Đã đồng bộ', Icons.library_music_rounded, !_web, () => setState(() => _web = false)),
              const Spacer(),
              GestureDetector(
                onTap: _busy ? null : _sync,
                child: GlassBox(
                  radius: 99,
                  blur: 0,
                  tint: p.src.color,
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      _busy
                          ? const SizedBox(
                              width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2.5))
                          : Icon(Icons.sync_rounded, size: 22, color: cs.onSurface),
                      const SizedBox(width: 6),
                      const Text('Đồng bộ', style: TextStyle(fontSize: 15, fontWeight: FontWeight.w800)),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
        if (_msg.isNotEmpty)
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 6),
            child: Text(_msg, style: TextStyle(fontSize: 13.5, color: cs.onSurface.withValues(alpha: 0.7))),
          ),
        Expanded(
          child: IndexedStack(
            index: _web ? 0 : 1,
            children: [
              Padding(
                padding: EdgeInsets.only(bottom: widget.bottom),
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(18),
                  child: InAppWebView(
                    initialUrlRequest: URLRequest(url: WebUri(p.url)),
                    initialSettings: InAppWebViewSettings(
                      userAgent: _uaDesktop,
                      preferredContentMode: UserPreferredContentMode.DESKTOP,
                      useWideViewPort: true,
                      loadWithOverviewMode: true,
                      supportZoom: true,
                      builtInZoomControls: true,
                      displayZoomControls: false,
                      javaScriptEnabled: true,
                      mediaPlaybackRequiresUserGesture: true,
                      allowsInlineMediaPlayback: true,
                      safeBrowsingEnabled: true,
                      allowFileAccess: false,
                      allowContentAccess: false,
                      saveFormData: false,
                    ),
                    onWebViewCreated: (c) => _c = c,
                    onLoadStop: (c, u) {
                      final l = _loaded;
                      if (l != null && !l.isCompleted) l.complete();
                    },
                  ),
                ),
              ),
              _syncedList(),
            ],
          ),
        ),
      ],
    );
  }

  Widget _seg(String t, IconData i, bool on, VoidCallback f) {
    final cs = Theme.of(context).colorScheme;
    return GestureDetector(
      onTap: f,
      child: GlassBox(
        radius: 99,
        blur: 0,
        tint: on ? cs.primary.withValues(alpha: 0.5) : null,
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(i, size: 20, color: cs.onSurface),
            const SizedBox(width: 6),
            Text(t, style: TextStyle(fontSize: 14.5, fontWeight: on ? FontWeight.w800 : FontWeight.w600)),
          ],
        ),
      ),
    );
  }

  Widget _syncedList() {
    final cs = Theme.of(context).colorScheme;
    return ListenableBuilder(
      listenable: MusicStore.instance,
      builder: (context, _) {
        final lists = MusicStore.instance.playlists.where((x) => x.source == p.id).toList();
        if (lists.isEmpty) {
          return Padding(
            padding: const EdgeInsets.all(28),
            child: Center(
              child: Text(
                'Chưa có danh sách nào từ ${p.src.name}.\n\nVào tab "Trang web", tự đăng nhập, mở Thư viện hoặc một danh sách phát rồi bấm "Đồng bộ". Bài đọc về chỉ là thông tin; khi phát, app tìm bản nghe được trên YouTube.',
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 15, height: 1.4, color: cs.onSurface.withValues(alpha: 0.7)),
              ),
            ),
          );
        }
        return ListView.builder(
          padding: EdgeInsets.fromLTRB(12, 4, 12, widget.bottom),
          itemCount: lists.length,
          itemBuilder: (_, i) {
            final l = lists[i];
            return ListTile(
              onTap: () => widget.onOpen(l),
              leading: Container(
                width: 46,
                height: 46,
                decoration: BoxDecoration(
                    color: p.src.color.withValues(alpha: 0.2), borderRadius: BorderRadius.circular(12)),
                child: Icon(Icons.queue_music_rounded, color: p.src.color),
              ),
              title: Text(l.name, maxLines: 1, overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
              subtitle: Text('${l.keys.length} bài', style: const TextStyle(fontSize: 13.5)),
              trailing: const Icon(Icons.chevron_right_rounded),
            );
          },
        );
      },
    );
  }
}
