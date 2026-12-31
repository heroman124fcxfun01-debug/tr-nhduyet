/// Trang kênh YouTube (video, Shorts, danh sách phát) đọc thẳng từ InnerTube `WEB` với tư cách khách:
/// không cookie, không đăng nhập. **Không phải API chính thức**, YouTube đổi là phải sửa bộ đọc.
///
/// Thuần Dart để thử được bằng dữ liệu thật ngoài điện thoại.
library;

import 'dart:async';
import 'dart:convert';
import 'dart:io';

class YtChError implements Exception {
  const YtChError(this.message);
  final String message;
  @override
  String toString() => message;
}

/// Một video hoặc một danh sách phát trong trang kênh / trang danh sách.
class YtChEntry {
  const YtChEntry({
    required this.id,
    required this.title,
    this.thumb = '',
    this.uploader = '',
    this.meta = '',
    this.duration = 0,
    this.live = false,
    this.short = false,
    this.playlist = false,
    this.count = '',
    this.channel = false,
    this.avatar = '',
  });

  final String id;
  final String title;
  final String thumb;
  final String uploader;

  /// Kết quả tìm là một kênh ([id] là mã kênh).
  final bool channel;

  /// Ảnh kênh đăng video (chỉ có trong kết quả tìm).
  final String avatar;

  /// "86 N lượt xem · 1 ngày trước".
  final String meta;

  /// Giây (0 = không rõ / đang phát trực tiếp).
  final int duration;
  final bool live;
  final bool short;
  final bool playlist;

  /// "12 video" (danh sách phát).
  final String count;

  String get url => short ? 'https://www.youtube.com/shorts/$id' : 'https://www.youtube.com/watch?v=$id';
}

class YtChSection {
  const YtChSection(this.title, this.items, [this.playlistId]);
  final String title;
  final List<YtChEntry> items;

  /// Mở "Xem tất cả".
  final String? playlistId;
}

class YtChTab {
  const YtChTab(this.title, this.params);
  final String title;
  final String params;
}

class YtChPage {
  const YtChPage(this.items, [this.next]);
  final List<YtChEntry> items;
  final String? next;
}

class YtChannel {
  const YtChannel({
    required this.id,
    required this.name,
    this.avatar = '',
    this.banner = '',
    this.handle = '',
    this.subscribers = '',
    this.videos = '',
    this.description = '',
    this.tabs = const [],
    this.featured,
    this.sections = const [],
  });

  final String id;
  final String name;
  final String avatar;
  final String banner;
  final String handle;
  final String subscribers;
  final String videos;
  final String description;
  final List<YtChTab> tabs;
  final YtChEntry? featured;
  final List<YtChSection> sections;

  String? paramsOf(YtChKind kind) {
    final want = switch (kind) {
      YtChKind.videos => 'video',
      YtChKind.shorts => 'short',
      YtChKind.playlists => 'danh sách phát',
    };
    for (final t in tabs) {
      final n = t.title.toLowerCase();
      if (n == want || n == '${want}s') return t.params;
    }
    return null;
  }
}

enum YtChKind { videos, shorts, playlists }

class YtPlaylistInfo {
  const YtPlaylistInfo(this.title, this.subtitle, this.page);
  final String title;
  final String subtitle;
  final YtChPage page;
}

class YtChOwner {
  const YtChOwner(this.id, this.name, this.avatar, [this.subtitle = '']);
  final String id;
  final String name;
  final String avatar;

  /// "@tên • số người đăng ký", có khi trống.
  final String subtitle;
}

/// Gửi một yêu cầu InnerTube; thay được khi thử.
typedef YtChTransport = Future<Map<String, dynamic>> Function(String endpoint, Map<String, Object?> body);

class YtChannelApi {
  YtChannelApi({YtChTransport? transport}) {
    _send = transport ?? _http;
  }

  late final YtChTransport _send;
  final HttpClient _client = HttpClient()..connectionTimeout = const Duration(seconds: 15);

  static const _ua = 'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/131.0 Safari/537.36';

  Future<Map<String, dynamic>> _http(String endpoint, Map<String, Object?> body) async {
    final d = DateTime.now().toUtc();
    String two(int n) => n.toString().padLeft(2, '0');
    try {
      final req = await _client.postUrl(Uri.parse('https://www.youtube.com/youtubei/v1/$endpoint?prettyPrint=false'));
      req.headers
        ..contentType = ContentType.json
        ..set(HttpHeaders.userAgentHeader, _ua)
        ..set('Origin', 'https://www.youtube.com')
        ..set(HttpHeaders.refererHeader, 'https://www.youtube.com/');
      req.add(utf8.encode(jsonEncode({
        'context': {
          'client': {
            'clientName': 'WEB',
            'clientVersion': '2.${d.year}${two(d.month)}${two(d.day)}.00.00',
            'hl': 'vi',
            'gl': 'VN',
          },
        },
        ...body,
      })));
      final res = await req.close().timeout(const Duration(seconds: 20));
      final text = await res.transform(utf8.decoder).join().timeout(const Duration(seconds: 20));
      if (res.statusCode != 200) throw YtChError('YouTube trả lỗi ${res.statusCode}.');
      return jsonDecode(text) as Map<String, dynamic>;
    } on TimeoutException {
      throw const YtChError('Mạng chậm quá, thử lại sau.');
    } on SocketException {
      throw const YtChError('Không có mạng.');
    } on FormatException {
      throw const YtChError('Không đọc được dữ liệu từ YouTube.');
    }
  }

  /// Các kênh đăng video [videoId] (trang xem chỉ cho biết tên, không có mã kênh). Video cộng tác có
  /// nhiều kênh.
  Future<List<YtChOwner>> ownersOf(String videoId) async {
    final list = parseOwners(await _send('next', {'videoId': videoId}));
    if (list.isEmpty) throw const YtChError('Không tìm được kênh của video này.');
    return list;
  }

  Future<YtChannel> channel(String id) async {
    final j = await _send('browse', {'browseId': id});
    final c = parseChannel(id, j);
    if (c.name.isEmpty) throw const YtChError('Không mở được kênh này.');
    return c;
  }

  Future<YtChPage> tab(String id, String params) async => parsePage(await _send('browse', {'browseId': id, 'params': params}));

  Future<YtChPage> more(String token) async => parsePage(await _send('browse', {'continuation': token}));

  /// Tìm kiếm có bộ lọc ([params] là mã `sp` của YouTube).
  Future<YtChPage> search(String query, String params) async =>
      parseSearch(await _send('search', {'query': query, 'params': params}));

  Future<YtChPage> searchMore(String token) async => parseSearch(await _send('search', {'continuation': token}));

  Future<YtPlaylistInfo> playlist(String playlistId) async =>
      parsePlaylist(await _send('browse', {'browseId': 'VL$playlistId'}));
}

// ---------------------------------------------------------------- Đọc phản hồi

Object? _at(Object? o, List<Object> path) {
  for (final k in path) {
    if (o is Map && k is String) {
      o = o[k];
    } else if (o is List && k is int && k >= 0 && k < o.length) {
      o = o[k];
    } else {
      return null;
    }
  }
  return o;
}

Map<String, dynamic>? _find(Object? o, String key) {
  if (o is Map) {
    final v = o[key];
    if (v is Map<String, dynamic>) return v;
    for (final x in o.values) {
      final r = _find(x, key);
      if (r != null) return r;
    }
  } else if (o is List) {
    for (final x in o) {
      final r = _find(x, key);
      if (r != null) return r;
    }
  }
  return null;
}

void _each(Object? o, String key, void Function(Object value) f) {
  if (o is Map) {
    for (final e in o.entries) {
      if (e.key == key && e.value != null) {
        f(e.value as Object);
      } else {
        _each(e.value, key, f);
      }
    }
  } else if (o is List) {
    for (final x in o) {
      _each(x, key, f);
    }
  }
}

String _str(Object? o) => o is String ? o : '';

/// `{simpleText}` hoặc `{runs:[{text}]}` hoặc `{content}`.
String _text(Object? o) {
  if (o is! Map) return '';
  final s = o['simpleText'] ?? o['content'];
  if (s is String) return s;
  final runs = o['runs'];
  if (runs is List) return runs.map((r) => _str(_at(r, ['text']))).join();
  return '';
}

/// Địa chỉ ảnh lớn nhất trong một danh sách `sources` / `thumbnails`.
String _largest(Object? list, {int max = 1080}) {
  if (list is! List || list.isEmpty) return '';
  String url = '';
  var best = -1;
  for (final s in list) {
    final u = _str(_at(s, ['url']));
    final w = (_at(s, ['width']) as num?)?.toInt() ?? 0;
    if (u.isNotEmpty && (w > best && w <= max || url.isEmpty)) {
      url = u;
      best = w;
    }
  }
  return url.startsWith('//') ? 'https:$url' : url;
}

/// Tìm `sources` đầu tiên bên trong [o].
Object? _sources(Object? o) {
  if (o is Map) {
    if (o['sources'] is List) return o['sources'];
    for (final v in o.values) {
      final r = _sources(v);
      if (r != null) return r;
    }
  } else if (o is List) {
    for (final v in o) {
      final r = _sources(v);
      if (r != null) return r;
    }
  }
  return null;
}

/// "9:23" / "1:26:34" → giây.
int parseClock(String s) {
  final m = RegExp(r'^\s*(?:(\d+):)?(\d{1,2}):(\d{2})\s*$').firstMatch(s);
  if (m == null) return 0;
  return (int.tryParse(m[1] ?? '') ?? 0) * 3600 + int.parse(m[2]!) * 60 + int.parse(m[3]!);
}

String _join(List<String> parts) => parts.where((p) => p.isNotEmpty).join(' · ');

YtChEntry? _lockup(Map<dynamic, dynamic> v, String owner) {
  final id = _str(v['contentId']);
  final type = _str(v['contentType']);
  final meta = _at(v, ['metadata', 'lockupMetadataViewModel']);
  final title = _str(_at(meta, ['title', 'content']));
  if (id.isEmpty || title.isEmpty) return null;
  final rows = <List<String>>[];
  final raw = _at(meta, ['metadata', 'contentMetadataViewModel', 'metadataRows']);
  if (raw is List) {
    for (final r in raw) {
      final parts = _at(r, ['metadataParts']);
      if (parts is! List) continue;
      final line = [for (final p in parts) _str(_at(p, ['text', 'content']))].where((s) => s.isNotEmpty).toList();
      if (line.isNotEmpty) rows.add(line);
    }
  }
  final badges = <String>[];
  var live = false;
  _each(v['contentImage'], 'thumbnailBadgeViewModel', (b) {
    final t = _str(_at(b, ['text']));
    if (t.isNotEmpty) badges.add(t);
    if (_str(_at(b, ['badgeStyle'])).contains('LIVE')) live = true;
  });
  final thumb = _largest(_sources(v['contentImage']), max: 720);
  if (type == 'LOCKUP_CONTENT_TYPE_VIDEO') {
    // Trang gợi ý / danh sách phát: dòng 1 là tên kênh, dòng 2 là lượt xem. Trang kênh: chỉ có dòng lượt xem.
    final named = rows.length > 1 && rows[0].length == 1;
    return YtChEntry(
      id: id,
      title: title,
      thumb: thumb,
      uploader: named ? rows[0][0] : owner,
      meta: _join(named ? rows[1] : (rows.isEmpty ? const [] : rows[0])),
      duration: badges.map(parseClock).firstWhere((d) => d > 0, orElse: () => 0),
      live: live,
    );
  }
  // Danh sách phát, album, podcast. Danh sách tự trộn (RD...) không có trang để mở.
  if (id.startsWith('RD')) return null;
  return YtChEntry(
    id: id,
    title: title,
    thumb: thumb,
    // Kết quả tìm không cho sẵn tên chủ: lấy chữ đầu dưới tiêu đề.
    uploader: owner.isNotEmpty || rows.isEmpty ? owner : rows.first.first,
    playlist: true,
    count: badges.isEmpty ? '' : badges.first,
  );
}

YtChEntry? _shortLockup(Map<dynamic, dynamic> v, String owner) {
  final id = _str(_at(v, ['onTap', 'innertubeCommand', 'reelWatchEndpoint', 'videoId']));
  if (id.isEmpty) return null;
  var title = _str(_at(v, ['overlayMetadata', 'primaryText', 'content']));
  if (title.isEmpty) title = _str(v['accessibilityText']).split(',').first;
  var thumb = _largest(_at(v, ['thumbnailViewModel', 'thumbnailViewModel', 'image', 'sources']), max: 720);
  if (thumb.isEmpty) thumb = _largest(_at(v, ['thumbnail', 'sources']), max: 720);
  if (thumb.isEmpty) thumb = 'https://i.ytimg.com/vi/$id/oar2.jpg';
  return YtChEntry(
    id: id,
    title: title,
    thumb: thumb,
    uploader: owner,
    meta: _str(_at(v, ['overlayMetadata', 'secondaryText', 'content'])),
    short: true,
  );
}

YtChEntry? _videoRenderer(Map<dynamic, dynamic> v, String owner) {
  final id = _str(v['videoId']);
  final title = _text(v['title']);
  if (id.isEmpty || title.isEmpty) return null;
  final length = _text(v['lengthText']);
  var live = false;
  _each(v['badges'], 'metadataBadgeRenderer', (b) {
    if (_str(_at(b, ['style'])).contains('LIVE')) live = true;
  });
  final by = _text(v['ownerText']).isNotEmpty ? _text(v['ownerText']) : _text(v['shortBylineText']);
  final views = _text(v['shortViewCountText']).isNotEmpty ? _text(v['shortViewCountText']) : _text(v['viewCountText']);
  return YtChEntry(
    id: id,
    title: title,
    thumb: _largest(_at(v, ['thumbnail', 'thumbnails']), max: 720),
    uploader: by.isEmpty ? owner : by,
    avatar: _largest(
        _at(v, ['channelThumbnailSupportedRenderers', 'channelThumbnailWithLinkRenderer', 'thumbnail', 'thumbnails']),
        max: 200),
    meta: _join([views, _text(v['publishedTimeText'])]),
    duration: parseClock(length),
    live: live,
  );
}

YtChEntry? _playlistRenderer(Map<dynamic, dynamic> v, String owner) {
  final id = _str(v['playlistId']);
  final title = _text(v['title']);
  if (id.isEmpty || title.isEmpty || id.startsWith('RD')) return null;
  var thumb = _largest(_at(v, ['thumbnail', 'thumbnails']), max: 720);
  if (thumb.isEmpty) thumb = _largest(_at(v, ['thumbnails', 0, 'thumbnails']), max: 720);
  return YtChEntry(
      id: id, title: title, thumb: thumb, uploader: owner, playlist: true, count: _text(v['videoCountText']));
}

YtChEntry? _channelRenderer(Map<dynamic, dynamic> v) {
  final id = _str(v['channelId']);
  final title = _text(v['title']);
  if (id.isEmpty || title.isEmpty) return null;
  var thumb = _largest(_at(v, ['thumbnail', 'thumbnails']), max: 200);
  if (thumb.startsWith('//')) thumb = 'https:$thumb';
  return YtChEntry(
      id: id,
      title: title,
      thumb: thumb,
      channel: true,
      meta: _join([_text(v['subscriberCountText']), _text(v['videoCountText'])]));
}

/// Gom mọi video / danh sách phát theo đúng thứ tự trong phản hồi. [channels]: lấy cả kênh (tìm kiếm).
List<YtChEntry> _entries(Object? o, String owner, {bool channels = false}) {
  final out = <YtChEntry>[];
  final seen = <String>{};
  void add(YtChEntry? e) {
    if (e != null && seen.add(e.id)) out.add(e);
  }

  void walk(Object? x) {
    if (x is Map) {
      for (final e in x.entries) {
        final v = e.value;
        if (v is Map) {
          switch (e.key) {
            case 'lockupViewModel':
              add(_lockup(v, owner));
              continue;
            case 'shortsLockupViewModel':
              add(_shortLockup(v, owner));
              continue;
            case 'videoRenderer' || 'gridVideoRenderer' || 'playlistVideoRenderer':
              add(_videoRenderer(v, owner));
              continue;
            case 'playlistRenderer' || 'gridPlaylistRenderer':
              add(_playlistRenderer(v, owner));
              continue;
            case 'channelRenderer' when channels:
              add(_channelRenderer(v));
              continue;
          }
        }
        walk(v);
      }
    } else if (x is List) {
      for (final v in x) {
        walk(v);
      }
    }
  }

  walk(o);
  return out;
}

/// Mã để tải trang tiếp: chỉ lấy của "mục tải thêm" (các chip sắp xếp cũng có mã nhưng là việc khác).
String? _next(Object? o) {
  String? token;
  // Hai kiểu lồng: `continuationCommand.token` hoặc `continuationCommand.innertubeCommand.continuationCommand.token`.
  void take(Object? x) {
    if (x is Map) {
      final c = x['continuationCommand'];
      if (c is Map) {
        final t = _str(c['token']);
        if (t.isNotEmpty) token = t;
      }
      x.values.forEach(take);
    } else if (x is List) {
      x.forEach(take);
    }
  }

  _each(o, 'continuationItemRenderer', take);
  _each(o, 'continuationItemViewModel', take);
  return token;
}

/// Kênh của video, đọc từ phản hồi `next`.
List<YtChOwner> parseOwners(Map<String, dynamic> j) {
  final o = _find(j, 'videoOwnerRenderer');
  if (o == null) return const [];
  final id = _str(_at(o, ['navigationEndpoint', 'browseEndpoint', 'browseId']));
  if (id.isNotEmpty) {
    return [YtChOwner(id, _text(o['title']), _largest(_at(o, ['thumbnail', 'thumbnails']), max: 200))];
  }
  // Video nhiều kênh cùng đăng: hàng người đăng không trỏ thẳng tới kênh mà mở bảng "Cộng sự".
  final items = _at(o, [
    'navigationEndpoint', 'showDialogCommand', 'panelLoadingStrategy', 'inlineContent',
    'dialogViewModel', 'customContent', 'listViewModel', 'listItems'
  ]);
  if (items is! List) return const [];
  // Bỏ các ký tự điều hướng chữ (vô hình) YouTube chèn vào dòng phụ.
  final marks = RegExp('[\u200e\u200f\u2066-\u2069]');
  final out = <YtChOwner>[];
  for (final it in items) {
    final v = _at(it, ['listItemViewModel']);
    final cid = _str(
        _at(v, ['title', 'commandRuns', 0, 'onTap', 'innertubeCommand', 'browseEndpoint', 'browseId']));
    if (cid.isEmpty) continue;
    out.add(YtChOwner(
        cid,
        _str(_at(v, ['title', 'content'])),
        _largest(_at(v, ['leadingAccessory', 'avatarViewModel', 'image', 'sources']), max: 200),
        _str(_at(v, ['subtitle', 'content'])).replaceAll(marks, '')));
  }
  return out;
}

/// Trang đầu của kênh: đầu trang, các thẻ và các hàng ở thẻ Trang chủ.
YtChannel parseChannel(String id, Map<String, dynamic> j) {
  final header = _find(j, 'pageHeaderViewModel');
  final meta = _find(j, 'channelMetadataRenderer');
  var name = _str(_at(header, ['title', 'dynamicTextViewModel', 'text', 'content']));
  if (name.isEmpty) name = _str(meta?['title']);
  var avatar = _largest(_sources(header?['image']), max: 200);
  if (avatar.isEmpty) avatar = _largest(_at(meta, ['avatar', 'thumbnails']), max: 200);
  final banner = _largest(_sources(header?['banner']), max: 1280);
  final parts = <String>[];
  final rows = _at(header, ['metadata', 'contentMetadataViewModel', 'metadataRows']);
  if (rows is List) {
    for (final r in rows) {
      final p = _at(r, ['metadataParts']);
      if (p is List) {
        parts.addAll([for (final x in p) _str(_at(x, ['text', 'content']))].where((s) => s.isNotEmpty));
      }
    }
  }
  String pick(bool Function(String) test) => parts.firstWhere(test, orElse: () => '');
  final handle = pick((s) => s.startsWith('@'));
  final subscribers = pick((s) => s.contains('đăng ký') || s.contains('subscriber'));
  final videos = pick((s) => s.endsWith('video') || s.endsWith('videos'));

  final tabs = <YtChTab>[];
  Map<String, dynamic>? selected;
  _each(j, 'tabRenderer', (t) {
    if (t is! Map<String, dynamic>) return;
    final title = _str(t['title']);
    final params = _str(_at(t, ['endpoint', 'browseEndpoint', 'params']));
    if (title.isNotEmpty && params.isNotEmpty) tabs.add(YtChTab(title, params));
    if (t['selected'] == true) selected = t;
  });

  YtChEntry? featured;
  final sections = <YtChSection>[];
  final content = _at(selected, ['content', 'sectionListRenderer', 'contents']);
  if (content is List) {
    for (final block in content) {
      final items = _at(block, ['itemSectionRenderer', 'contents']);
      if (items is! List) continue;
      for (final item in items) {
        final player = _find(item, 'channelVideoPlayerRenderer');
        if (player != null) {
          final vid = _str(player['videoId']);
          if (vid.isNotEmpty) {
            featured = YtChEntry(
              id: vid,
              title: _text(player['title']),
              thumb: 'https://i.ytimg.com/vi/$vid/hqdefault.jpg',
              uploader: name,
              meta: _join([_text(player['viewCountText']), _text(player['publishedTimeText'])]),
            );
          }
          continue;
        }
        final shelf = _find(item, 'shelfRenderer') ?? _find(item, 'reelShelfRenderer') ?? _find(item, 'richShelfRenderer');
        final found = _entries(shelf ?? item, name);
        if (found.isEmpty) continue;
        var title = _text(shelf?['title']);
        final browse = _str(_at(shelf, ['endpoint', 'browseEndpoint', 'browseId']));
        if (title.isEmpty) title = found.every((e) => e.short) ? 'Shorts' : 'Video';
        sections.add(YtChSection(title, found, browse.startsWith('VL') ? browse.substring(2) : null));
      }
    }
  }

  return YtChannel(
    id: _str(meta?['externalId']).isEmpty ? id : _str(meta?['externalId']),
    name: name,
    avatar: avatar,
    banner: banner,
    handle: handle,
    subscribers: subscribers,
    videos: videos,
    description: _str(meta?['description']).trim(),
    tabs: tabs,
    featured: featured,
    sections: sections,
  );
}

/// Một thẻ của kênh (Video, Shorts, Danh sách phát) hoặc đoạn tải thêm.
YtChPage parsePage(Map<String, dynamic> j) {
  final name = _str(_find(j, 'channelMetadataRenderer')?['title']);
  // Trang đầu của một thẻ: chỉ đọc trong thẻ đang chọn (phần đầu trang cũng có ảnh và nút).
  Object? scope = j['onResponseReceivedActions'];
  scope ??= () {
    Object? picked;
    _each(j['contents'], 'tabRenderer', (t) {
      if (t is Map && t['selected'] == true) picked = t['content'];
    });
    return picked ?? j['contents'];
  }();
  return YtChPage(_entries(scope, name), _next(scope));
}

/// Kết quả tìm kiếm (trang đầu nằm ở `contents`, trang sau ở `onResponseReceivedCommands`).
YtChPage parseSearch(Map<String, dynamic> j) {
  final scope = j['onResponseReceivedCommands'] ?? j['contents'];
  return YtChPage(_entries(scope, '', channels: true), _next(scope));
}

/// Trang một danh sách phát.
YtPlaylistInfo parsePlaylist(Map<String, dynamic> j) {
  final header = _find(j, 'pageHeaderViewModel');
  var title = _str(_at(header, ['title', 'dynamicTextViewModel', 'text', 'content']));
  final meta = _find(j, 'playlistMetadataRenderer');
  if (title.isEmpty) title = _str(meta?['title']);
  final parts = <String>[];
  final rows = _at(header, ['metadata', 'contentMetadataViewModel', 'metadataRows']);
  if (rows is List) {
    for (final r in rows) {
      final p = _at(r, ['metadataParts']);
      if (p is! List) continue;
      for (final x in p) {
        var s = _str(_at(x, ['text', 'content']));
        if (s.isEmpty) s = _str(_at(x, ['avatarStack', 'avatarStackViewModel', 'text', 'content']));
        if (s.isNotEmpty) parts.add(s);
      }
    }
  }
  final scope = j['onResponseReceivedActions'] ?? j['contents'];
  return YtPlaylistInfo(title, parts.join(' · '), YtChPage(_entries(scope, ''), _next(scope)));
}
