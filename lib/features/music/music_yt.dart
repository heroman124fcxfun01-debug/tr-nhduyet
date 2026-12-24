import 'dart:async';
import 'dart:io';

import 'package:path_provider/path_provider.dart';
import 'package:youtube_explode_dart/youtube_explode_dart.dart' as yx;

import 'music_models.dart';
import 'vision_yt.dart';

/// Một lựa chọn chất lượng video: hoặc luồng đã ghép sẵn tiếng ([audio] == null),
/// hoặc luồng chỉ có hình ([info]) đi kèm luồng tiếng riêng ([audio]), app phát hai luồng song song.
class MuxOpt {
  MuxOpt(this.label, this.height, this.info, {this.audio, this.hls});
  final String label;
  final int height;
  final yx.StreamInfo? info;
  final yx.AudioOnlyStreamInfo? audio;

  /// Mức chất lượng lấy từ danh sách HLS của máy khách visionOS (hình + tiếng đã ghép, phát qua cầu nối cục bộ).
  final HlsVar? hls;
  bool get split => audio != null;
  bool get downloadable => info != null && audio == null;
}

/// Phần nói chuyện với YouTube cho mục Music: tìm bài, lấy link âm thanh, đọc danh sách phát.
class MusicYt {
  static final yx.YoutubeExplode _yt = yx.YoutubeExplode();

  /// Các "máy khách" YouTube để thử. YouTube hay chặn từng loại một nên thử nhiều loại cùng lúc, lấy cái nào ra trước.
  static List<(String, yx.YoutubeApiClient)> get _clients => [
        ('androidVr', yx.YoutubeApiClient.androidVr),
        ('tv', yx.YoutubeApiClient.tv),
        ('tvEmbedded', yx.YoutubeApiClient.tvSimplyEmbedded),
        ('androidSdkless', yx.YoutubeApiClient.androidSdkless),
        ('mweb', yx.YoutubeApiClient.mweb),
        ('ios', yx.YoutubeApiClient.ios),
        ('android', yx.YoutubeApiClient.android),
        ('safari', yx.YoutubeApiClient.safari),
      ];

  static String _short(Object e) {
    var m = e.toString().split('\n').first.trim();
    m = m.replaceAll(RegExp(r'^\w*Exception: '), '');
    return m.length > 90 ? '${m.substring(0, 90)}…' : m;
  }

  /// Chạy mọi máy khách cùng lúc, trả kết quả của cái đầu tiên lấy được (hàm [pick] trả null là không dùng được).
  static Future<T> _race<T>(String id, T? Function(yx.StreamManifest m) pick, String empty,
      {int sec = 25}) {
    final done = Completer<T>();
    final errs = <String>[];
    var left = _clients.length;
    void fin() {
      left--;
      if (left == 0 && !done.isCompleted) {
        done.completeError(errs.isEmpty ? empty : errs.join(' | '));
      }
    }

    for (final (name, c) in _clients) {
      _yt.videos.streams
          .getManifest(id, ytClients: [c])
          .timeout(Duration(seconds: sec))
          .then((m) {
        final r = pick(m);
        if (r != null) {
          if (!done.isCompleted) done.complete(r);
        } else {
          errs.add('$name: $empty');
        }
        fin();
      }).catchError((Object e) {
        errs.add('$name: ${_short(e)}');
        fin();
      });
    }
    return done.future;
  }

  static String thumb(String id) => 'https://i.ytimg.com/vi/$id/mqdefault.jpg';

  /// Luồng chỉ có âm thanh của một video, ưu tiên mp4/m4a để máy phát chắc chắn mở được.
  /// [forPlay]: chọn bản bitrate không quá 160 kbps cho mở nhanh; không thì lấy bản lớn nhất (để tải).
  static Future<yx.AudioOnlyStreamInfo> audio(String id, {bool forPlay = false}) {
    return _race<yx.AudioOnlyStreamInfo>(id, (m) {
      final all = m.audioOnly.toList();
      if (all.isEmpty) return null;
      final mp4 = all.where((s) => s.container.name == 'mp4').toList();
      final pool = mp4.isNotEmpty ? mp4 : all;
      pool.sort((a, b) => b.size.totalBytes.compareTo(a.size.totalBytes));
      if (forPlay) {
        final fast = pool.where((s) => s.bitrate.bitsPerSecond <= 160000).toList();
        if (fast.isNotEmpty) return fast.first;
        return pool.last;
      }
      return pool.first;
    }, 'không có luồng âm thanh');
  }

  /// Các lựa chọn xem video, chất lượng cao xếp trước: luồng đã ghép tiếng (nếu YouTube còn đưa)
  /// cộng luồng chỉ-hình đi kèm tiếng riêng (phần lớn video hiện chỉ còn kiểu này).
  static Future<List<MuxOpt>> muxed(String id) {
    return _race<List<MuxOpt>>(id, (m) {
      final out = <MuxOpt>[];
      final heights = <int>{};
      final mux = m.muxed.toList()
        ..sort((a, b) => b.videoResolution.height.compareTo(a.videoResolution.height));
      for (final s in mux) {
        if (heights.add(s.videoResolution.height)) {
          out.add(MuxOpt(s.videoQualityLabel, s.videoResolution.height, s));
        }
      }
      // Tiếng đi kèm: mp4 (m4a) bitrate không quá 160 kbps cho nhẹ.
      final au = m.audioOnly.where((a) => a.container.name == 'mp4').toList()
        ..sort((a, b) => b.bitrate.bitsPerSecond.compareTo(a.bitrate.bitsPerSecond));
      yx.AudioOnlyStreamInfo? a;
      if (au.isNotEmpty) {
        final ok = au.where((x) => x.bitrate.bitsPerSecond <= 160000).toList();
        a = ok.isNotEmpty ? ok.first : au.last;
      }
      if (a != null) {
        final vo = m.videoOnly.where((v) => v.container.name == 'mp4').toList()
          ..sort((x, y) => y.videoResolution.height.compareTo(x.videoResolution.height));
        for (final v in vo) {
          final h = v.videoResolution.height;
          if (h > 1080 || !heights.add(h)) continue;
          out.add(MuxOpt(v.videoQualityLabel, h, v, audio: a));
        }
      }
      if (out.isEmpty) return null;
      out.sort((x, y) => y.height.compareTo(x.height));
      return out;
    }, 'không có luồng hình');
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

  /// Đọc một video YouTube từ link hoặc mã.
  static Future<Track> video(String urlOrId, {String source = 'youtube'}) async {
    final v = await _yt.videos.get(urlOrId);
    return _track(v, source);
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

  // ---------------------------------------------------------------- tìm kiếm kiểu NewPipe

  static int _ms(dynamic d) {
    try {
      if (d is Duration) return d.inMilliseconds;
      if (d is String && d.contains(':')) {
        final parts = d.split(':').map((x) => int.tryParse(x.trim()) ?? 0).toList();
        var sec = 0;
        for (final x in parts) {
          sec = sec * 60 + x;
        }
        return sec * 1000;
      }
    } catch (_) {}
    return 0;
  }

  static String durText(int ms) => ms <= 0 ? '' : _fmt(Duration(milliseconds: ms));

  static String _fmt(Duration d) {
    final h = d.inHours;
    final m = d.inMinutes % 60;
    final s = d.inSeconds % 60;
    final ss = s.toString().padLeft(2, '0');
    return h > 0 ? '$h:${m.toString().padLeft(2, '0')}:$ss' : '${d.inMinutes}:$ss';
  }

  static List<NpHit> _hits(Iterable<dynamic> list) {
    final out = <NpHit>[];
    for (final dynamic r in list) {
      try {
        if (r is yx.SearchVideo) {
          final dynamic d = r;
          var live = false;
          try {
            live = d.isLive == true;
          } catch (_) {}
          if (live) continue;
          final id = '${r.id}';
          final ms = _ms(d.duration);
          out.add(NpHit(
            track: Track(
              source: 'youtube',
              sourceId: id,
              title: r.title,
              artist: r.author,
              durationMs: ms,
              cover: 'https://i.ytimg.com/vi/$id/hqdefault.jpg',
            ),
            title: r.title,
            sub: r.author,
            cover: 'https://i.ytimg.com/vi/$id/hqdefault.jpg',
            dur: durText(ms),
          ));
        } else if (r is yx.SearchPlaylist) {
          final dynamic d = r;
          var n = '';
          try {
            n = ' · ${d.videoCount} video';
          } catch (_) {}
          out.add(NpHit(
            plId: '${r.id}',
            title: r.title,
            sub: 'Danh sách phát$n',
            cover: '',
            dur: '',
          ));
        }
      } catch (_) {}
    }
    return out;
  }

  /// Tìm kiếm (video và danh sách phát). [page] dùng cho [nextPage].
  static Future<({List<NpHit> items, dynamic page})> searchContent(String q) async {
    dynamic list;
    try {
      list = await _yt.search.searchContent(q);
    } catch (_) {
      list = null;
    }
    if (list != null) {
      return (items: _hits(list as Iterable<dynamic>), page: list);
    }
    final r = await _yt.search.search(q);
    final items = <NpHit>[
      for (final v in r)
        if (!v.isLive)
          NpHit(
            track: _track(v, 'youtube'),
            title: v.title,
            sub: v.author,
            cover: 'https://i.ytimg.com/vi/${v.id.value}/hqdefault.jpg',
            dur: durText(v.duration?.inMilliseconds ?? 0),
          )
    ];
    return (items: items, page: r);
  }

  /// Trang kế của kết quả tìm kiếm; null khi hết.
  static Future<({List<NpHit> items, dynamic page})?> nextPage(dynamic page) async {
    try {
      final dynamic next = await page.nextPage();
      if (next == null) return null;
      return (items: _hits(next as Iterable<dynamic>), page: next);
    } catch (_) {
      return null;
    }
  }
}

/// Một kết quả tìm kiếm: video ([track]) hoặc danh sách phát ([plId]).
class NpHit {
  NpHit({this.track, this.plId, required this.title, required this.sub, required this.cover, required this.dur});
  final Track? track;
  final String? plId;
  final String title;
  final String sub;
  final String cover;
  final String dur;
}
