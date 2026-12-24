import 'dart:async';
import 'dart:io';

import 'package:path_provider/path_provider.dart';
import 'package:youtube_explode_dart/youtube_explode_dart.dart' as yx;

import 'music_models.dart';

/// Phần nói chuyện với YouTube cho mục Music: tìm bài, lấy link âm thanh, đọc danh sách phát.
class MusicYt {
  static final yx.YoutubeExplode _yt = yx.YoutubeExplode();

  static List<yx.YoutubeApiClient> get _clients => [
        yx.YoutubeApiClient.androidVr,
        yx.YoutubeApiClient.ios,
        yx.YoutubeApiClient.tvSimplyEmbedded,
      ];

  static String thumb(String id) => 'https://i.ytimg.com/vi/$id/mqdefault.jpg';

  /// Luồng chỉ có âm thanh tốt nhất của một video (ưu tiên mp4/m4a để máy phát chắc chắn mở được).
  static Future<yx.AudioOnlyStreamInfo> audio(String id) async {
    Object? last;
    for (final c in _clients) {
      try {
        final m = await _yt.videos.streams
            .getManifest(id, ytClients: [c])
            .timeout(const Duration(seconds: 20));
        final all = m.audioOnly.toList();
        if (all.isEmpty) continue;
        final mp4 = all.where((s) => s.container.name == 'mp4').toList();
        final pool = mp4.isNotEmpty ? mp4 : all;
        pool.sort((a, b) => b.size.totalBytes.compareTo(a.size.totalBytes));
        return pool.first;
      } catch (e) {
        last = e;
      }
    }
    throw last ?? 'YouTube không trả link âm thanh.';
  }

  static Stream<List<int>> stream(yx.StreamInfo info) => _yt.videos.streams.get(info);

  static String extOf(yx.AudioOnlyStreamInfo info) {
    final n = info.container.name;
    return n == 'mp4' ? 'm4a' : n;
  }

  /// Tải trọn âm thanh về thư mục tạm rồi phát từ tệp (dùng khi phát trực tiếp bằng link bị từ chối).
  static Future<File> cacheFile(String id, yx.AudioOnlyStreamInfo info) async {
    final tmp = await getTemporaryDirectory();
    final dir = Directory('${tmp.path}/music_cache');
    if (!dir.existsSync()) dir.createSync(recursive: true);
    final f = File('${dir.path}/$id.${extOf(info)}');
    if (f.existsSync() && f.lengthSync() > 0) return f;
    final part = File('${f.path}.part');
    final sink = part.openWrite();
    try {
      await for (final chunk in stream(info)) {
        sink.add(chunk);
      }
      await sink.flush();
    } finally {
      await sink.close();
    }
    await part.rename(f.path);
    return f;
  }

  static Track _track(yx.Video v, String source) => Track(
        source: source,
        sourceId: v.id.value,
        title: v.title,
        artist: v.author,
        durationMs: v.duration?.inMilliseconds ?? 0,
        cover: thumb(v.id.value),
      );

  /// Tìm bài trên YouTube.
  static Future<List<Track>> search(String q) async {
    final r = await _yt.search.search(q);
    final out = <Track>[];
    for (final v in r) {
      if (v.isLive) continue;
      out.add(_track(v, 'youtube'));
    }
    return out;
  }

  /// Đọc một danh sách phát YouTube (công khai hoặc không công khai nhưng biết link), tối đa 500 bài.
  static Future<({String name, List<Track> tracks})> playlist(String urlOrId,
      {String source = 'youtube'}) async {
    final p = await _yt.playlists.get(urlOrId);
    final out = <Track>[];
    await for (final v in _yt.playlists.getVideos(p.id)) {
      out.add(_track(v, source));
      if (out.length >= 500) break;
    }
    return (name: p.title, tracks: out);
  }

  /// Tìm bản YouTube tương ứng cho bài chỉ có thông tin (Spotify, Zing...). Trả mã video, rỗng nếu không thấy.
  static Future<String> match(Track t) async {
    final q = '${t.artist} ${t.title}'.trim();
    if (q.isEmpty) return '';
    final r = await _yt.search.search(q);
    yx.Video? first;
    for (final v in r) {
      if (v.isLive) continue;
      first ??= v;
      final d = v.duration?.inMilliseconds ?? 0;
      if (t.durationMs > 0 && d > 0) {
        if ((d - t.durationMs).abs() < t.durationMs * 0.25) return v.id.value;
      } else {
        break;
      }
    }
    return first?.id.value ?? '';
  }
}
