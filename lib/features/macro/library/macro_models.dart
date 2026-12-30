import 'dart:io';

/// Lỗi có thông báo tiếng Việt, hiện thẳng cho người dùng.
class MacroError implements Exception {
  const MacroError(this.message);
  final String message;
  @override
  String toString() => message;
}

/// Các loại nguồn mà app nhận: chỉ nguồn phim/video.
const kMovieTypes = {'movie', 'video'};

/// Tên nhóm gom các phim mất link hoặc có nguồn hết dùng được.
const kExpiredSource = 'Nguồn hết hạn';

/// Nhiều kho không đánh dấu 18+, nên lọc thêm theo tên và địa chỉ nguồn.
final adultHint = RegExp(
    r'hentai|porn|xxx|nsfw|18\+|\bsex|phim sex|jav\b|erotic',
    caseSensitive: false);

String hashName(String s) {
  var h = 0x811c9dc5;
  for (final c in s.codeUnits) {
    h = ((h ^ c) * 0x01000193) & 0xffffffff;
  }
  return h.toRadixString(16);
}

/// Nối link tương đối với `host` mà tiện ích trả về.
String joinUrl(String link, String host) {
  if (link.isEmpty || link.startsWith('http://') || link.startsWith('https://')) {
    return link;
  }
  if (link.startsWith('//')) return 'https:$link';
  if (host.isEmpty) return link;
  final base = host.endsWith('/') ? host.substring(0, host.length - 1) : host;
  return '$base${link.startsWith('/') ? '' : '/'}$link';
}

/// Chỉ cho truy cập địa chỉ công khai http/https (không localhost, mạng nội bộ).
bool isSafePublicUrl(String url) {
  final u = Uri.tryParse(url);
  if (u == null || (u.scheme != 'http' && u.scheme != 'https')) return false;
  final h = u.host.toLowerCase();
  if (h.isEmpty ||
      h == 'localhost' ||
      h.endsWith('.local') ||
      h.endsWith('.internal')) {
    return false;
  }
  final ip = InternetAddress.tryParse(h);
  if (ip != null) {
    if (ip.isLoopback || ip.isLinkLocal || ip.isMulticast) return false;
    if (ip.type == InternetAddressType.IPv4) {
      final p = ip.address.split('.').map(int.tryParse).toList();
      if (p.length != 4 || p.contains(null)) return false;
      final a = p[0]!, b = p[1]!;
      if (a == 0 || a == 10 || (a == 172 && b >= 16 && b <= 31)) return false;
      if (a == 192 && b == 168) return false;
    }
  }
  return true;
}

/// Một kho nguồn: [key] không chứa "_" vì mã nguồn ghép dạng key_thưmục.
typedef MacroRepo = ({String key, String name, String url});

/// Đổi thứ người dùng dán (link GitHub, link plugin.json, "chủ/kho") thành
/// địa chỉ plugin.json dạng raw. Trả về null nếu không nhận ra.
String? repoJsonUrl(String input) {
  var t = input.trim();
  if (t.isEmpty || t.contains(RegExp(r'\s'))) return null;
  if (RegExp(r'^[\w.\-]+/[\w.\-]+$').hasMatch(t)) t = 'https://github.com/$t';
  final uri = Uri.tryParse(t);
  if (uri == null || !uri.hasScheme || !uri.host.contains('.')) return null;
  if (uri.scheme != 'https' && uri.scheme != 'http') return null;
  final host = uri.host.toLowerCase();
  final seg = [for (final x in uri.pathSegments) if (x.isNotEmpty) x];
  if (host == 'raw.githubusercontent.com') {
    // chủ/kho/nhánh[/thư mục...][/plugin.json]
    if (seg.length < 3) return null;
    if (seg.last.toLowerCase().endsWith('.json')) {
      return 'https://$host/${seg.join('/')}';
    }
    return 'https://$host/${seg.join('/')}/plugin.json';
  }
  if (host == 'github.com' || host == 'www.github.com') {
    if (seg.length < 2) return null;
    final owner = seg[0];
    final repo = seg[1].replaceAll(RegExp(r'\.git$'), '');
    var branch = 'HEAD';
    var rest = <String>[];
    if (seg.length >= 4 && (seg[2] == 'tree' || seg[2] == 'blob')) {
      branch = seg[3];
      rest = seg.sublist(4);
    }
    if (rest.isNotEmpty && rest.last.toLowerCase().endsWith('.json')) {
      return 'https://raw.githubusercontent.com/$owner/$repo/$branch/${rest.join('/')}';
    }
    return 'https://raw.githubusercontent.com/$owner/$repo/$branch/${[
      ...rest,
      'plugin.json'
    ].join('/')}';
  }
  // Địa chỉ khác: phải trỏ thẳng tới một tệp .json.
  return seg.isNotEmpty && seg.last.toLowerCase().endsWith('.json') ? t : null;
}

/// Một nguồn phim (macro), trong kho hoặc đã cài.
class MacroInfo {
  MacroInfo({
    required this.id,
    required this.name,
    required this.author,
    required this.version,
    required this.source,
    required this.icon,
    required this.type,
    required this.locale,
    required this.nsfw,
    required this.zipUrl,
    this.scripts = const {},
    this.config = const {},
    Map<String, String>? userConfig,
  }) : userConfig = userConfig ?? {};

  final String id;
  final String name;
  final String author;
  final int version;
  final String source;
  final String icon;
  final String type;
  final String locale;
  final bool nsfw;
  final String zipUrl;
  final Map<String, dynamic> scripts;
  final Map<String, dynamic> config;
  final Map<String, String> userConfig;

  /// Số trang gửi yêu cầu cùng lúc (người dùng chỉnh trong bảng thông tin).
  int get threads =>
      (int.tryParse(userConfig['_threads'] ?? '') ?? 5).clamp(1, 10).toInt();

  /// Giãn cách giữa hai yêu cầu, tính bằng mili giây.
  int get delayMs => (int.tryParse(userConfig['_delay'] ?? '') ??
          int.tryParse('${config['delay'] ?? ''}') ??
          300)
      .clamp(0, 5000)
      .toInt();

  /// Trang chính của nguồn: người dùng có thể đổi bằng cấu hình DOMAIN.
  String get site {
    final custom = userConfig['DOMAIN'] ?? '';
    return custom.isNotEmpty ? custom : source;
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'author': author,
        'version': version,
        'source': source,
        'icon': icon,
        'type': type,
        'locale': locale,
        'nsfw': nsfw,
        'zipUrl': zipUrl,
        'scripts': scripts,
        'config': config,
        'userConfig': userConfig,
      };

  factory MacroInfo.fromJson(Map<String, dynamic> j) => MacroInfo(
        id: '${j['id']}',
        name: '${j['name']}',
        author: '${j['author'] ?? ''}',
        version: int.tryParse('${j['version']}') ?? 0,
        source: '${j['source'] ?? ''}',
        icon: '${j['icon'] ?? ''}',
        type: '${j['type'] ?? 'movie'}',
        locale: '${j['locale'] ?? ''}',
        nsfw: j['nsfw'] == true,
        zipUrl: '${j['zipUrl'] ?? ''}',
        scripts: Map<String, dynamic>.from(j['scripts'] as Map? ?? {}),
        config: Map<String, dynamic>.from(j['config'] as Map? ?? {}),
        userConfig: Map<String, String>.from(j['userConfig'] as Map? ?? {}),
      );
}

/// Các mục phân loại người dùng tự tích cho phim.
const List<String> kFilmTags = ['Anime', 'Hoạt hình', 'Âu Mỹ', 'Trung Quốc', 'Hàn Quốc', 'Khác'];

/// Một phim; cũng là mục trong "Tủ phim" cùng tiến độ xem.
class MovieItem {
  MovieItem({
    required this.extId,
    required this.url,
    required this.title,
    this.cover = '',
    this.info = '',
    this.description = '',
    this.favorite = false,
    this.watching = false,
    this.episodeIndex = 0,
    this.episodeCount = 0,
    this.positionMs = 0,
    this.durationMs = 0,
    this.addedAt = 0,
    this.openedAt = 0,
    this.linkLost = false,
    this.customTitle = '',
    this.coverStyle = -1,
    this.resumeUrl = '',
    this.pageTitle = '',
    this.genre = '',
    this.coverLock = false,
    this.mergedInto = '',
    this.mainMacro = '',
    this.mainWeb = '',
    List<String>? merged,
    List<String>? tags,
    List<int>? done,
  })  : merged = merged ?? [],
        tags = tags ?? [],
        done = done ?? [];

  final String extId;
  final String url;
  String title;

  /// Tên do người dùng tự sửa; có giá trị thì không bị ghi đè khi tải lại chi tiết.
  String customTitle;

  /// Kiểu bìa riêng của phim này; -1 là theo kiểu bìa chung.
  int coverStyle;

  /// Bìa lưu từ trình duyệt web: link đang xem dở (tự cập nhật khi sang tập khác).
  String resumeUrl;

  /// Bìa web: tiêu đề trang lúc xem gần nhất, để nhận ra cùng một phim khi sang tập khác.
  String pageTitle;

  /// Thể loại do người dùng chọn (tiên hiệp, anime...); rỗng là chưa chọn.
  String genre;

  /// Ảnh bìa do người dùng nhập từ máy: không bị trang ghi đè khi tải lại chi tiết.
  bool coverLock;

  /// Gộp nguồn: bìa chính giữ danh sách [merged] (khóa các bìa đã gộp vào); bìa đã gộp có [mergedInto] là khóa bìa chính và không hiện riêng.
  String mergedInto;
  final List<String> merged;

  /// Khóa của bìa dùng làm link chính khi mở bằng Macro / bằng Web (rỗng: tự chọn).
  String mainMacro;
  String mainWeb;
  bool get isWeb => extId == 'web';
  String cover;

  /// Dòng thông tin ngắn: năm, chất lượng, tình trạng tập...
  String info;
  String description;
  bool favorite;
  final List<String> tags;

  /// Đã bấm xem: phim nằm trong tủ kể cả khi chưa yêu thích.
  bool watching;

  /// Tập đang xem dở (tính từ 0), tổng số tập đã biết, vị trí trong tập đó.
  int episodeIndex;
  int episodeCount;
  int positionMs;
  int durationMs;
  int addedAt;
  int openedAt;

  /// Lần mở gần nhất không đọc được trang phim (link mất, bị chặn...).
  bool linkLost;

  /// Các tập đã xem xong (tính từ 0).
  final List<int> done;

  String get key => '$extId|$url';

  bool get inShelf => favorite || watching || tags.isNotEmpty;

  /// Thuộc mục [t]: đã tích, hoặc trùng với thể loại đã chọn khi sửa bìa.
  bool hasTag(String t) => tags.contains(t) || genre == t;

  /// Tập cuối đã xem xong thì coi như xem hết.
  bool get finished =>
      episodeCount > 0 && done.length >= episodeCount && done.isNotEmpty;

  /// Tiến độ theo tập: đang ở tập 4/5 thì 0.8 (thanh gần đầy).
  double get epProgress {
    // Bìa web không có danh sách tập: thanh theo phút đang xem.
    if (isWeb) return progress;
    if (episodeCount <= 0) return 0;
    if (finished) return 1;
    if (!watching && done.isEmpty) return 0;
    return ((episodeIndex + 1) / episodeCount).clamp(0.0, 1.0).toDouble();
  }

  /// Phim đã xem tới đâu (0 đến 100), để lọc trong thư viện: phim bộ tính theo tập đang xem
  /// (đang ở tập 40/80 là 50), phim lẻ và bìa web tính theo phút.
  int reachedPercent({required bool completed}) {
    if (completed) return 100;
    final v = !isWeb && episodeCount > 1 ? epProgress : progress;
    return (v * 100).round();
  }

  /// Tiến độ cả phim, 0 đến 1.
  double get progress {
    // Bìa web không biết tổng số tập: thanh theo phút đang xem của tập này.
    if (isWeb) return durationMs > 0 ? (positionMs / durationMs).clamp(0.0, 1.0).toDouble() : 0;
    if (episodeCount <= 0) return 0;
    final part = durationMs > 0 ? (positionMs / durationMs).clamp(0.0, 1.0) : 0.0;
    final whole = done.length + (done.contains(episodeIndex) ? 0 : part);
    return (whole / episodeCount).clamp(0.0, 1.0).toDouble();
  }

  Map<String, dynamic> toJson() => {
        'extId': extId,
        'url': url,
        'title': title,
        'cover': cover,
        'info': info,
        'favorite': favorite,
        'tags': tags,
        'watching': watching,
        'episodeIndex': episodeIndex,
        'episodeCount': episodeCount,
        'positionMs': positionMs,
        'durationMs': durationMs,
        'addedAt': addedAt,
        'openedAt': openedAt,
        'linkLost': linkLost,
        'customTitle': customTitle,
        'coverStyle': coverStyle,
        'resumeUrl': resumeUrl,
        'pageTitle': pageTitle,
        'genre': genre,
        'coverLock': coverLock,
        'mergedInto': mergedInto,
        'merged': merged,
        'mainMacro': mainMacro,
        'mainWeb': mainWeb,
        'done': done,
      };

  factory MovieItem.fromJson(Map<String, dynamic> j) => MovieItem(
        extId: '${j['extId']}',
        url: '${j['url']}',
        title: '${j['title']}',
        cover: '${j['cover'] ?? ''}',
        info: '${j['info'] ?? ''}',
        favorite: j['favorite'] == true,
        tags: [for (final t in (j['tags'] as List? ?? const [])) '$t'],
        watching: j['watching'] == true,
        episodeIndex: int.tryParse('${j['episodeIndex']}') ?? 0,
        episodeCount: int.tryParse('${j['episodeCount']}') ?? 0,
        positionMs: int.tryParse('${j['positionMs']}') ?? 0,
        durationMs: int.tryParse('${j['durationMs']}') ?? 0,
        addedAt: int.tryParse('${j['addedAt']}') ?? 0,
        openedAt: int.tryParse('${j['openedAt']}') ?? 0,
        linkLost: j['linkLost'] == true,
        customTitle: '${j['customTitle'] ?? ''}',
        coverStyle: (j['coverStyle'] as num?)?.toInt() ?? -1,
        resumeUrl: '${j['resumeUrl'] ?? ''}',
        pageTitle: '${j['pageTitle'] ?? ''}',
        genre: '${j['genre'] ?? ''}',
        coverLock: j['coverLock'] == true,
        mergedInto: '${j['mergedInto'] ?? ''}',
        mainMacro: '${j['mainMacro'] ?? ''}',
        mainWeb: '${j['mainWeb'] ?? ''}',
        merged: [for (final v in j['merged'] as List? ?? const []) '$v'],
        done: [
          for (final v in j['done'] as List? ?? const [])
            if (int.tryParse('$v') != null) int.parse('$v')
        ],
      );
}

/// Một mục danh mục do script home/genre trả về.
class MacroTab {
  const MacroTab(this.title, this.input, this.script);
  final String title;
  final String input;
  final String script;
}

class Episode {
  const Episode(this.title, this.url);
  final String title;
  final String url;
}

/// Một đường phát (chất lượng) của một tập.
class StreamSource {
  const StreamSource(this.label, this.url);
  final String label;
  final String url;
}

/// Cách phát một đường link.
enum StreamKind { hls, file, embed }

StreamKind streamKindOf(String url, [String hint = '']) {
  final h = hint.toLowerCase();
  if (h == 'embed' || h == 'iframe' || h == 'webview' || h == 'official') {
    return StreamKind.embed;
  }
  if (h == 'hls' || h == 'm3u8') return StreamKind.hls;
  if (h == 'mp4' || h == 'file' || h == 'video') return StreamKind.file;
  final path = (Uri.tryParse(url)?.path ?? url).toLowerCase();
  if (path.endsWith('.m3u8') || url.toLowerCase().contains('.m3u8')) {
    return StreamKind.hls;
  }
  const files = ['.mp4', '.webm', '.mkv', '.mov', '.m4v', '.3gp'];
  if (files.any(path.endsWith)) return StreamKind.file;
  return StreamKind.embed;
}

/// Kết quả script "chap" của một tập phim.
class StreamInfo {
  const StreamInfo({
    required this.sources,
    this.headers = const {},
    this.hint = '',
  });

  final List<StreamSource> sources;
  final Map<String, String> headers;

  /// Gợi ý loại phát do script khai báo (hls, mp4, embed).
  final String hint;
}
