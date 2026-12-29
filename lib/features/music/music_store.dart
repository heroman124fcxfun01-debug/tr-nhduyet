import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:path_provider/path_provider.dart';

import '../web/web_tools.dart';
import '../../core/widgets/cover_art.dart';
import 'music_models.dart';
import 'online/platform_api.dart';
import 'music_yt.dart';

/// Thư viện riêng: bài đã lưu, danh sách phát (của mình và đồng bộ từ nền tảng), bài đã tải.
/// Lưu thành một tệp JSON trong bộ nhớ của app.
class MusicStore extends ChangeNotifier {
  MusicStore._();
  static final MusicStore instance = MusicStore._();

  /// Mọi bài đã biết, theo khóa `nguồn:mã`.
  final Map<String, Track> tracks = {};

  /// Khóa các bài trong "Thư viện riêng".
  final Set<String> saved = {};
  final List<MusicPlaylist> playlists = [];

  /// Khóa các bài vừa nghe, mới nhất đứng đầu.
  final List<String> recent = [];

  /// Bài đang tải (khóa → mục tải).
  final Map<String, DownloadItem> downloads = {};

  /// Bài tải lỗi (khóa → lý do), để hiện nút thử lại.
  final Map<String, String> failed = {};

  bool _loaded = false;
  Timer? _saveT;

  Future<File> _file() async {
    final d = await getApplicationDocumentsDirectory();
    return File('${d.path}/music_library.json');
  }

  Future<Directory> musicDir() async {
    final d = await getApplicationDocumentsDirectory();
    final m = Directory('${d.path}/Music');
    if (!m.existsSync()) m.createSync(recursive: true);
    return m;
  }

  Future<void> load() async {
    if (_loaded) return;
    _loaded = true;
    try {
      final f = await _file();
      if (f.existsSync()) {
        final j = jsonDecode(await f.readAsString()) as Map<String, dynamic>;
        for (final e in (j['tracks'] as List? ?? const [])) {
          final t = Track.fromJson(Map<String, dynamic>.from(e as Map));
          tracks[t.key] = t;
        }
        for (final k in (j['saved'] as List? ?? const [])) {
          saved.add('$k');
        }
        for (final k in (j['recent'] as List? ?? const [])) {
          if (!recent.contains('$k')) recent.add('$k');
        }
        for (final e in (j['playlists'] as List? ?? const [])) {
          playlists.add(MusicPlaylist.fromJson(Map<String, dynamic>.from(e as Map)));
        }
      }
    } catch (_) {}
    DownloadCenter.instance.addListener(_onDl);
    notifyListeners();
  }

  void _persist() {
    _saveT?.cancel();
    _saveT = Timer(const Duration(milliseconds: 400), () async {
      try {
        final keep = <String>{...saved, ...recent};
        for (final p in playlists) {
          keep.addAll(p.keys);
        }
        final out = {
          'tracks': [
            for (final t in tracks.values)
              if (keep.contains(t.key) || t.localPath.isNotEmpty) t.toJson()
          ],
          'saved': saved.toList(),
          'recent': recent,
          'playlists': [for (final p in playlists) p.toJson()],
        };
        final f = await _file();
        await f.writeAsString(jsonEncode(out));
      } catch (_) {}
    });
  }

  /// Báo đã đổi (từ chỗ khác sửa trực tiếp một bài, ví dụ lưu mã bản YouTube tìm được).
  void touch() {
    _persist();
    notifyListeners();
  }

  /// Thêm bài vào danh sách đã biết; bài đã có thì bổ sung chỗ còn thiếu và trả bài đang có.
  Track upsert(Track t) {
    final old = tracks[t.key];
    if (old == null) {
      tracks[t.key] = t;
      return t;
    }
    if (old.artist.isEmpty) old.artist = t.artist;
    if (old.cover.isEmpty) old.cover = t.cover;
    if (old.durationMs == 0) old.durationMs = t.durationMs;
    if (old.album.isEmpty) old.album = t.album;
    if (t.downloadUrl.isNotEmpty) old.downloadUrl = t.downloadUrl;
    old.extra.addAll(t.extra);
    return old;
  }

  /// Ghi vào "Nghe gần đây" (giữ 60 bài).
  void markPlayed(Track t) {
    final x = upsert(t);
    recent
      ..remove(x.key)
      ..insert(0, x.key);
    if (recent.length > 60) recent.removeRange(60, recent.length);
    touch();
  }

  List<Track> recentOf([String? source]) => [
        for (final k in recent)
          if (tracks[k] != null && (source == null || tracks[k]!.source == source)) tracks[k]!
      ];

  void clearRecent() {
    recent.clear();
    touch();
  }

  bool isSaved(String key) => saved.contains(key);

  Track save(Track t) {
    final x = upsert(t);
    saved.add(x.key);
    touch();
    return x;
  }

  int saveAll(Iterable<Track> list) {
    var n = 0;
    for (final t in list) {
      final x = upsert(t);
      if (saved.add(x.key)) n++;
    }
    touch();
    return n;
  }

  void unsave(String key) {
    saved.remove(key);
    touch();
  }

  // ---------------------------------------------------------------- danh sách phát

  MusicPlaylist createPlaylist(String name) {
    final p = MusicPlaylist(
        id: 'pl${DateTime.now().microsecondsSinceEpoch}', name: name.trim().isEmpty ? 'Danh sách mới' : name.trim());
    playlists.add(p);
    touch();
    return p;
  }

  void addToPlaylist(MusicPlaylist p, Track t) {
    final x = upsert(t);
    if (!p.keys.contains(x.key)) p.keys.add(x.key);
    touch();
  }

  void removeFromPlaylist(MusicPlaylist p, String key) {
    p.keys.remove(key);
    touch();
  }

  void setCover(MusicPlaylist p, String cover) {
    dropCoverImage(p.cover);
    p.cover = cover;
    touch();
  }

  void deletePlaylist(MusicPlaylist p) {
    dropCoverImage(p.cover);
    playlists.remove(p);
    touch();
  }

  void rename(MusicPlaylist p, String name) {
    if (name.trim().isEmpty) return;
    p.name = name.trim();
    touch();
  }

  List<Track> tracksOf(MusicPlaylist p) =>
      [for (final k in p.keys) if (tracks[k] != null) tracks[k]!];

  /// Nhận một danh sách phát đồng bộ từ nền tảng. Đã có (cùng nguồn, cùng link hoặc tên) thì cập nhật.
  MusicPlaylist importPlaylist(
      {required String source,
      required String name,
      required String remote,
      required List<Track> list}) {
    MusicPlaylist? p;
    for (final x in playlists) {
      if (x.source == source && ((remote.isNotEmpty && x.remote == remote) || x.name == name)) {
        p = x;
        break;
      }
    }
    if (p == null) {
      p = MusicPlaylist(
          id: 'pl${DateTime.now().microsecondsSinceEpoch}', name: name, source: source, remote: remote);
      playlists.add(p);
    }
    p.name = name;
    p.keys
      ..clear()
      ..addAll([for (final t in list) upsert(t).key]);
    p.syncedAt = DateTime.now().millisecondsSinceEpoch;
    touch();
    return p;
  }

  // ---------------------------------------------------------------- thêm từ máy / link

  static const _audioExt = {'mp3', 'm4a', 'aac', 'flac', 'ogg', 'opus', 'wav', 'wma', 'amr'};

  /// Chọn tệp nhạc trong máy, chép vào thư mục Music của app và lưu vào thư viện.
  /// Trả số bài thêm và số tệp không nhập được; null nếu không chọn gì.
  Future<({int added, int failed})?> addLocalFiles() async {
    final res = await FilePicker.platform.pickFiles(type: FileType.audio, allowMultiple: true);
    if (res == null) return null;
    final dir = await musicDir();
    var n = 0;
    var failed = 0;
    for (final pf in res.files) {
      final p = pf.path;
      if (p == null) {
        failed++;
        continue;
      }
      try {
        final name = p.split('/').last;
        var dst = File('${dir.path}/$name');
        var i = 1;
        while (dst.existsSync()) {
          final dot = name.lastIndexOf('.');
          final stem = dot > 0 ? name.substring(0, dot) : name;
          final ext = dot > 0 ? name.substring(dot) : '';
          dst = File('${dir.path}/$stem ($i)$ext');
          i++;
        }
        final dot = name.lastIndexOf('.');
        final ext = dot > 0 ? name.substring(dot + 1).toLowerCase() : '';
        if (ext.isNotEmpty && !_audioExt.contains(ext)) {
          failed++;
          continue;
        }
        await File(p).copy(dst.path);
        // Trình chọn tệp đã chép một bản tạm vào bộ nhớ đệm: bỏ đi cho khỏi tốn gấp đôi chỗ.
        if (p.contains('/cache/file_picker/')) {
          try {
            await File(p).delete();
          } catch (_) {}
        }
        var stem = dot > 0 ? name.substring(0, dot) : name;
        var artist = '';
        final cut = stem.indexOf(' - ');
        if (cut > 0) {
          artist = stem.substring(0, cut).trim();
          stem = stem.substring(cut + 3).trim();
        }
        final t = Track(
            source: 'local',
            sourceId: dst.path,
            title: stem,
            artist: artist,
            localPath: dst.path);
        saved.add(upsert(t).key);
        n++;
      } catch (_) {
        failed++;
      }
    }
    touch();
    return (added: n, failed: failed);
  }

  /// Thêm một link âm thanh trực tiếp (mp3, m4a, m3u8...).
  Track addUrl(String url, String title) {
    final u = url.trim();
    var name = title.trim();
    if (name.isEmpty) {
      final seg = Uri.tryParse(u)?.pathSegments;
      name = (seg != null && seg.isNotEmpty && seg.last.isNotEmpty) ? Uri.decodeComponent(seg.last) : u;
    }
    return save(Track(source: 'url', sourceId: u, title: name));
  }

  // ---------------------------------------------------------------- tải xuống

  /// Bắt đầu tải một bài. Trả lỗi (chữ) nếu không bắt đầu được, hoặc null.
  Future<String?> download(Track t) async {
    final x = upsert(t);
    if (!x.canDownload) return 'Bài này không có nguồn tải.';
    if (downloads.containsKey(x.key)) return null;
    failed.remove(x.key);
    saved.add(x.key);
    final base = x.artist.isEmpty ? x.title : '${x.artist} - ${x.title}';
    try {
      DownloadItem item;
      if (x.source == 'soundcloud') {
        item = await _downloadSoundCloud(x, base);
      } else if (x.isYoutube) {
        final info = await MusicYt.audio(x.sourceId);
        item = await DownloadCenter.instance.startMulti(
          '$base.${MusicYt.extOf(info)}',
          info.url,
          info.size.totalBytes,
          sub: 'Nhạc',
          fallback: () => MusicYt.stream(info),
        );
      } else {
        final uri = Uri.parse(x.sourceId);
        final last = uri.pathSegments.isEmpty ? '' : uri.pathSegments.last;
        final dot = last.lastIndexOf('.');
        final ext = dot > 0 && last.length - dot <= 5 ? last.substring(dot + 1) : 'mp3';
        item = await DownloadCenter.instance.startMulti(
          '$base.$ext',
          uri,
          -1,
          sub: 'Nhạc',
          fallback: () async* {
            final c = http.Client();
            try {
              final r = await c.send(http.Request('GET', uri));
              yield* r.stream;
            } finally {
              c.close();
            }
          },
        );
      }
      downloads[x.key] = item;
      touch();
      return null;
    } catch (e) {
      failed[x.key] = '$e';
      notifyListeners();
      return '$e';
    }
  }

  /// Tải bài SoundCloud mà nghệ sĩ bật cho tải, qua địa chỉ tải chính thức của API.
  Future<DownloadItem> _downloadSoundCloud(Track x, String base) async {
    final c = http.Client();
    try {
      final req = http.Request('GET', Uri.parse(x.downloadUrl))
        ..headers.addAll(await PlatformApi.soundcloudHeaders());
      final r = await c.send(req).timeout(const Duration(seconds: 30));
      if (r.statusCode != 200) throw 'SoundCloud không cho tải (lỗi ${r.statusCode}).';
      final cd = r.headers['content-disposition'] ?? '';
      final named = RegExp(r'\.(mp3|wav|flac|m4a|aac|ogg|opus|aiff?)', caseSensitive: false).firstMatch(cd);
      final type = r.headers['content-type'] ?? '';
      final ext = named?.group(1)?.toLowerCase() ??
          (type.contains('wav') ? 'wav' : (type.contains('flac') ? 'flac' : 'mp3'));
      return await DownloadCenter.instance.startMulti(
        '$base.$ext',
        r.request!.url,
        -1,
        sub: 'Nhạc',
        fallback: () async* {
          try {
            yield* r.stream;
          } finally {
            c.close();
          }
        },
      );
    } catch (_) {
      c.close();
      rethrow;
    }
  }

  /// Tải một luồng video đã ghép tiếng (bài YouTube) về thư mục YouTube trong Download.
  Future<String?> downloadVideo(Track t, MuxOpt o) async {
    final key = 'v:${t.key}';
    if (!o.downloadable) return 'Mức ${o.label} phát qua danh sách HLS nên chưa tải về được trong bản thử.';
    if (downloads.containsKey(key)) return null;
    failed.remove(key);
    try {
      final info = o.info!;
      final base = t.title.replaceAll(RegExp(r'[\\/:*?"<>|]'), '_');
      final item = await DownloadCenter.instance.startMulti(
        '$base ${o.label}.${info.container.name}',
        info.url,
        info.size.totalBytes,
        sub: 'YouTube',
        fallback: () => MusicYt.stream(info),
      );
      downloads[key] = item;
      notifyListeners();
      return null;
    } catch (e) {
      failed[key] = '$e';
      notifyListeners();
      return '$e';
    }
  }

  void _onDl() {
    var changed = false;
    for (final k in downloads.keys.toList()) {
      final item = downloads[k]!;
      if (item.state == DlState.done && item.path.isNotEmpty) {
        tracks[k]?.localPath = item.path;
        downloads.remove(k);
        changed = true;
      } else if (item.state == DlState.failed) {
        failed[k] = item.error.isEmpty ? 'Tải lỗi' : item.error;
        downloads.remove(k);
        changed = true;
      }
    }
    if (changed) _persist();
    if (downloads.isNotEmpty || changed) notifyListeners();
  }

  /// Hủy một bài đang tải.
  void cancelDownload(String key) {
    final item = downloads[key];
    if (item == null) return;
    item.cancelled = true;
    downloads.remove(key);
    notifyListeners();
  }

  /// Xóa tệp đã tải (bài vẫn ở trong thư viện).
  Future<void> deleteFile(Track t) async {
    try {
      if (t.localPath.isNotEmpty) await File(t.localPath).delete();
    } catch (_) {}
    t.localPath = '';
    touch();
  }
}
