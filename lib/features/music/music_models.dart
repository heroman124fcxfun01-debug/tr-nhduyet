import 'dart:io';

import 'package:flutter/material.dart';

/// Một nguồn nhạc: nhãn, màu và biểu tượng hiện trên từng bài.
class MusicSrc {
  const MusicSrc(this.id, this.name, this.color, this.icon);
  final String id;
  final String name;
  final Color color;
  final IconData icon;
}

const List<MusicSrc> kMusicSrcs = [
  MusicSrc('local', 'Trong máy', Color(0xFF5B8DEF), Icons.folder_rounded),
  MusicSrc('youtube', 'YouTube', Color(0xFFFF2D2D), Icons.smart_display_rounded),
  MusicSrc('url', 'Link', Color(0xFF7A7A85), Icons.link_rounded),
  MusicSrc('ytmusic', 'YouTube Music', Color(0xFFFF0033), Icons.library_music_rounded),
  MusicSrc('spotify', 'Spotify', Color(0xFF1DB954), Icons.graphic_eq_rounded),
  MusicSrc('zing', 'Zing MP3', Color(0xFF8D22C3), Icons.album_rounded),
  MusicSrc('soundcloud', 'SoundCloud', Color(0xFFFF5500), Icons.cloud_rounded),
  MusicSrc('deezer', 'Deezer', Color(0xFFA238FF), Icons.equalizer_rounded),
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
  }) : addedAt = addedAt ?? DateTime.now().millisecondsSinceEpoch;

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

  /// Chỉ bài có nguồn tải hợp lệ mới có nút tải: YouTube, link âm thanh trực tiếp.
  /// Spotify, Zing, SoundCloud, Deezer chỉ giữ thông tin (có bảo vệ bản quyền), không tải.
  bool get canDownload => !hasFile && (isYoutube || source == 'url');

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
  }) : keys = keys ?? [];

  final String id;
  String name;
  final String source;
  final List<String> keys;
  final String remote;
  int syncedAt;

  bool get mine => source == 'mine';

  Map<String, dynamic> toJson() => {
        'id': id,
        'n': name,
        's': source,
        'k': keys,
        'r': remote,
        'at': syncedAt,
      };

  factory MusicPlaylist.fromJson(Map<String, dynamic> j) => MusicPlaylist(
        id: '${j['id']}',
        name: '${j['n'] ?? ''}',
        source: '${j['s'] ?? 'mine'}',
        keys: [for (final k in (j['k'] as List? ?? const [])) '$k'],
        remote: '${j['r'] ?? ''}',
        syncedAt: (j['at'] as num?)?.toInt() ?? 0,
      );
}

String fmtDur(Duration d) {
  final m = d.inMinutes;
  final s = d.inSeconds % 60;
  return '$m:${s.toString().padLeft(2, '0')}';
}
