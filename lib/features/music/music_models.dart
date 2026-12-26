import 'dart:io';

import 'package:flutter/material.dart';
import 'package:phosphor_flutter/phosphor_flutter.dart';

/// Một nguồn nhạc: nhãn, màu và biểu tượng hiện trên từng bài.
class MusicSrc {
  const MusicSrc(this.id, this.name, this.color, this.icon);
  final String id;
  final String name;
  final Color color;
  final PhosphorDuotoneIconData icon;
}

const List<MusicSrc> kMusicSrcs = [
  MusicSrc('local', 'Trong máy', Color(0xFF5B8DEF), PhosphorIconsDuotone.folder),
  MusicSrc('youtube', 'YouTube', Color(0xFFFF2D2D), PhosphorIconsDuotone.youtubeLogo),
  MusicSrc('url', 'Link', Color(0xFF7A7A85), PhosphorIconsDuotone.link),
  MusicSrc('ytmusic', 'YouTube Music', Color(0xFFFF0033), PhosphorIconsDuotone.playlist),
  MusicSrc('spotify', 'Spotify', Color(0xFF1DB954), PhosphorIconsDuotone.waveform),
  MusicSrc('zing', 'Zing MP3', Color(0xFF8D22C3), PhosphorIconsDuotone.vinylRecord),
  MusicSrc('nct', 'NhacCuaTui', Color(0xFF00A8FF), PhosphorIconsDuotone.headphones),
  MusicSrc('soundcloud', 'SoundCloud', Color(0xFFFF5500), PhosphorIconsDuotone.cloud),
  MusicSrc('deezer', 'Deezer', Color(0xFFA238FF), PhosphorIconsDuotone.equalizer),
];

MusicSrc musicSrc(String id) =>
    kMusicSrcs.firstWhere((s) => s.id == id, orElse: () => kMusicSrcs.first);

/// Một bài hát. Mọi nguồn đều quy về kiểu này.
/// [sourceId]: mã video YouTube, đường dẫn tệp, link trực tiếp, hoặc mã bài ở nền tảng (Spotify...).
/// Bài chỉ có thông tin (Spotify, Zing...) không có tệp riêng; khi phát, app tìm bản tương ứng trên
/// YouTube và lưu mã đó vào [matchId].
class Track {
  Track({
    required this.source,
    required this.sourceId,
    required this.title,
    this.artist = '',
    this.album = '',
    this.durationMs = 0,
    this.cover = '',
    this.localPath = '',
    this.matchId = '',
    int? addedAt,
    this.downloadUrl = '',
    Map<String, String>? extra,
  })  : extra = extra ?? {},
        addedAt = addedAt ?? DateTime.now().millisecondsSinceEpoch;

  final String source;
  final String sourceId;
  String title;
  String artist;
  String album;
  int durationMs;
  String cover;

  /// Tệp đã tải về hoặc nằm trong máy; rỗng là chưa có.
  String localPath;

  /// Mã video YouTube tìm được cho bài chỉ có thông tin.
  String matchId;
  int addedAt;

  /// Địa chỉ tải do nền tảng cấp khi nghệ sĩ cho phép (SoundCloud); rỗng là không cho tải.
  String downloadUrl;

  /// Thông tin thêm để hiện (nhãn → giá trị): ngày phát hành, thể loại, lượt nghe...
  final Map<String, String> extra;

  /// Phát bằng trình phát nhúng chính thức của nền tảng (không có tệp trong máy).
  bool get isEmbed =>
      !hasFile && (source == 'ytmusic' || source == 'spotify' || source == 'soundcloud');

  /// Trang của bài trên nền tảng gốc; rỗng nếu không có.
  String get webUrl => switch (source) {
        'youtube' => 'https://www.youtube.com/watch?v=$sourceId',
        'ytmusic' => sourceId.startsWith('list:')
            ? 'https://music.youtube.com/playlist?list=${sourceId.substring(5)}'
            : 'https://music.youtube.com/watch?v=$sourceId',
        'spotify' =>
          'https://open.spotify.com/${sourceId.contains('/') ? sourceId : 'track/$sourceId'}',
        'deezer' => 'https://www.deezer.com/track/$sourceId',
        'soundcloud' => sourceId.startsWith('http') ? sourceId : '',
        _ => '',
      };

  String get key => '$source:$sourceId';

  /// Là một video YouTube thật (mã 11 ký tự).
  bool get isYoutube =>
      (source == 'youtube' || source == 'ytmusic') && sourceId.length == 11;

  /// Mã YouTube dùng để phát (của bài, hoặc bản tìm được).
  String get ytId => isYoutube ? sourceId : matchId;

  /// Có tệp nghe được ngay không cần mạng.
  bool get hasFile {
    if (localPath.isEmpty) return false;
    try {
      return File(localPath).existsSync();
    } catch (_) {
      return false;
    }
  }

  /// Nút tải chỉ hiện khi có nguồn tải hợp lệ: tìm kiếm YouTube trong Thư viện, link âm thanh
  /// trực tiếp, và bài SoundCloud mà nghệ sĩ bật cho tải. YouTube Music, Spotify, Deezer không cho tải.
  bool get canDownload =>
      !hasFile &&
      ((source == 'youtube' && isYoutube) ||
          source == 'url' ||
          (source == 'soundcloud' && downloadUrl.isNotEmpty));

  String get line => artist.isEmpty ? musicSrc(source).name : artist;

  Map<String, dynamic> toJson() => {
        's': source,
        'i': sourceId,
        't': title,
        'a': artist,
        'b': album,
        'd': durationMs,
        'c': cover,
        'p': localPath,
        'm': matchId,
        'at': addedAt,
        if (downloadUrl.isNotEmpty) 'dl': downloadUrl,
        if (extra.isNotEmpty) 'x': extra,
      };

  factory Track.fromJson(Map<String, dynamic> j) => Track(
        source: '${j['s'] ?? 'local'}',
        sourceId: '${j['i'] ?? ''}',
        title: '${j['t'] ?? ''}',
        artist: '${j['a'] ?? ''}',
        album: '${j['b'] ?? ''}',
        durationMs: (j['d'] as num?)?.toInt() ?? 0,
        cover: '${j['c'] ?? ''}',
        localPath: '${j['p'] ?? ''}',
        matchId: '${j['m'] ?? ''}',
        addedAt: (j['at'] as num?)?.toInt(),
        downloadUrl: '${j['dl'] ?? ''}',
        extra: {for (final e in ((j['x'] as Map?) ?? const {}).entries) '${e.key}': '${e.value}'},
      );
}

/// Danh sách phát: của riêng người dùng ([source] = 'mine') hoặc đồng bộ từ một nền tảng.
class MusicPlaylist {
  MusicPlaylist({
    required this.id,
    required this.name,
    this.source = 'mine',
    List<String>? keys,
    this.remote = '',
    this.syncedAt = 0,
    this.cover = '',
  }) : keys = keys ?? [];

  final String id;
  String name;
  final String source;
  final List<String> keys;
  final String remote;
  int syncedAt;

  /// Ảnh bìa: rỗng = bìa bài đầu tiên; 'f:<đường dẫn>' = ảnh từ máy; 't:n' / 'o:n' = mẫu.
  String cover;

  bool get mine => source == 'mine';

  Map<String, dynamic> toJson() => {
        'id': id,
        'n': name,
        's': source,
        'k': keys,
        'r': remote,
        'at': syncedAt,
        if (cover.isNotEmpty) 'cv': cover,
      };

  factory MusicPlaylist.fromJson(Map<String, dynamic> j) => MusicPlaylist(
        id: '${j['id']}',
        name: '${j['n'] ?? ''}',
        source: '${j['s'] ?? 'mine'}',
        keys: [for (final k in (j['k'] as List? ?? const [])) '$k'],
        remote: '${j['r'] ?? ''}',
        syncedAt: (j['at'] as num?)?.toInt() ?? 0,
        cover: '${j['cv'] ?? ''}',
      );
}

String fmtDur(Duration d) {
  final m = d.inMinutes;
  final s = d.inSeconds % 60;
  return '$m:${s.toString().padLeft(2, '0')}';
}
