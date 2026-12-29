/// Nhận biết hai trang web có phải cùng một phim (khác tập) không, để lưu tiến độ đúng bìa:
/// xem phim khác trên cùng trang web không được đè mất phim đang xem dở.
library;

import 'text_utils.dart';

final _episode =
    RegExp(r'(?<![a-z0-9])(?:tap|episode|ep)[\s\-_.:#/=]*0*(\d{1,4})(?![a-z0-9])');
final _noise = RegExp(
    r'(?<![a-z0-9])(?:tap (?:cuoi|full)|vietsub|thuyet minh|long tieng|full hd|server ?\d+)(?![a-z0-9])');

/// Đoạn đường dẫn chung chung: cắt phần số tập mà chỉ còn thế này thì không phân biệt được phim.
const _generic = {
  'xem-phim', 'phim-bo', 'phim-le', 'watch', 'video', 'play', 'player', 'embed',
  'movie', 'movies', 'series', //
};

/// Bỏ dấu, kể cả tiêu đề viết dấu rời (NFD).
String _plain(String s) => foldVietnamese(s).replaceAll(RegExp(r'[\u0300-\u036f]'), '');

String _decode(String s) {
  try {
    return Uri.decodeFull(s);
  } catch (_) {
    return s;
  }
}

/// Số tập đọc từ tiêu đề rồi tới link; null nếu không thấy.
int? episodeOf(String title, String url) {
  final m = _episode.firstMatch(_plain(title)) ??
      _episode.firstMatch(_plain(_decode(url.split('#').first)));
  return m == null ? null : int.tryParse(m.group(1)!);
}

/// Tên phim đã bỏ phần "Tập 3", "Vietsub"...
String filmTitleKey(String title) => _plain(title)
    .replaceAll(_noise, ' ')
    .replaceAll(_episode, ' ')
    .replaceAll(RegExp(r'[^a-z0-9]+'), ' ')
    .trim();

final _episodeShown =
    RegExp(r'\b(?:tập|tap|episode|ep)\b[\s.:#\-]*\d{1,4}\b', caseSensitive: false, unicode: true);
final _edges = RegExp(r'^[\s\-–—:|,]+|[\s\-–—:|,]+$');

/// Tên để đặt cho bìa: bỏ tên trang sau dấu "|" và phần số tập. Không bao giờ trả chuỗi rỗng.
String cleanTitle(String title) {
  var t = title.split(' | ').first.trim();
  final m = _episodeShown.firstMatch(t);
  if (m != null) {
    final before = t.substring(0, m.start).replaceAll(_edges, '');
    t = before.length >= 2 ? before : t.substring(m.end).replaceAll(_edges, '');
  }
  return t.isEmpty ? title.trim() : t;
}

/// Phần đường dẫn chung của mọi tập (/phim-a/tap-3 ra /phim-a).
/// Rỗng nếu link không ghi số tập, hoặc phần còn lại quá chung chung.
String seriesPath(String url) {
  final u = Uri.tryParse(url);
  if (u == null) return '';
  final path = _plain(_decode(u.path));
  var prefix = '';
  final m = _episode.firstMatch(path);
  if (m != null) {
    prefix = path.substring(0, m.start);
  } else if (RegExp(r'(?:^|&)(?:tap|ep|episode)=\d').hasMatch(u.query.toLowerCase())) {
    prefix = path;
  }
  prefix = prefix.replaceAll(RegExp(r'[-_./]+$'), '');
  final last = prefix.split('/').last;
  return last.length < 4 || _generic.contains(last) ? '' : prefix;
}

/// Tên miền bỏ "www.".
String siteOf(String url) {
  final h = Uri.tryParse(url)?.host ?? '';
  return h.startsWith('www.') ? h.substring(4) : h;
}

bool sameFilm({
  required String titleA,
  required String urlA,
  required String titleB,
  required String urlB,
}) {
  final site = siteOf(urlA);
  if (site.isEmpty || site != siteOf(urlB)) return false;
  if (urlA.split('#').first == urlB.split('#').first) return true;
  final pa = seriesPath(urlA), pb = seriesPath(urlB);
  if (pa.isNotEmpty && pb.isNotEmpty) return pa == pb;
  // Không so được đường dẫn: cần trùng tên VÀ ít nhất một bên ghi số tập
  // (trang đặt một tiêu đề chung cho mọi phim thì không được gộp bừa).
  final ta = filmTitleKey(titleA);
  return ta.isNotEmpty &&
      ta == filmTitleKey(titleB) &&
      (episodeOf(titleA, urlA) != null || episodeOf(titleB, urlB) != null);
}
