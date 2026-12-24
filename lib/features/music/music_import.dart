import 'dart:convert';

import 'package:http/http.dart' as http;

import 'music_models.dart';
import 'music_yt.dart';

/// Lấy danh sách bài từ một link công khai ngay trong app (không mở web, không đăng nhập).
/// YouTube / YouTube Music: lấy luôn luồng âm thanh. Spotify, Deezer, SoundCloud: chỉ lấy tên bài + ca sĩ
/// (nguồn của họ có bảo vệ bản quyền), khi phát app tìm bản tương ứng trên YouTube.
class LinkResult {
  LinkResult(this.name, this.tracks, {this.cover = ''});
  final String name;
  final List<Track> tracks;
  final String cover;
}

class MusicImport {
  static const _ua =
      'Mozilla/5.0 (Linux; Android 13; Pixel 7) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/124.0 Mobile Safari/537.36';

  /// Link phù hợp với nền tảng nào (rỗng nếu không nhận ra).
  static String detect(String url) {
    final u = url.toLowerCase();
    if (u.contains('music.youtube.com')) return 'ytmusic';
    if (u.contains('youtube.com') || u.contains('youtu.be')) return 'youtube';
    if (u.contains('spotify.com') || u.startsWith('spotify:')) return 'spotify';
    if (u.contains('deezer.com') || u.contains('deezer.page.link')) return 'deezer';
    if (u.contains('soundcloud.com')) return 'soundcloud';
    return '';
  }

  static Future<String> _get(String url, {Map<String, String>? h}) async {
    final r = await http
        .get(Uri.parse(url), headers: {'User-Agent': _ua, 'Accept-Language': 'vi,en;q=0.8', ...?h})
        .timeout(const Duration(seconds: 30), onTimeout: () => throw 'Quá 30 giây khi mở link.');
    if (r.statusCode != 200) throw 'Máy chủ trả lỗi ${r.statusCode}.';
    return utf8.decode(r.bodyBytes, allowMalformed: true);
  }

  static Future<LinkResult> fetch(String platform, String raw) async {
    final url = raw.trim();
    if (url.isEmpty) throw 'Chưa dán link.';
    switch (platform) {
      case 'ytmusic':
      case 'youtube':
        return _youtube(platform, url);
      case 'spotify':
        return _spotify(url);
      case 'deezer':
        return _deezer(url);
      case 'soundcloud':
        return _soundcloud(url);
    }
    throw 'Chưa hỗ trợ nền tảng này.';
  }

  // ------------------------------------------------------------------ YouTube / YouTube Music

  static Future<LinkResult> _youtube(String src, String url) async {
    final list = RegExp(r'[?&]list=([\w-]+)').firstMatch(url)?.group(1);
    if (list != null && !list.startsWith('RD')) {
      final r = await MusicYt.playlist(list, source: src);
      if (r.tracks.isEmpty) throw 'Danh sách phát trống hoặc ở chế độ riêng tư.';
      return LinkResult(r.name, r.tracks);
    }
    final t = await MusicYt.video(url, source: src);
    return LinkResult(t.title, [t], cover: t.cover);
  }

  // ------------------------------------------------------------------ Spotify

  /// Tìm trong cây JSON một danh sách các bản ghi có "title" và "subtitle"/"artists" (danh sách bài).
  static List<Map<String, dynamic>>? _findTrackList(dynamic n) {
    if (n is List) {
      if (n.isNotEmpty &&
          n.every((e) => e is Map && e['title'] != null && (e['subtitle'] != null || e['artists'] != null))) {
        return [for (final e in n) Map<String, dynamic>.from(e as Map)];
      }
      for (final e in n) {
        final r = _findTrackList(e);
        if (r != null) return r;
      }
    } else if (n is Map) {
      for (final e in n.values) {
        final r = _findTrackList(e);
        if (r != null) return r;
      }
    }
    return null;
  }

  static dynamic _findKey(dynamic n, String key) {
    if (n is Map) {
      if (n[key] is String && (n[key] as String).isNotEmpty) return n[key];
      for (final e in n.values) {
        final r = _findKey(e, key);
        if (r != null) return r;
      }
    } else if (n is List) {
      for (final e in n) {
        final r = _findKey(e, key);
        if (r != null) return r;
      }
    }
    return null;
  }

  static int _durMs(dynamic d) {
    if (d is num) return d > 100000 ? d.toInt() : (d * 1000).toInt();
    if (d is String && d.contains(':')) {
      final p = d.split(':').map((x) => int.tryParse(x) ?? 0).toList();
      var s = 0;
      for (final x in p) {
        s = s * 60 + x;
      }
      return s * 1000;
    }
    return 0;
  }

  static Future<LinkResult> _spotify(String raw) async {
    var url = raw;
    final uri = RegExp(r'spotify:(playlist|album|track):(\w+)').firstMatch(raw);
    String? kind, id;
    if (uri != null) {
      kind = uri.group(1);
      id = uri.group(2);
    } else {
      final m = RegExp(r'spotify\.com/(?:intl-[\w-]+/)?(playlist|album|track)/(\w+)').firstMatch(url);
      kind = m?.group(1);
      id = m?.group(2);
    }
    if (kind == null || id == null) {
      throw 'Link Spotify phải là bài hát, album hoặc danh sách phát (open.spotify.com/playlist/…).';
    }
    final html = await _get('https://open.spotify.com/embed/$kind/$id');
    final m = RegExp(r'<script id="__NEXT_DATA__"[^>]*>(.*?)</script>', dotAll: true).firstMatch(html);
    if (m == null) throw 'Spotify không trả dữ liệu danh sách (danh sách riêng tư hoặc Spotify đã đổi trang nhúng).';
    final data = jsonDecode(m.group(1)!);
    final name = '${_findKey(data, 'name') ?? _findKey(data, 'title') ?? 'Spotify'}';
    final items = _findTrackList(data);
    final out = <Track>[];
    if (items != null) {
      for (final e in items) {
        final uriS = '${e['uri'] ?? ''}';
        final tid = uriS.contains(':') ? uriS.split(':').last : '${e['id'] ?? e['title']}';
        String artist = '${e['subtitle'] ?? ''}';
        if (artist.isEmpty && e['artists'] is List) {
          artist = [for (final a in e['artists'] as List) if (a is Map) '${a['name']}'].join(', ');
        }
        out.add(Track(
          source: 'spotify',
          sourceId: tid,
          title: '${e['title']}',
          artist: artist.replaceAll('\u00a0', ' '),
          durationMs: _durMs(e['duration'] ?? e['durationMs']),
        ));
      }
    } else if (kind == 'track') {
      // Bài lẻ: tên nằm ở "name" / "title", ca sĩ ở "artists".
      final title = '${_findKey(data, 'title') ?? _findKey(data, 'name') ?? ''}';
      var artist = '';
      final a = _findKey(data, 'subtitle');
      if (a != null) artist = '$a';
      if (title.isNotEmpty) {
        out.add(Track(source: 'spotify', sourceId: id, title: title, artist: artist));
      }
    }
    if (out.isEmpty) throw 'Không đọc được bài nào từ link Spotify này.';
    return LinkResult(name, out);
  }

  // ------------------------------------------------------------------ Deezer

  static Future<LinkResult> _deezer(String raw) async {
    var url = raw;
    if (url.contains('deezer.page.link')) {
      final r = await http.get(Uri.parse(url), headers: {'User-Agent': _ua}).timeout(const Duration(seconds: 20));
      final loc = RegExp(r'deezer\.com/[\w/-]*?(playlist|album|track)/(\d+)').firstMatch(r.body);
      if (loc != null) url = 'https://www.deezer.com/${loc.group(1)}/${loc.group(2)}';
    }
    final m = RegExp(r'deezer\.com/(?:[\w-]+/)?(playlist|album|track)/(\d+)').firstMatch(url);
    if (m == null) throw 'Link Deezer phải là bài hát, album hoặc danh sách phát.';
    final kind = m.group(1)!;
    final id = m.group(2)!;
    final j = jsonDecode(await _get('https://api.deezer.com/$kind/$id')) as Map<String, dynamic>;
    if (j['error'] != null) throw 'Deezer: ${(j['error'] as Map)['message'] ?? 'không mở được'}';
    Track tr(Map e, {String cover = ''}) => Track(
          source: 'deezer',
          sourceId: '${e['id']}',
          title: '${e['title']}',
          artist: '${(e['artist'] as Map?)?['name'] ?? ''}',
          album: '${(e['album'] as Map?)?['title'] ?? ''}',
          durationMs: ((e['duration'] as num?) ?? 0).toInt() * 1000,
          cover: '${(e['album'] as Map?)?['cover_medium'] ?? cover}',
        );
    if (kind == 'track') {
      final t = tr(j);
      return LinkResult(t.title, [t], cover: t.cover);
    }
    final cover = '${j['picture_medium'] ?? j['cover_medium'] ?? ''}';
    final data = ((j['tracks'] as Map?)?['data'] as List?) ?? [];
    final out = [for (final e in data) tr(e as Map, cover: cover)];
    if (out.isEmpty) throw 'Danh sách Deezer trống hoặc riêng tư.';
    return LinkResult('${j['title']}', out, cover: cover);
  }

  // ------------------------------------------------------------------ SoundCloud

  static Future<LinkResult> _soundcloud(String raw) async {
    final url = raw.split('?').first;
    final html = await _get(url);
    final m = RegExp(r'window\.__sc_hydration\s*=\s*(\[.*?\]);\s*</script>', dotAll: true).firstMatch(html);
    if (m == null) throw 'SoundCloud không trả dữ liệu cho link này.';
    final data = jsonDecode(m.group(1)!) as List;
    final out = <Track>[];
    String name = 'SoundCloud';
    void addTrack(Map e) {
      final title = e['title'];
      if (title == null) return;
      final user = (e['user'] as Map?)?['username'] ?? e['publisher_metadata']?['artist'] ?? '';
      out.add(Track(
        source: 'soundcloud',
        sourceId: '${e['permalink_url'] ?? e['id']}',
        title: '$title',
        artist: '$user',
        durationMs: ((e['full_duration'] ?? e['duration'] ?? 0) as num).toInt(),
        cover: '${e['artwork_url'] ?? ''}'.replaceAll('-large', '-t300x300'),
      ));
    }

    for (final h in data) {
      if (h is! Map) continue;
      final d = h['data'];
      if (h['hydratable'] == 'playlist' && d is Map) {
        name = '${d['title'] ?? name}';
        for (final t in (d['tracks'] as List? ?? [])) {
          if (t is Map) addTrack(t);
        }
      } else if (h['hydratable'] == 'sound' && d is Map) {
        name = '${d['title'] ?? name}';
        addTrack(d);
      }
    }
    if (out.isEmpty) throw 'Không đọc được bài nào từ link SoundCloud này (có thể danh sách quá dài hoặc riêng tư).';
    return LinkResult(name, out);
  }
}
