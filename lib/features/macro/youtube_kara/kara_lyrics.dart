import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

import 'kara_models.dart';

/// Lời bài hát từ lrclib.net (kho lời miễn phí, có lời chạy theo thời gian).
class KaraLyrics {
  KaraLyrics._();

  static const _ua = 'Catweb/1.0 (ung dung ca nhan)';

  /// Bỏ phần thừa trong tên video karaoke để tìm lời dễ ra hơn.
  static String clean(String title) {
    var t = title;
    t = t.replaceAll(RegExp(r'[\[\(【（][^\]\)】）]*[\]\)】）]'), ' ');
    t = t.replaceAll(
        RegExp(
            r'\b(karaoke|beat|instrumental|official|lyrics?|mv|m/v|video|hd|4k|full|tone nam|tone nữ|tone nu)\b',
            caseSensitive: false),
        ' ');
    t = t.replaceAll(RegExp(r'(beat gốc|beat chuẩn|phối mới|gốc|chuẩn)', caseSensitive: false), ' ');
    t = t.replaceAll(RegExp(r'[|•·]+'), ' ');
    t = t.replaceAll(RegExp(r'\s+'), ' ').trim();
    return t.isEmpty ? title.trim() : t;
  }

  /// Các cách hỏi từ nhiều đến ít chi tiết.
  static List<String> variants(String title) {
    final c = clean(title);
    final out = <String>[c];
    final parts = c.split(RegExp(r'\s[-–]\s'));
    if (parts.length >= 2) {
      for (final p in parts) {
        final s = p.trim();
        if (s.length >= 2 && !out.contains(s)) out.add(s);
      }
    }
    return out;
  }

  static Future<List<LyricsCand>> search(String q) async {
    final r = await http
        .get(Uri.https('lrclib.net', '/api/search', {'q': q}), headers: {'User-Agent': _ua})
        .timeout(const Duration(seconds: 12));
    if (r.statusCode != 200) throw 'lrclib trả lỗi ${r.statusCode}';
    final j = jsonDecode(utf8.decode(r.bodyBytes));
    if (j is! List) return const [];
    final out = <LyricsCand>[];
    for (final e in j) {
      if (e is! Map) continue;
      final id = e['id'];
      if (id is! int) continue;
      out.add(LyricsCand(
        id: id,
        title: '${e['trackName'] ?? e['name'] ?? ''}',
        artist: '${e['artistName'] ?? ''}',
        duration: (e['duration'] is num) ? (e['duration'] as num).round() : 0,
        synced: e['syncedLyrics'] is String ? e['syncedLyrics'] as String : null,
        plain: e['plainLyrics'] is String ? e['plainLyrics'] as String : null,
      ));
    }
    return out;
  }

  /// Chọn bản hợp nhất: ưu tiên có lời chạy theo thời gian, rồi độ dài gần video.
  static LyricsCand? best(List<LyricsCand> list, int videoSeconds) {
    final ok = list.where((c) => c.hasSynced || (c.plain ?? '').trim().isNotEmpty).toList();
    if (ok.isEmpty) return null;
    ok.sort((a, b) {
      final sa = a.hasSynced ? 0 : 1, sb = b.hasSynced ? 0 : 1;
      if (sa != sb) return sa - sb;
      if (videoSeconds <= 0) return 0;
      return (a.duration - videoSeconds).abs().compareTo((b.duration - videoSeconds).abs());
    });
    return ok.first;
  }

  /// Tự tìm lời cho một video: thử lần lượt các cách hỏi đến khi có kết quả.
  static Future<LyricsCand?> auto(String title, int videoSeconds) async {
    for (final q in variants(title)) {
      final list = await search(q);
      final b = best(list, videoSeconds);
      if (b != null) return b;
    }
    return null;
  }

  /// Đọc lời dạng LRC thành các dòng có mốc thời gian, xếp theo thời gian.
  static List<LyricLine> parse(String lrc) {
    final re = RegExp(r'\[(\d{1,3}):(\d{2})(?:[.:](\d{1,3}))?\]');
    final word = RegExp(r'<\d{1,3}:\d{2}(?:[.:]\d{1,3})?>');
    final out = <LyricLine>[];
    for (final raw in lrc.split('\n')) {
      final ms = re.allMatches(raw).toList();
      if (ms.isEmpty) continue;
      final text = raw.substring(ms.last.end).replaceAll(word, '').trim();
      if (text.isEmpty) continue;
      for (final m in ms) {
        final mm = int.parse(m.group(1)!);
        final ss = int.parse(m.group(2)!);
        final frac = m.group(3) ?? '0';
        final f = frac.length == 1
            ? int.parse(frac) * 100
            : frac.length == 2
                ? int.parse(frac) * 10
                : int.parse(frac.substring(0, 3));
        out.add(LyricLine((mm * 60 + ss) * 1000 + f, text));
      }
    }
    out.sort((a, b) => a.ms.compareTo(b.ms));
    return out;
  }

  // ---- Lưu lời đã chọn cho từng video ----

  static String _key(String videoId) => 'kara_lyr_v1_$videoId';

  static Future<({LyricsCand cand, int offsetMs})?> load(String videoId) async {
    final p = await SharedPreferences.getInstance();
    final s = p.getString(_key(videoId));
    if (s == null) return null;
    try {
      final m = jsonDecode(s) as Map;
      return (
        cand: LyricsCand(
          id: (m['id'] as num?)?.toInt() ?? 0,
          title: '${m['t'] ?? ''}',
          artist: '${m['a'] ?? ''}',
          duration: (m['d'] as num?)?.toInt() ?? 0,
          synced: m['s'] as String?,
          plain: m['p'] as String?,
        ),
        offsetMs: (m['o'] as num?)?.toInt() ?? 0,
      );
    } catch (_) {
      return null;
    }
  }

  static Future<void> save(String videoId, LyricsCand c, int offsetMs) async {
    final p = await SharedPreferences.getInstance();
    await p.setString(
      _key(videoId),
      jsonEncode({
        'id': c.id,
        't': c.title,
        'a': c.artist,
        'd': c.duration,
        's': c.synced,
        'p': c.plain,
        'o': offsetMs,
      }),
    );
  }
}
