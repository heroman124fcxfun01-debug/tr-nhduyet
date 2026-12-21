/// Một video lấy từ YouTube để hiện trong danh sách.
class KVideo {
  const KVideo({
    required this.id,
    required this.title,
    required this.author,
    required this.dur,
    required this.views,
    required this.pub,
    required this.live,
  });

  final String id;
  final String title;
  final String author;

  /// Thời lượng dạng chữ như YouTube ghi ("4:05", "1:02:10"); rỗng nếu không rõ.
  final String dur;
  final String views;
  final String pub;
  final bool live;

  String get thumb => 'https://i.ytimg.com/vi/$id/mqdefault.jpg';

  /// Thời lượng tính bằng giây, 0 nếu không rõ.
  int get seconds {
    final p = dur.split(':');
    if (p.length < 2 || p.length > 3) return 0;
    var s = 0;
    for (final x in p) {
      final n = int.tryParse(x.trim());
      if (n == null) return 0;
      s = s * 60 + n;
    }
    return s;
  }

  factory KVideo.fromMap(Map<dynamic, dynamic> m) => KVideo(
        id: '${m['id']}',
        title: '${m['title'] ?? ''}',
        author: '${m['author'] ?? ''}',
        dur: '${m['dur'] ?? ''}',
        views: '${m['views'] ?? ''}',
        pub: '${m['pub'] ?? ''}',
        live: m['live'] == true,
      );
}

/// Một trang kết quả và mã để lấy trang kế tiếp (rỗng nếu hết).
class KPage {
  const KPage(this.items, this.next);
  final List<KVideo> items;
  final String next;
}

/// Một dòng lời bài hát có mốc thời gian.
class LyricLine {
  const LyricLine(this.ms, this.text);
  final int ms;
  final String text;
}

/// Một bản lời tìm được ở lrclib.net.
class LyricsCand {
  const LyricsCand({
    required this.id,
    required this.title,
    required this.artist,
    required this.duration,
    required this.synced,
    required this.plain,
  });

  final int id;
  final String title;
  final String artist;
  final int duration;

  /// Lời có mốc thời gian (định dạng LRC) hoặc null.
  final String? synced;

  /// Lời không có mốc thời gian hoặc null.
  final String? plain;

  bool get hasSynced => synced != null && synced!.trim().isNotEmpty;
}
