import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

import '../music_models.dart';

/// Gọi API **chính thức** của từng nền tảng để lấy thông tin bài. Không đọc trộm trang web,
/// không lấy link luồng nhạc. Phát nhạc: Deezer dùng đoạn nghe thử 30 giây API trả về, còn
/// YouTube / SoundCloud / Spotify dùng trình phát nhúng của họ (xem `embed_player.dart`).

/// Một nhóm bài hoặc album / danh sách phát có thể mở ra xem.
class MusicGroup {
  MusicGroup(this.title, this.load, {this.cover = '', this.sub = ''});
  final String title;
  final String sub;
  final String cover;
  final Future<List<Track>> Function() load;
}

/// Khóa API người dùng tự nhập (chỉ lưu trong máy).
class MusicKeys {
  static const ytKey = 'mk_yt_key';
  static const spId = 'mk_sp_id';
  static const spSecret = 'mk_sp_secret';
  static const scId = 'mk_sc_id';
  static const scSecret = 'mk_sc_secret';

  static final Map<String, String> _v = {};

  static Future<void> load() async {
    final p = await SharedPreferences.getInstance();
    for (final k in const [ytKey, spId, spSecret, scId, scSecret]) {
      _v[k] = p.getString(k) ?? '';
    }
  }

  static String get(String k) => _v[k] ?? '';

  static Future<void> set(String k, String value) async {
    _v[k] = value.trim();
    final p = await SharedPreferences.getInstance();
    await p.setString(k, value.trim());
    PlatformApi._tokens.clear();
  }

  /// Nền tảng này đã đủ khóa để tìm kiếm / duyệt chưa (Deezer không cần khóa).
  static bool ready(String platform) => switch (platform) {
        'ytmusic' => get(ytKey).isNotEmpty,
        'spotify' => get(spId).isNotEmpty && get(spSecret).isNotEmpty,
        'soundcloud' => get(scId).isNotEmpty && get(scSecret).isNotEmpty,
        _ => true,
      };
}

class PlatformApi {
  static const _wait = Duration(seconds: 25);
  static final Map<String, (String, DateTime)> _tokens = {};

  static Future<dynamic> _json(Uri u, {Map<String, String>? headers, String who = ''}) async {
    final r = await http
        .get(u, headers: headers)
        .timeout(_wait, onTimeout: () => throw '$who: quá thời gian chờ.');
    final body = utf8.decode(r.bodyBytes, allowMalformed: true);
    if (r.statusCode != 200) {
      var why = '';
      try {
        final e = (jsonDecode(body) as Map)['error'];
        why = e is Map ? '${e['message'] ?? ''}' : '${e ?? ''}';
      } catch (_) {}
      throw '$who trả lỗi ${r.statusCode}${why.isEmpty ? '' : ': $why'}';
    }
    return jsonDecode(body);
  }

  /// Mã truy cập kiểu "client credentials" (chỉ đọc dữ liệu công khai), giữ lại tới khi gần hết hạn.
  static Future<String> _token(String who, String url, String id, String secret) async {
    final old = _tokens[who];
    if (old != null && old.$2.isAfter(DateTime.now())) return old.$1;
    if (id.isEmpty || secret.isEmpty) throw 'Chưa nhập Client ID / Client Secret của $who.';
    final r = await http.post(Uri.parse(url), headers: {
      'Authorization': 'Basic ${base64Encode(utf8.encode('$id:$secret'))}',
      'Accept': 'application/json',
    }, body: {
      'grant_type': 'client_credentials'
    }).timeout(_wait, onTimeout: () => throw '$who: quá thời gian chờ.');
    if (r.statusCode != 200) throw '$who không nhận khóa (lỗi ${r.statusCode}).';
    final j = jsonDecode(r.body) as Map;
    final t = '${j['access_token'] ?? ''}';
    if (t.isEmpty) throw '$who không trả mã truy cập.';
    final life = (j['expires_in'] as num?)?.toInt() ?? 3600;
    _tokens[who] = (t, DateTime.now().add(Duration(seconds: life - 60)));
    return t;
  }

  static List<Map> _maps(dynamic v) => [
        for (final e in (v as List? ?? const []))
          if (e is Map) e
      ];

  // ------------------------------------------------------------------ Deezer (không cần khóa)

  static Future<Map> _dz(String path, [Map<String, String>? q]) async {
    final j = await _json(Uri.https('api.deezer.com', path, q), who: 'Deezer') as Map;
    final e = j['error'];
    if (e is Map && e.isNotEmpty) throw 'Deezer: ${e['message'] ?? 'lỗi'}';
    return j;
  }

  static Track _dzTrack(Map e, {String cover = '', String album = ''}) {
    final al = e['album'] as Map?;
    return Track(
      source: 'deezer',
      sourceId: '${e['id']}',
      title: '${e['title'] ?? ''}',
      artist: '${(e['artist'] as Map?)?['name'] ?? ''}',
      album: '${al?['title'] ?? album}',
      durationMs: ((e['duration'] as num?) ?? 0).toInt() * 1000,
      cover: '${al?['cover_medium'] ?? cover}',
    );
  }

  /// Link nghe thử 30 giây. Deezer đặt hạn cho link nên lấy mới mỗi lần phát.
  static Future<String> deezerPreview(String id) async {
    final j = await _dz('/track/$id');
    final u = '${j['preview'] ?? ''}';
    if (u.isEmpty) throw 'Deezer không có đoạn nghe thử cho bài này.';
    return u;
  }

  static Future<List<Track>> deezerChart([String genre = '0']) async {
    final j = await _dz('/chart/$genre/tracks', {'limit': '50'});
    return [for (final e in _maps(j['data'])) _dzTrack(e)];
  }

  static Future<List<Track>> deezerSearch(String q) async {
    final j = await _dz('/search', {'q': q, 'limit': '50'});
    return [for (final e in _maps(j['data'])) _dzTrack(e)];
  }

  static Future<List<Track>> deezerList(String kind, String id) async {
    final j = await _dz('/$kind/$id');
    final cover = '${j['cover_medium'] ?? j['picture_medium'] ?? ''}';
    final album = kind == 'album' ? '${j['title'] ?? ''}' : '';
    return [
      for (final e in _maps((j['tracks'] as Map?)?['data'])) _dzTrack(e, cover: cover, album: album)
    ];
  }

  static Future<List<MusicGroup>> deezerAlbums() async {
    final j = await _dz('/chart/0/albums', {'limit': '20'});
    return [
      for (final e in _maps(j['data']))
        MusicGroup('${e['title']}', () => deezerList('album', '${e['id']}'),
            cover: '${e['cover_medium'] ?? ''}', sub: '${(e['artist'] as Map?)?['name'] ?? 'Album'}')
    ];
  }

  static Future<List<MusicGroup>> deezerPlaylists() async {
    final j = await _dz('/chart/0/playlists', {'limit': '20'});
    return [
      for (final e in _maps(j['data']))
        MusicGroup('${e['title']}', () => deezerList('playlist', '${e['id']}'),
            cover: '${e['picture_medium'] ?? ''}', sub: '${e['nb_tracks'] ?? ''} bài')
    ];
  }

  static Future<List<MusicGroup>> deezerGenres() async {
    final j = await _dz('/genre');
    return [
      for (final e in _maps(j['data']))
        if ('${e['id']}' != '0') MusicGroup('${e['name']}', () => deezerChart('${e['id']}'))
    ];
  }

  /// Bài nổi bật của một nhóm ca sĩ, xen kẽ mỗi người một bài.
  static Future<List<Track>> deezerArtists(List<String> names) async {
    final per = await Future.wait(names.map((n) async {
      try {
        final s = await _dz('/search/artist', {'q': n, 'limit': '1'});
        final a = _maps(s['data']);
        if (a.isEmpty) return <Track>[];
        final top = await _dz('/artist/${a.first['id']}/top', {'limit': '6'});
        return [for (final e in _maps(top['data'])) _dzTrack(e)];
      } catch (_) {
        return <Track>[];
      }
    }));
    final out = <Track>[];
    for (var i = 0; i < 6; i++) {
      for (final l in per) {
        if (i < l.length) out.add(l[i]);
      }
    }
    if (out.isEmpty) throw 'Không lấy được bài nào từ Deezer (kiểm tra mạng).';
    return out;
  }

  // ------------------------------------------------------------------ YouTube (Data API v3, cần khóa)

  static Future<Map> _yt(String path, Map<String, String> q) async {
    final key = MusicKeys.get(MusicKeys.ytKey);
    if (key.isEmpty) throw 'Chưa nhập khóa YouTube Data API.';
    return await _json(Uri.https('www.googleapis.com', '/youtube/v3/$path', {...q, 'key': key}),
        who: 'YouTube') as Map;
  }

  static String _unescape(String s) => s
      .replaceAll('&#39;', "'")
      .replaceAll('&quot;', '"')
      .replaceAll('&lt;', '<')
      .replaceAll('&gt;', '>')
      .replaceAll('&amp;', '&');

  static int _isoMs(String s) {
    final m = RegExp(r'P(?:(\d+)D)?T?(?:(\d+)H)?(?:(\d+)M)?(?:(\d+)S)?').firstMatch(s);
    if (m == null) return 0;
    int g(int i) => int.tryParse(m.group(i) ?? '') ?? 0;
    return (g(1) * 86400 + g(2) * 3600 + g(3) * 60 + g(4)) * 1000;
  }

  static Track _ytTrack(Map e, String id) {
    final s = (e['snippet'] as Map?) ?? const {};
    final th = (s['thumbnails'] as Map?) ?? const {};
    final extra = <String, String>{};
    final date = '${s['publishedAt'] ?? ''}';
    if (date.length >= 10) extra['Ngày đăng'] = date.substring(0, 10);
    final views = '${(e['statistics'] as Map?)?['viewCount'] ?? ''}';
    if (views.isNotEmpty) extra['Lượt xem'] = views;
    return Track(
      source: 'ytmusic',
      sourceId: id,
      title: _unescape('${s['title'] ?? ''}'),
      artist: _unescape('${s['videoOwnerChannelTitle'] ?? s['channelTitle'] ?? ''}')
          .replaceAll(' - Topic', ''),
      durationMs: _isoMs('${(e['contentDetails'] as Map?)?['duration'] ?? ''}'),
      cover: '${(th['medium'] as Map?)?['url'] ?? 'https://i.ytimg.com/vi/$id/mqdefault.jpg'}',
      extra: extra,
    );
  }

  /// Chi tiết (độ dài, lượt xem) cho tối đa 50 mã; chỉ giữ video cho phép nhúng.
  static Future<List<Track>> _ytByIds(List<String> ids) async {
    if (ids.isEmpty) return [];
    final j = await _yt('videos',
        {'part': 'snippet,contentDetails,statistics,status', 'id': ids.join(',')});
    return [
      for (final e in _maps(j['items']))
        if ((e['status'] as Map?)?['embeddable'] != false) _ytTrack(e, '${e['id']}')
    ];
  }

  static Future<List<Track>> youtubeTrending() async {
    final j = await _yt('videos', {
      'part': 'snippet,contentDetails,statistics',
      'chart': 'mostPopular',
      'videoCategoryId': '10',
      'regionCode': 'VN',
      'maxResults': '50',
    });
    return [for (final e in _maps(j['items'])) _ytTrack(e, '${e['id']}')];
  }

  static Future<List<Track>> youtubeSearch(String q) async {
    final j = await _yt('search', {
      'part': 'snippet',
      'type': 'video',
      'videoCategoryId': '10',
      'videoEmbeddable': 'true',
      'maxResults': '30',
      'q': q,
    });
    return _ytByIds([
      for (final e in _maps(j['items']))
        if ((e['id'] as Map?)?['videoId'] != null) '${(e['id'] as Map)['videoId']}'
    ]);
  }

  static Future<List<Track>> youtubePlaylist(String listId) async {
    final ids = <String>[];
    var page = '';
    do {
      final j = await _yt('playlistItems', {
        'part': 'contentDetails',
        'playlistId': listId,
        'maxResults': '50',
        if (page.isNotEmpty) 'pageToken': page,
      });
      for (final e in _maps(j['items'])) {
        ids.add('${(e['contentDetails'] as Map?)?['videoId']}');
      }
      page = '${j['nextPageToken'] ?? ''}';
    } while (page.isNotEmpty && ids.length < 200);
    final out = <Track>[];
    for (var i = 0; i < ids.length; i += 50) {
      out.addAll(await _ytByIds(ids.sublist(i, i + 50 > ids.length ? ids.length : i + 50)));
    }
    return out;
  }

  // ------------------------------------------------------------------ Spotify (Web API, cần khóa)

  static Future<Map> _sp(String path, [Map<String, String>? q]) async {
    final t = await _token('Spotify', 'https://accounts.spotify.com/api/token',
        MusicKeys.get(MusicKeys.spId), MusicKeys.get(MusicKeys.spSecret));
    return await _json(Uri.https('api.spotify.com', '/v1$path', q),
        headers: {'Authorization': 'Bearer $t'}, who: 'Spotify') as Map;
  }

  static Track _spTrack(Map e, {Map? album}) {
    final al = (e['album'] as Map?) ?? album;
    final img = _maps(al?['images']);
    final date = '${al?['release_date'] ?? ''}';
    return Track(
      source: 'spotify',
      sourceId: '${e['id']}',
      title: '${e['name'] ?? ''}',
      artist: [for (final a in _maps(e['artists'])) '${a['name']}'].join(', '),
      album: '${al?['name'] ?? ''}',
      durationMs: (e['duration_ms'] as num?)?.toInt() ?? 0,
      cover: img.isEmpty ? '' : '${img.length > 1 ? img[1]['url'] : img[0]['url']}',
      extra: {if (date.isNotEmpty) 'Phát hành': date},
    );
  }

  /// Ứng dụng ở chế độ phát triển của Spotify chỉ được tối đa 10 kết quả mỗi lần gọi.
  static Future<List<Track>> spotifySearch(String q) async {
    final out = <Track>[];
    for (var offset = 0; offset < 30; offset += 10) {
      final j = await _sp('/search', {'q': q, 'type': 'track', 'limit': '10', 'offset': '$offset'});
      final items = _maps((j['tracks'] as Map?)?['items']);
      out.addAll([for (final e in items) _spTrack(e)]);
      if (items.length < 10) break;
    }
    return out;
  }

  static Future<List<MusicGroup>> spotifyAlbums(String q) async {
    final j = await _sp('/search', {'q': q, 'type': 'album', 'limit': '10'});
    return [
      for (final e in _maps((j['albums'] as Map?)?['items']))
        MusicGroup(
          '${e['name']}',
          () async {
            final t = await _sp('/albums/${e['id']}');
            return [for (final x in _maps((t['tracks'] as Map?)?['items'])) _spTrack(x, album: t)];
          },
          cover: _maps(e['images']).isEmpty ? '' : '${_maps(e['images']).first['url']}',
          sub: [for (final a in _maps(e['artists'])) '${a['name']}'].join(', '),
        )
    ];
  }

  // ------------------------------------------------------------------ SoundCloud (API, cần khóa)

  static Future<String> _scToken() async {
    // Tải bài từ Thư viện khi chưa mở trang SoundCloud thì khóa chưa được nạp.
    await MusicKeys.load();
    return _token('SoundCloud', 'https://secure.soundcloud.com/oauth/token',
        MusicKeys.get(MusicKeys.scId), MusicKeys.get(MusicKeys.scSecret));
  }

  static Future<Map<String, String>> soundcloudHeaders() async =>
      {'Authorization': 'OAuth ${await _scToken()}'};

  static Future<dynamic> _sc(String path, Map<String, String> q) async => _json(
      Uri.https('api.soundcloud.com', path, q),
      headers: await soundcloudHeaders(),
      who: 'SoundCloud');

  static Track _scTrack(Map e) {
    final date = '${e['created_at'] ?? ''}';
    // Chỉ khi nghệ sĩ bật cho tải thì mới có địa chỉ tải.
    final dl = e['downloadable'] == true ? '${e['download_url'] ?? ''}' : '';
    return Track(
      source: 'soundcloud',
      sourceId: '${e['permalink_url'] ?? ''}',
      title: '${e['title'] ?? ''}',
      artist: '${(e['user'] as Map?)?['username'] ?? ''}',
      durationMs: (e['duration'] as num?)?.toInt() ?? 0,
      cover: '${e['artwork_url'] ?? ''}'.replaceAll('-large', '-t300x300'),
      downloadUrl: dl,
      extra: {
        if ('${e['genre'] ?? ''}'.isNotEmpty) 'Thể loại': '${e['genre']}',
        if (e['playback_count'] != null) 'Lượt nghe': '${e['playback_count']}',
        if (date.length >= 10) 'Đăng ngày': date.substring(0, 10).replaceAll('/', '-'),
        if ('${e['license'] ?? ''}'.isNotEmpty) 'Giấy phép': '${e['license']}',
      },
    );
  }

  static Future<List<Track>> soundcloudSearch(String q) async {
    final j = await _sc('/tracks', {'q': q, 'limit': '50', 'linked_partitioning': 'true'});
    final list = j is Map ? j['collection'] : j;
    return [
      for (final e in _maps(list))
        if (e['access'] != 'blocked' && '${e['permalink_url'] ?? ''}'.isNotEmpty) _scTrack(e)
    ];
  }

  // ------------------------------------------------------------------ dán link (không cần khóa)

  /// Đọc một link người dùng dán vào. Chỉ dùng API công khai / oEmbed chính thức.
  /// Khi chưa có khóa, link album / danh sách được giữ thành một mục; trình phát chính thức
  /// của nền tảng sẽ tự phát cả bộ.
  static Future<({String name, List<Track> tracks})> fromLink(String platform, String raw) async {
    var url = raw.trim();
    switch (platform) {
      case 'deezer':
        final m = RegExp(r'deezer\.com/(?:[\w-]+/)?(playlist|album|track)/(\d+)').firstMatch(url);
        if (m == null) throw 'Cần link deezer.com của bài, album hoặc danh sách phát (không dùng link rút gọn).';
        final kind = m.group(1)!, id = m.group(2)!;
        if (kind == 'track') {
          final t = _dzTrack(await _dz('/track/$id'));
          return (name: t.title, tracks: [t]);
        }
        final j = await _dz('/$kind/$id');
        return (name: '${j['title']}', tracks: await deezerList(kind, id));

      case 'ytmusic':
        final list = RegExp(r'[?&]list=([\w-]+)').firstMatch(url)?.group(1);
        final vid = RegExp(r'(?:[?&]v=|youtu\.be/|/shorts/)([\w-]{11})').firstMatch(url)?.group(1);
        if (list != null && !list.startsWith('RD')) {
          if (MusicKeys.ready('ytmusic')) {
            final l = await youtubePlaylist(list);
            if (l.isEmpty) throw 'Danh sách phát trống hoặc riêng tư.';
            return (name: 'Danh sách YouTube', tracks: l);
          }
          final t = Track(source: 'ytmusic', sourceId: 'list:$list', title: 'Danh sách YouTube ($list)');
          return (name: t.title, tracks: [t]);
        }
        if (vid == null) throw 'Cần link bài hát hoặc danh sách phát YouTube / YouTube Music.';
        final j = await _oembed('www.youtube.com', '/oembed', 'https://www.youtube.com/watch?v=$vid');
        final t = Track(
          source: 'ytmusic',
          sourceId: vid,
          title: '${j['title'] ?? vid}',
          artist: '${j['author_name'] ?? ''}'.replaceAll(' - Topic', ''),
          cover: 'https://i.ytimg.com/vi/$vid/mqdefault.jpg',
        );
        return (name: t.title, tracks: [t]);

      case 'spotify':
        final m = RegExp(r'(?:spotify\.com/(?:intl-[\w-]+/)?|spotify:)(playlist|album|track|artist)[/:](\w+)')
            .firstMatch(url);
        if (m == null) throw 'Cần link open.spotify.com của bài, album, danh sách phát hoặc nghệ sĩ.';
        final kind = m.group(1)!, id = m.group(2)!;
        final j = await _oembed(
            'open.spotify.com', '/oembed', 'https://open.spotify.com/$kind/$id');
        final t = Track(
          source: 'spotify',
          sourceId: kind == 'track' ? id : '$kind/$id',
          title: '${j['title'] ?? 'Spotify'}',
          cover: '${j['thumbnail_url'] ?? ''}',
        );
        return (name: t.title, tracks: [t]);

      case 'soundcloud':
        url = url.split('?').first;
        if (!url.startsWith('https://soundcloud.com/') && !url.startsWith('https://m.soundcloud.com/')) {
          throw 'Cần link đầy đủ dạng https://soundcloud.com/… (không dùng link rút gọn).';
        }
        url = url.replaceFirst('https://m.', 'https://');
        final j = await _oembed('soundcloud.com', '/oembed', url);
        final author = '${j['author_name'] ?? ''}';
        var title = '${j['title'] ?? url}';
        if (author.isNotEmpty && title.endsWith(' by $author')) {
          title = title.substring(0, title.length - author.length - 4);
        }
        final t = Track(
          source: 'soundcloud',
          sourceId: url,
          title: title,
          artist: author,
          cover: '${j['thumbnail_url'] ?? ''}',
        );
        return (name: t.title, tracks: [t]);
    }
    throw 'Chưa hỗ trợ nền tảng này.';
  }

  static Future<Map> _oembed(String host, String path, String url) async =>
      await _json(Uri.https(host, path, {'url': url, 'format': 'json'}), who: 'Đọc link') as Map;

  /// Thông tin bổ sung cho bảng "Thông tin bài".
  static Future<Map<String, String>> details(Track t) async {
    if (t.source != 'deezer') return const {};
    final j = await _dz('/track/${t.sourceId}');
    final out = <String, String>{};
    final date = '${j['release_date'] ?? ''}';
    if (date.isNotEmpty) out['Phát hành'] = date;
    final bpm = (j['bpm'] as num?) ?? 0;
    if (bpm > 0) out['Nhịp (BPM)'] = '$bpm';
    final who = [for (final a in _maps(j['contributors'])) '${a['name']}'].join(', ');
    if (who.isNotEmpty) out['Tham gia'] = who;
    if (j['explicit_lyrics'] == true) out['Nội dung'] = 'Có lời tục';
    return out;
  }
}
