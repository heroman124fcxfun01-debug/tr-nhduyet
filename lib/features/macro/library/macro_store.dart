import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;

import 'package:archive/archive_io.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:html/parser.dart' as html_parser;
import 'package:http/http.dart' as http;
import 'package:path_provider/path_provider.dart';

import '../../../core/film_key.dart';
import '../../../core/text_utils.dart';
import 'macro_health.dart';
import '../../../core/widgets/cover_art.dart';
import 'macro_models.dart';
import 'page_loader.dart';

/// Đổi HTML (mô tả phim) thành chữ thường, giữ xuống dòng giữa các đoạn.
String plainText(String html) {
  if (html.isEmpty) return '';
  final marked = html
      .replaceAll(RegExp(r'<br\s*/?>', caseSensitive: false), '\n')
      .replaceAll(RegExp(r'</(p|div|h[1-6]|li)>', caseSensitive: false), '\n');
  final text = html_parser.parseFragment(marked).text ?? '';
  return [
    for (final line in text.split('\n'))
      if (line.trim().isNotEmpty) line.trim(),
  ].join('\n');
}

/// Kho nguồn, nguồn đã cài, tủ phim và tiến độ xem. Dữ liệu lưu trong máy.
///
/// Nguồn là tiện ích kiểu VBook (plugin.json + script .js), chạy bằng
/// `ExtRuntime.kt` qua kênh `cubix/ext`.
class MacroStore extends ChangeNotifier {
  MacroStore._();
  static final MacroStore instance = MacroStore._();

  // [KOTLIN-IOS-1] Gọi mã Kotlin trong ExtRuntime.kt.
  static const _channel = MethodChannel('cubix/ext');

  static const _agent =
      'Mozilla/5.0 (Linux; Android 14) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/126.0 Mobile Safari/537.36';

  final List<MacroInfo> installed = [];

  /// Các kho người dùng đã thêm (không có kho nào sẵn).
  final List<MacroRepo> repos = [];
  final Map<String, List<MacroInfo>> repoItems = {};
  final Map<String, MovieItem> shelf = {};
  bool showAdult = false;

  /// Cách xem Tủ phim: 0 danh sách, 1 bìa vuốt ngang, 2 lưới bìa.
  int viewMode = 0;

  /// Số cột của kiểu lưới (2 đến 5).
  int gridCols = 3;

  /// Nguồn trang: 0 = danh sách, 1 = lưới bìa; [mineCols] là số cột của lưới.
  int mineView = 0;
  int mineCols = 3;

  /// Nguồn được ghim lên đầu.
  final Set<String> pinned = {};

  /// Nguồn quét thấy lỗi: id -> lý do.
  final Map<String, String> broken = {};
  bool checking = false;
  bool _stopCheck = false;
  int checkDone = 0;
  int checkTotal = 0;
  String checkName = '';

  final Map<String, List<Episode>> _tocCache = {};
  Future<void>? _loading;
  String? _runtime;

  Future<Directory> _root() async {
    final docs = await getApplicationDocumentsDirectory();
    final dir = Directory('${docs.path}/macro');
    await dir.create(recursive: true);
    return dir;
  }

  Future<void> load() => _loading ??= _load();

  Future<void> _load() async {
    final root = await _root();
    await for (final entry in root.list()) {
      if (entry is! Directory) continue;
      final meta = File('${entry.path}/meta.json');
      if (!await meta.exists()) continue;
      try {
        final json = jsonDecode(await meta.readAsString()) as Map<String, dynamic>;
        // Biểu tượng của nguồn tự nhập nằm ngay trong thư mục của nó.
        final icon = File('${entry.path}/icon.png');
        if ('${json['id']}'.startsWith('local_') && await icon.exists()) {
          json['icon'] = icon.path;
        }
        installed.add(MacroInfo.fromJson(json));
      } catch (_) {}
    }
    _sortInstalled();
    final file = File('${root.path}/shelf.json');
    if (await file.exists()) {
      try {
        final j = jsonDecode(await file.readAsString()) as Map<String, dynamic>;
        showAdult = j['showAdult'] == true;
        viewMode = j['uiV'] == null ? 2 : ((j['viewMode'] as num?)?.toInt() ?? 0).clamp(0, 2);
        gridCols = j['uiV'] == null ? 2 : ((j['gridCols'] as num?)?.toInt() ?? 3).clamp(2, 5);
        mineView = ((j['mineView'] as num?)?.toInt() ?? 0).clamp(0, 1);
        mineCols = ((j['mineCols'] as num?)?.toInt() ?? 3).clamp(2, 5);
        pinned.addAll([for (final id in j['pinned'] as List? ?? []) '$id']);
        broken.addAll(Map<String, String>.from(j['broken'] as Map? ?? const {}));
        webSources.addAll([
          for (final s in j['webSources'] as List? ?? const [])
            if (s is Map)
              {'name': '${s['name']}', 'url': '${s['url']}', if (s['cover'] != null) 'cover': '${s['cover']}'}
        ]);
        for (final raw in j['items'] as List? ?? const []) {
          final item = MovieItem.fromJson(raw as Map<String, dynamic>);
          shelf[item.key] = item;
        }
      } catch (_) {}
    }
    await _loadRepos(root);
    notifyListeners();
  }

  void _sortInstalled() => installed
      .sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));

  // --------------------------------------------------------------- kho

  Future<void> _loadRepos(Directory root) async {
    final file = File('${root.path}/repos.json');
    if (!await file.exists()) return;
    try {
      for (final raw in jsonDecode(await file.readAsString()) as List) {
        final m = raw as Map<String, dynamic>;
        repos.add((key: '${m['key']}', name: '${m['name']}', url: '${m['url']}'));
      }
    } catch (_) {
      repos.clear();
    }
  }

  Future<void> _saveRepos() async {
    final root = await _root();
    await File('${root.path}/repos.json').writeAsString(jsonEncode([
      for (final r in repos) {'key': r.key, 'name': r.name, 'url': r.url}
    ]));
  }

  Future<Uint8List> _download(String url,
      {String referer = '', int limit = 12 * 1024 * 1024}) async {
    if (!isSafePublicUrl(url)) throw const MacroError('Địa chỉ không hợp lệ.');
    final http.Response res;
    try {
      res = await http.get(Uri.parse(url), headers: {
        'User-Agent': _agent,
        if (referer.isNotEmpty) 'Referer': referer,
      }).timeout(const Duration(seconds: 30));
    } on TimeoutException {
      throw const MacroError('Quá 30 giây không phản hồi.');
    } catch (_) {
      throw const MacroError('Không kết nối được. Kiểm tra mạng.');
    }
    if (res.statusCode != 200) {
      throw MacroError('Máy chủ trả mã ${res.statusCode}.');
    }
    if (res.bodyBytes.length > limit) throw const MacroError('Tệp quá lớn.');
    return res.bodyBytes;
  }

  /// Thêm kho từ link người dùng dán. Tải thử để chắc đó là danh sách nguồn.
  Future<MacroRepo> addRepo(String input, {String name = ''}) async {
    final url = repoJsonUrl(input);
    if (url == null) {
      throw const MacroError(
          'Link chưa đúng. Dán link GitHub của kho hoặc link tệp plugin.json.');
    }
    if (repos.any((r) => r.url.toLowerCase() == url.toLowerCase())) {
      throw const MacroError('Kho này đã có rồi.');
    }
    try {
      final j = jsonDecode(utf8.decode(await _download(url)))
          as Map<String, dynamic>;
      if (j['data'] is! List) throw const FormatException();
    } on MacroError {
      rethrow;
    } catch (_) {
      throw const MacroError('Link này không phải danh sách nguồn (plugin.json).');
    }
    final uri = Uri.parse(url);
    final seg = uri.pathSegments;
    var label = name.trim();
    if (label.isEmpty) {
      label = uri.host == 'raw.githubusercontent.com' && seg.length >= 2
          ? '${seg[0]}/${seg[1]}'
          : uri.host;
    }
    final repo = (
      key: 'u${DateTime.now().millisecondsSinceEpoch.toRadixString(36)}',
      name: label,
      url: url,
    );
    repos.add(repo);
    await _saveRepos();
    notifyListeners();
    return repo;
  }

  /// Xóa kho: danh sách của kho biến mất khỏi màn hình. Nguồn đã cài vẫn giữ.
  Future<void> removeRepo(String key) async {
    repos.removeWhere((r) => r.key == key);
    repoItems.remove(key);
    await _saveRepos();
    notifyListeners();
  }

  Future<void> loadRepo(String key, {bool force = false}) async {
    if (!force && repoItems.containsKey(key)) return;
    final repo = repos.firstWhere((r) => r.key == key);
    final j = jsonDecode(utf8.decode(await _download(repo.url)))
        as Map<String, dynamic>;
    final list = <MacroInfo>[];
    for (final raw in j['data'] as List) {
      final m = raw as Map<String, dynamic>;
      if (!kMovieTypes.contains('${m['type']}')) continue;
      final path = '${m['path']}';
      final segments = Uri.tryParse(path)?.pathSegments ?? const <String>[];
      if (segments.length < 2) continue;
      final folder = segments[segments.length - 2]
          .replaceAll(RegExp(r'[^A-Za-z0-9_\-]'), '_');
      list.add(MacroInfo.fromJson({
        ...m,
        'id': '${key}_$folder',
        'nsfw': m['tag'] == 'nsfw' ||
            m['nsfw'] == true ||
            adultHint.hasMatch(
                '${m['name']} ${m['source']} ${m['description'] ?? ''}'),
        'zipUrl': path,
        'scripts': null,
        'config': null,
        'userConfig': null,
      }));
    }
    list.sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));
    repoItems[key] = list;
    notifyListeners();
  }

  // ----------------------------------------------------------- cài nguồn

  /// Mở gói nguồn (.zip): plugin.json, src/*.js và icon.png. Nhận cả gói nén
  /// nguyên thư mục.
  ({Map<String, dynamic> manifest, Map<String, List<int>> scripts, List<int>? icon})
      _unpack(Uint8List bytes, {String? folder}) {
    final entries = [
      for (final f in ZipDecoder().decodeBytes(bytes).files)
        if (f.isFile &&
            f.size <= 2 * 1024 * 1024 &&
            !f.name.startsWith('__MACOSX'))
          f,
    ];
    String? prefix = folder;
    if (prefix == null) {
      for (final f in entries) {
        if (f.name != 'plugin.json' && !f.name.endsWith('/plugin.json')) continue;
        final fo = f.name.substring(0, f.name.length - 'plugin.json'.length);
        if (prefix == null || fo.length < prefix.length) prefix = fo;
      }
    }
    if (prefix == null) throw const MacroError('Gói nguồn thiếu plugin.json.');

    Map<String, dynamic>? manifest;
    final scripts = <String, List<int>>{};
    List<int>? icon;
    for (final f in entries) {
      if (f.name == '${prefix}plugin.json') {
        manifest = jsonDecode(utf8.decode(f.content as List<int>))
            as Map<String, dynamic>;
      } else if (f.name.startsWith('${prefix}src/') && f.name.endsWith('.js')) {
        scripts[f.name.split('/').last] = f.content as List<int>;
      } else if (f.name == '${prefix}icon.png') {
        icon = f.content as List<int>;
      }
    }
    return (manifest: manifest!, scripts: scripts, icon: icon);
  }

  Map<String, dynamic> _metadata(Map<String, dynamic> manifest) {
    final meta = manifest['metadata'] as Map<String, dynamic>? ?? {};
    // Không giải mã gói được tác giả khóa riêng cho app của họ.
    if (meta['encrypt'] == true) {
      throw const MacroError('Nguồn này bị mã hóa, chỉ chạy trên app gốc của nó.');
    }
    return meta;
  }

  Future<void> install(MacroInfo info) async {
    final package = _unpack(await _download(info.zipUrl));
    final meta = _metadata(package.manifest);
    final full = MacroInfo.fromJson({
      ...info.toJson(),
      'version': meta['version'] ?? info.version,
      'nsfw': info.nsfw || meta['nsfw'] == true,
      'scripts': package.manifest['script'],
      'config': package.manifest['config'],
      'userConfig': byId(info.id)?.userConfig ?? <String, String>{},
    });
    await _save(full, package.scripts);
  }

  /// Nhập gói .zip có thể chứa nhiều nguồn (mỗi nguồn một thư mục có plugin.json).
  /// Trả về tên các nguồn đã nhập và lỗi của nguồn nào hỏng (nếu có).
  Future<({List<MacroInfo> ok, List<String> errors})> importLocalAll(
      Uint8List bytes) async {
    final folders = <String>[];
    for (final f in ZipDecoder().decodeBytes(bytes).files) {
      if (!f.isFile || f.name.startsWith('__MACOSX')) continue;
      if (f.name != 'plugin.json' && !f.name.endsWith('/plugin.json')) continue;
      folders.add(f.name.substring(0, f.name.length - 'plugin.json'.length));
    }
    if (folders.isEmpty) throw const MacroError('Gói nguồn thiếu plugin.json.');
    final ok = <MacroInfo>[];
    final errors = <String>[];
    for (final fo in folders) {
      try {
        ok.add(await importLocal(bytes, folder: fo));
      } catch (e) {
        errors.add(fo.isEmpty ? '$e' : '${fo.replaceAll('/', '')}: $e');
      }
    }
    return (ok: ok, errors: errors);
  }

  /// Cài nguồn do người dùng tự làm từ tệp .zip trong máy.
  Future<MacroInfo> importLocal(Uint8List bytes, {String? folder}) async {
    final package = _unpack(bytes, folder: folder);
    final meta = _metadata(package.manifest);
    final name = '${meta['name'] ?? ''}'.trim();
    final source = '${meta['source'] ?? ''}'.trim();
    if (name.isEmpty || source.isEmpty) {
      throw const MacroError('plugin.json thiếu "name" hoặc "source".');
    }
    final type = '${meta['type'] ?? 'movie'}';
    if (!kMovieTypes.contains(type)) {
      throw MacroError('App này chỉ nhận nguồn phim ("movie" hoặc "video"), '
          'không nhận loại "$type".');
    }
    final script = package.manifest['script'];
    // Điều kiện này được ghi ở nút chấm than (macro_info_dialog.dart).
    if (script is! Map ||
        script['detail'] == null ||
        script['toc'] == null ||
        script['chap'] == null) {
      throw const MacroError('plugin.json thiếu script "detail", "toc" hoặc "chap".');
    }
    if (script['home'] == null &&
        script['genre'] == null &&
        script['search'] == null) {
      throw const MacroError('plugin.json cần "home", "genre" hoặc "search".');
    }
    for (final file in script.values) {
      if (!package.scripts.containsKey('$file'.split('/').last)) {
        throw MacroError('Gói thiếu tệp src/$file');
      }
    }
    // Nhập lại cùng tên và nguồn thì ghi đè bản cũ, giữ cài đặt.
    final id = 'local_${hashName('$name|$source')}';
    final info = MacroInfo.fromJson({
      ...meta,
      'id': id,
      'name': name,
      'source': source,
      'type': type,
      'icon': '',
      'nsfw': meta['nsfw'] == true || adultHint.hasMatch('$name $source'),
      'zipUrl': '',
      'scripts': script,
      'config': package.manifest['config'],
      'userConfig': byId(id)?.userConfig ?? <String, String>{},
    });
    return _save(info, package.scripts, icon: package.icon);
  }

  Future<MacroInfo> _save(MacroInfo info, Map<String, List<int>> scripts,
      {List<int>? icon}) async {
    final dir = Directory('${(await _root()).path}/${info.id}');
    if (await dir.exists()) await dir.delete(recursive: true);
    await Directory('${dir.path}/src').create(recursive: true);
    for (final e in scripts.entries) {
      await File('${dir.path}/src/${e.key}').writeAsBytes(e.value);
    }
    var saved = info;
    if (icon != null) {
      final file = File('${dir.path}/icon.png');
      await file.writeAsBytes(icon);
      saved = MacroInfo.fromJson({...info.toJson(), 'icon': file.path});
    }
    await File('${dir.path}/meta.json').writeAsString(jsonEncode(saved.toJson()));
    installed
      ..removeWhere((e) => e.id == saved.id)
      ..add(saved);
    _sortInstalled();
    await _clearBroken(saved.id);
    return saved;
  }

  Future<void> saveConfig(MacroInfo ext) async {
    final dir = '${(await _root()).path}/${ext.id}';
    await File('$dir/meta.json').writeAsString(jsonEncode(ext.toJson()));
    await _clearBroken(ext.id);
  }

  /// Đổi ảnh bìa một nguồn (nằm trong cấu hình nên cập nhật nguồn vẫn giữ).
  Future<void> setCover(MacroInfo ext, String cover) async {
    dropCoverImage(ext.userConfig['_cover'] ?? '');
    if (cover.isEmpty) {
      ext.userConfig.remove('_cover');
    } else {
      ext.userConfig['_cover'] = cover;
    }
    final dir = '${(await _root()).path}/${ext.id}';
    await File('$dir/meta.json').writeAsString(jsonEncode(ext.toJson()));
    notifyListeners();
  }

  Future<void> uninstall(MacroInfo ext) async {
    dropCoverImage(ext.userConfig['_cover'] ?? '');
    final dir = Directory('${(await _root()).path}/${ext.id}');
    if (await dir.exists()) await dir.delete(recursive: true);
    installed.removeWhere((e) => e.id == ext.id);
    await _clearBroken(ext.id);
  }

  Future<void> _clearBroken(String id) async {
    if (broken.remove(id) != null) {
      await saveShelf();
    } else {
      notifyListeners();
    }
  }

  MacroInfo? byId(String id) {
    for (final e in installed) {
      if (e.id == id) return e;
    }
    return null;
  }

  /// Nguồn đã cài, mục ghim đứng trước.
  List<MacroInfo> get ordered => [
        ...installed.where((e) => pinned.contains(e.id)),
        ...installed.where((e) => !pinned.contains(e.id)),
      ];

  Future<void> togglePin(String id) async {
    if (!pinned.remove(id)) pinned.add(id);
    notifyListeners();
    await saveShelf();
  }

  // -------------------------------------------------------- tủ phim, tiến độ

  Future<void> saveShelf() async {
    final root = await _root();
    await File('${root.path}/shelf.json').writeAsString(jsonEncode({
      'showAdult': showAdult,
      'viewMode': viewMode,
      'uiV': 2,
      'gridCols': gridCols,
      'mineView': mineView,
      'mineCols': mineCols,
      'pinned': pinned.toList(),
      'webSources': webSources,
      'broken': broken,
      'items': [
        for (final i in shelf.values)
          if (i.inShelf) i.toJson(),
      ],
    }));
    notifyListeners();
  }

  /// Dữ liệu Tủ phim để sao lưu.
  List<Map<String, dynamic>> exportItems() =>
      [for (final i in shelf.values) if (i.inShelf) i.toJson()];

  /// Khôi phục Tủ phim: thêm các bìa chưa có (bìa đã có thì giữ nguyên). Trả về số bìa thêm.
  Future<int> importItems(List<dynamic> list) async {
    var n = 0;
    for (final raw in list) {
      try {
        final item = MovieItem.fromJson(raw as Map<String, dynamic>);
        if (!shelf.containsKey(item.key)) {
          shelf[item.key] = item;
          n++;
        }
      } catch (_) {}
    }
    if (n > 0) await saveShelf();
    return n;
  }

  int get shelfCount => shelf.values.where((i) => i.inShelf).length;

  /// Nguồn của phim. Nếu mã nguồn cũ không còn (đổi kho, cài lại), tìm nguồn
  /// cùng tên thư mục ở kho khác; chỉ nhận khi chỉ có đúng một nguồn như vậy.
  MacroInfo? extOf(MovieItem i) {
    final direct = byId(i.extId);
    if (direct != null) return direct;
    final cut = i.extId.indexOf('_');
    if (cut <= 0 || i.extId.startsWith('local_')) return null;
    final tail = i.extId.substring(cut);
    MacroInfo? found;
    for (final e in installed) {
      final c = e.id.indexOf('_');
      if (c <= 0 || e.id.startsWith('local_') || e.id.substring(c) != tail) {
        continue;
      }
      if (found != null) return null;
      found = e;
    }
    return found;
  }

  /// Nguồn đã gỡ, đang bị đánh dấu lỗi, hoặc lần mở gần nhất bị mất link.
  bool isExpired(MovieItem i) {
    if (i.isWeb) return false;
    final ext = extOf(i);
    return ext == null || broken.containsKey(ext.id) || i.linkLost;
  }

  /// Ghi nhận mở phim được hay mất link. Mất mạng thì không tính là mất link.
  Future<void> markLink(MovieItem item, {required bool lost}) async {
    if (!shelf.containsKey(item.key) || item.linkLost == lost) return;
    if (lost && !await MacroHealth(this).online()) return;
    item.linkLost = lost;
    await saveShelf();
  }

  /// Đặt kiểu bìa riêng cho một phim (-1 = theo kiểu chung).
  Future<void> setCoverStyle(MovieItem item, int style) async {
    item.coverStyle = style;
    await saveShelf();
    notifyListeners();
  }

  /// Referer để tải ảnh bìa: nguồn macro, hoặc chính trang web đã lưu.
  String refererOf(MovieItem i) => i.isWeb ? i.url : (extOf(i)?.source ?? '');

  /// Lưu một trang phim đang xem trên tab Web vào tủ. [key] có sẵn (đã lưu trước)
  /// thì chỉ cập nhật link/ảnh/tên, không tạo bìa mới.
  Future<MovieItem> saveWebLink(
      {required String url,
      required String title,
      required String cover,
      String? key}) async {
    MovieItem? item = key == null ? null : shelf[key];
    if (item == null) {
      item = MovieItem(
        extId: 'web',
        url: url,
        title: title.isEmpty ? (Uri.tryParse(url)?.host ?? url) : title,
        cover: cover,
        favorite: true,
        addedAt: DateTime.now().millisecondsSinceEpoch,
        openedAt: DateTime.now().millisecondsSinceEpoch,
      );
      shelf[item.key] = item;
    } else if (item.customTitle.isEmpty && title.isNotEmpty) {
      item.title = title;
    }
    if (cover.isNotEmpty) item.cover = cover;
    item.resumeUrl = url;
    item.favorite = true;
    await saveShelf();
    notifyListeners();
    return item;
  }

  // ------------------------------------------- trang nguồn tự thêm, tiến độ web

  /// Trang web người dùng tự thêm làm nguồn tìm phim: {name, url}.
  final List<Map<String, String>> webSources = [];

  /// Thêm nguồn; trả false nếu link này đã có.
  Future<bool> addWebSource(String name, String url) async {
    await load();
    if (webSources.any((s) => s['url'] == url)) return false;
    webSources.add({'name': name.trim().isEmpty ? siteOf(url) : name.trim(), 'url': url});
    await saveShelf();
    return true;
  }

  Future<void> renameWebSource(String url, String name) async {
    for (final s in webSources) {
      if (s['url'] == url && name.trim().isNotEmpty) s['name'] = name.trim();
    }
    await saveShelf();
  }

  /// Đổi ảnh bìa một trang nguồn; '' là về mặc định.
  Future<void> setWebCover(String url, String cover) async {
    for (final s in webSources) {
      if (s['url'] != url || (s['cover'] ?? '') == cover) continue;
      dropCoverImage(s['cover'] ?? '');
      if (cover.isEmpty) {
        s.remove('cover');
      } else {
        s['cover'] = cover;
      }
    }
    notifyListeners();
    await saveShelf();
  }

  Future<void> removeWebSource(String url) async {
    for (final s in webSources) {
      if (s['url'] == url) dropCoverImage(s['cover'] ?? '');
    }
    webSources.removeWhere((s) => s['url'] == url);
    notifyListeners();
    await saveShelf();
  }

  /// Bìa web của đúng phim đang mở: ưu tiên bìa [preferKey] mà tab đang gắn.
  MovieItem? webFilm(String title, String url, {String? preferKey}) {
    bool ok(MovieItem i) =>
        i.isWeb &&
        sameFilm(
            titleA: i.pageTitle.isNotEmpty ? i.pageTitle : i.title,
            urlA: i.resumeUrl.isNotEmpty ? i.resumeUrl : i.url,
            titleB: title,
            urlB: url);
    final preferred = preferKey == null ? null : shelf[preferKey];
    if (preferred != null && ok(preferred)) return preferred;
    for (final i in shelf.values) {
      if (i.inShelf && ok(i)) return i;
    }
    return null;
  }

  /// Ghi tập và phút đang xem trên tab Web.
  Future<void> saveWebProgress(MovieItem item,
      {required String url,
      required String pageTitle,
      required int positionMs,
      required int durationMs}) async {
    final ep = episodeOf(pageTitle, url);
    item
      ..resumeUrl = url
      ..pageTitle = pageTitle
      ..info = ep == null ? '' : 'Tập $ep'
      ..positionMs = positionMs
      ..durationMs = durationMs
      ..watching = true
      ..openedAt = DateTime.now().millisecondsSinceEpoch;
    if (item.addedAt == 0) item.addedAt = item.openedAt;
    shelf[item.key] = item;
    await saveShelf();
  }

  /// Tab đang mở từ bìa web sang tập/trang khác: lưu link mới theo.
  Future<void> updateWebResume(String key, String url) async {
    final item = shelf[key];
    if (item == null || !item.isWeb || item.resumeUrl == url) return;
    item.resumeUrl = url;
    await saveShelf();
  }

  /// Sửa tên phim hiển thị. Để trống thì bỏ tên tự đặt (tên gốc trở lại khi tải lại chi tiết).
  Future<void> renameItem(MovieItem item, String name) async {
    final n = name.trim();
    item.customTitle = n;
    if (n.isNotEmpty) item.title = n;
    if (shelf.containsKey(item.key)) await saveShelf();
    notifyListeners();
  }

  Future<void> toggleFavorite(MovieItem item) async {
    item.favorite = !item.favorite;
    if (item.favorite) {
      shelf[item.key] = item;
      if (item.addedAt == 0) item.addedAt = DateTime.now().millisecondsSinceEpoch;
    } else if (!item.inShelf) {
      shelf.remove(item.key);
    }
    await saveShelf();
  }

  /// Ghi lại các mục đã tích trong bảng phân loại. Bỏ hết và chưa xem thì phim ra khỏi tủ.
  Future<void> setMarks(MovieItem item, {required bool favorite, required Iterable<String> tags}) async {
    item.favorite = favorite;
    item.tags
      ..clear()
      ..addAll(tags);
    if (item.inShelf) {
      shelf[item.key] = item;
      if (item.addedAt == 0) item.addedAt = DateTime.now().millisecondsSinceEpoch;
    } else {
      shelf.remove(item.key);
    }
    await saveShelf();
  }

  /// Khóa so sánh tên phim: bỏ dấu, bỏ phần trong ngoặc và các chữ thừa như
  /// "thuyết minh", "vietsub", rồi chỉ giữ chữ và số.
  static String titleKey(String title) {
    var s = foldVietnamese(title);
    s = s.replaceAll(RegExp(r'\(.*?\)|\[.*?\]'), ' ');
    s = s.replaceAll(RegExp(r'thuyet minh|vietsub|long tieng|full hd|4k'), ' ');
    return s.replaceAll(RegExp(r'[^a-z0-9]+'), '');
  }

  /// Các phim trong tủ trùng tên với [item] nhưng ở nguồn khác.
  List<MovieItem> twinsOf(MovieItem item) {
    final k = titleKey(item.title);
    if (k.length < 2) return const [];
    return [
      for (final i in shelf.values)
        if (i.inShelf && i.mergedInto.isEmpty && i.key != item.key && titleKey(i.title) == k) i
    ];
  }

  /// Tên gốc của bộ phim, bỏ đuôi "phần 2", "movie", "OVA", ngoặc... để tìm các phần khác.
  static String baseTitle(String title) {
    var s = title.replaceAll(RegExp(r'\(.*?\)|\[.*?\]'), ' ').replaceAll(RegExp(r'\s+'), ' ').trim();
    final lead = RegExp(r'^(phim )?(dien anh|the movie|movie|ova)\b[ :\-–]*').firstMatch(foldVietnamese(s));
    if (lead != null && foldVietnamese(s).length == s.length) s = s.substring(lead.end).trim();
    final folded = foldVietnamese(s);
    if (folded.length != s.length) return s;
    final cut = RegExp(r':| [-–—|] |\b(phan|season|mua|ss|tap) ?\d+\b|\b(the )?movie\b|\bova\b|\b(ban )?dien anh\b|'
        r'\bngoai truyen\b|\bdac biet\b|\bthuyet minh\b|\bvietsub\b|\blong tieng\b|\bfull hd\b|\b4k\b');
    for (final m in cut.allMatches(folded)) {
      final head = s.substring(0, m.start).trim();
      if (head.length >= 4) {
        s = head;
        break;
      }
    }
    // "Tiên Nghịch 2" → "Tiên Nghịch"; tên một chữ thì giữ nguyên.
    final num = RegExp(r' (\d{1,2}|II|III|IV)$').firstMatch(s);
    if (num != null && s.substring(0, num.start).contains(' ')) s = s.substring(0, num.start);
    return s;
  }

  static final _movieMark = RegExp(r'\b(movie|ova|dien anh)\b');

  /// Tên có chữ Movie / OVA / điện ảnh.
  static bool isMovieTitle(String title) => _movieMark.hasMatch(foldVietnamese(title));

  final Map<String, List<MovieItem>> _relatedCache = {};

  /// Các phần khác của cùng bộ (movie, OVA, phần mới...) tìm theo tên ngay trong nguồn đó.
  /// Movie xếp trước. Nguồn không có tìm kiếm thì trả về danh sách rỗng.
  Future<List<MovieItem>> related(MacroInfo ext, MovieItem item, {bool Function()? stale}) async {
    if (ext.scripts['search'] == null) return const [];
    final base = baseTitle(item.title);
    final k = titleKey(base);
    if (k.length < 4) return const [];
    final found = _relatedCache['${ext.id}|$k'] ??= _page(
            ext, await _run(ext, _script(ext, 'search'), [base, ''], stale: stale, low: true))
        .items;
    final same = [for (final i in found) if (i.url != item.url && titleKey(i.title).contains(k)) i];
    bool movie(MovieItem i) => isMovieTitle(i.title);
    return [...same.where(movie), ...same.where((i) => !movie(i))].take(20).toList();
  }

  /// Bỏ phim khỏi tủ, xóa luôn tiến độ.
  // ------------------------------------------------------------ sửa thông tin, gộp nguồn

  /// Sửa tên, thể loại (và ảnh bìa riêng nếu [cover] có đường dẫn ảnh từ máy). [clearCover] bỏ ảnh riêng.
  Future<void> editInfo(MovieItem item,
      {required String title, required String genre, String? cover, bool clearCover = false}) async {
    final n = title.trim();
    item.customTitle = n;
    if (n.isNotEmpty) item.title = n;
    item.genre = genre;
    if (cover != null && cover.isNotEmpty) {
      item.cover = cover;
      item.coverLock = true;
    } else if (clearCover) {
      item.coverLock = false;
    }
    if (shelf.containsKey(item.key)) await saveShelf();
    notifyListeners();
  }

  /// Các bìa của một nhóm gộp (bìa chính đứng đầu). Bìa không gộp thì chỉ có chính nó.
  List<MovieItem> membersOf(MovieItem primary) => [
        primary,
        for (final k in primary.merged)
          if (shelf[k] != null) shelf[k]!,
      ];

  /// Gộp [others] vào [primary]. Các bìa kia ẩn khỏi tủ nhưng giữ tiến độ riêng.
  Future<void> mergeInto(MovieItem primary, List<MovieItem> others,
      {String? title, String? cover, String mainMacro = '', String mainWeb = ''}) async {
    for (final o in others) {
      if (o.key == primary.key) continue;
      // Bìa chính khác đang giữ nhóm riêng thì kéo cả nhóm đó sang.
      for (final k in List.of(o.merged)) {
        final m = shelf[k];
        if (m != null && !primary.merged.contains(k)) {
          m.mergedInto = primary.key;
          primary.merged.add(k);
        }
      }
      o.merged.clear();
      o.mergedInto = primary.key;
      if (!primary.merged.contains(o.key)) primary.merged.add(o.key);
    }
    if (title != null && title.trim().isNotEmpty) {
      primary.customTitle = title.trim();
      primary.title = title.trim();
    }
    if (cover != null && cover.isNotEmpty) {
      primary.cover = cover;
      primary.coverLock = true;
    }
    primary.mainMacro = mainMacro;
    primary.mainWeb = mainWeb;
    await saveShelf();
  }

  /// Đặt link chính cho nhóm.
  Future<void> setMains(MovieItem primary, {String? macro, String? web}) async {
    if (macro != null) primary.mainMacro = macro;
    if (web != null) primary.mainWeb = web;
    await saveShelf();
  }

  /// Tách một bìa ra khỏi nhóm: nó hiện lại riêng trong tủ.
  Future<void> unmerge(MovieItem primary, String memberKey) async {
    primary.merged.remove(memberKey);
    final m = shelf[memberKey];
    if (m != null) m.mergedInto = '';
    if (primary.mainMacro == memberKey) primary.mainMacro = '';
    if (primary.mainWeb == memberKey) primary.mainWeb = '';
    await saveShelf();
  }

  /// Gỡ [item] khỏi mọi quan hệ gộp (khi bị xóa khỏi tủ).
  void _detach(MovieItem item) {
    for (final k in List.of(item.merged)) {
      final m = shelf[k];
      if (m != null) m.mergedInto = '';
    }
    item.merged.clear();
    final p = shelf[item.mergedInto];
    if (p != null) {
      p.merged.remove(item.key);
      if (p.mainMacro == item.key) p.mainMacro = '';
      if (p.mainWeb == item.key) p.mainWeb = '';
    }
    item.mergedInto = '';
    item.mainMacro = '';
    item.mainWeb = '';
  }

  Future<void> removeFromShelf(MovieItem item) async {
    _detach(item);
    item
      ..favorite = false
      ..watching = false
      ..positionMs = 0
      ..durationMs = 0
      ..episodeIndex = 0
      ..done.clear()
      ..tags.clear();
    shelf.remove(item.key);
    await saveShelf();
  }

  /// Bắt đầu xem một tập: phim vào tủ, nhớ tập đang xem.
  void beginEpisode(MovieItem item, int episode, int total) {
    final now = DateTime.now().millisecondsSinceEpoch;
    if (item.episodeIndex != episode) {
      item
        ..positionMs = 0
        ..durationMs = 0;
    }
    item
      ..watching = true
      ..episodeIndex = episode
      ..episodeCount = total
      ..openedAt = now;
    if (item.addedAt == 0) item.addedAt = now;
    shelf[item.key] = item;
  }

  /// Ghi vị trí đang xem. [finished] đánh dấu cả tập đã xem xong.
  Future<void> saveProgress(
    MovieItem item, {
    required int episode,
    required int total,
    required int positionMs,
    required int durationMs,
    bool finished = false,
  }) async {
    beginEpisode(item, episode, total);
    item
      ..positionMs = positionMs
      ..durationMs = durationMs;
    final nearEnd = durationMs > 0 && positionMs >= durationMs * 0.92;
    if ((finished || nearEnd) && !item.done.contains(episode)) {
      item.done.add(episode);
    }
    await saveShelf();
  }

  // -------------------------------------------------------------- quét lỗi

  /// Quét lần lượt mọi nguồn đã cài. Trả về false nếu mất mạng giữa chừng.
  Future<bool> checkSources() async {
    if (checking) return true;
    checking = true;
    _stopCheck = false;
    checkDone = 0;
    checkName = '';
    final list = ordered;
    checkTotal = list.length;
    notifyListeners();
    final health = MacroHealth(this);
    try {
      if (!await health.online()) return false;
      for (final ext in list) {
        if (_stopCheck) break;
        if (byId(ext.id) == null) continue;
        checkName = ext.name;
        notifyListeners();
        final problem = await health.check(ext, () => _stopCheck);
        if (_stopCheck) break;
        if (problem == null) {
          broken.remove(ext.id);
        } else {
          if (!await health.online()) return false;
          broken[ext.id] = problem;
        }
        checkDone++;
        await saveShelf();
      }
      return true;
    } finally {
      checking = false;
      notifyListeners();
    }
  }

  void stopCheck() {
    _stopCheck = true;
    notifyListeners();
  }

  bool get checkStopping => checking && _stopCheck;

  // ------------------------------------------------------------- chạy script

  Future<String> _source(String dir, String name, Set<String> seen) async {
    final safe = name.split('/').last;
    if (!seen.add(safe)) return '';
    final file = File('$dir/src/$safe');
    if (!await file.exists()) throw MacroError('Nguồn thiếu tệp $safe');
    var code = await file.readAsString();
    final load = RegExp(r'''^[ \t]*load\(\s*['"]([^'"]+)['"]\s*\)\s*;?''',
        multiLine: true);
    for (var m = load.firstMatch(code); m != null; m = load.firstMatch(code)) {
      final inner = await _source(dir, m.group(1)!, seen);
      code = code.replaceRange(m.start, m.end, inner);
    }
    return code;
  }

  /// [stale] trả về true khi người dùng đã chuyển sang chỗ khác: yêu cầu đang
  /// xếp hàng sẽ được bỏ qua thay vì chạy rồi mới tới lượt yêu cầu mới.
  Future<Map<String, dynamic>> _run(MacroInfo ext, String script, List<String> args,
      {bool Function()? stale, bool low = false}) {
    final c = Completer<Map<String, dynamic>>();
    final body = () async {
      if (stale?.call() == true) throw const MacroError('Đã bỏ qua.');
      final dir = '${(await _root()).path}/${ext.id}';
      final code = await _source(dir, script, {});
      final config = <String, String>{
        for (final e in ext.config.entries)
          if (e.value is Map)
            e.key:
                '${ext.userConfig[e.key] ?? (e.value as Map)['default'] ?? ''}',
      };
      _runtime ??= await rootBundle.loadString('assets/ext_runtime.js');
      Future<Map<String, dynamic>> once(List<String> args) async {
        final String? raw;
        try {
          raw = await _channel.invokeMethod<String>('run', {
            'extId': ext.id,
            'source': config['DOMAIN']?.isNotEmpty == true
                ? config['DOMAIN']
                : ext.source,
            'runtime': _runtime,
            'script':
                '__run(${jsonEncode(code)},${jsonEncode(args)},${jsonEncode(config)})',
          });
        } on PlatformException catch (e) {
          throw MacroError(e.message ?? 'Nguồn chạy lỗi.');
        }
        return jsonDecode(raw ?? '{}') as Map<String, dynamic>;
      }

      var result = await once(args);
      // Nguồn cần trang đã dựng xong: tải bằng WebView ẩn rồi chạy lại kèm HTML.
      if (result['code'] == 2) {
        final page = await loadRendered(
            '${result['data']}', '${result['data2'] ?? 'a'}');
        if (stale?.call() == true) throw const MacroError('Đã bỏ qua.');
        result = await once([...args, page]);
      }
      if (result['code'] != 0) {
        throw MacroError('${result['data'] ?? 'Nguồn báo lỗi.'}');
      }
      return result;
    };
    // Việc người dùng vừa bấm chen lên trước các việc chạy ngầm (tải trước, thông tin phim).
    final job = (low: low, body: body, done: c);
    if (low) {
      _jobs.add(job);
    } else {
      final at = _jobs.indexWhere((j) => j.low);
      if (at < 0) {
        _jobs.add(job);
      } else {
        _jobs.insert(at, job);
      }
    }
    _pump();
    return c.future;
  }

  final List<({bool low, Future<Map<String, dynamic>> Function() body, Completer<Map<String, dynamic>> done})>
      _jobs = [];
  bool _pumping = false;

  Future<void> _pump() async {
    if (_pumping) return;
    _pumping = true;
    while (_jobs.isNotEmpty) {
      final j = _jobs.removeAt(0);
      try {
        j.done.complete(await j.body());
      } catch (e, st) {
        j.done.completeError(e, st);
      }
    }
    _pumping = false;
  }

  /// Gửi trước yêu cầu cho các trang sắp dùng: tối đa [MacroInfo.threads]
  /// trang cùng lúc, cách nhau [MacroInfo.delayMs]. Khi nguồn chạy tới trang đó
  /// thì dùng luôn phản hồi đã có.
  Future<void> prefetch(MacroInfo ext, List<String> urls,
      {bool Function()? stop}) async {
    if (ext.threads < 2) return;
    final running = <Future<void>>{};
    for (final url in urls) {
      while (running.length >= ext.threads) {
        await Future.any(running);
      }
      if (stop?.call() == true) break;
      late final Future<void> task;
      task = _channel
          .invokeMethod<void>('prefetch', {'url': url, 'source': ext.site})
          // Tải trước hỏng thì thôi, lúc chạy nguồn sẽ tải lại.
          .catchError((Object _) {})
          .whenComplete(() => running.remove(task));
      running.add(task);
      await Future<void>.delayed(Duration(milliseconds: ext.delayMs));
    }
    await Future.wait(running.toList());
  }

  String _script(MacroInfo ext, String key) {
    final name = ext.scripts[key];
    if (name == null) throw MacroError('Nguồn không có chức năng "$key".');
    return '$name';
  }

  Future<List<MacroTab>> tabs(MacroInfo ext, String key) async {
    final r = await _run(ext, _script(ext, key), const []);
    return [
      if (r['data'] is List)
        for (final t in (r['data'] as List).whereType<Map>())
          MacroTab('${t['title']}', '${t['input']}', '${t['script']}'),
    ];
  }

  ({List<MovieItem> items, String next}) _page(
      MacroInfo ext, Map<String, dynamic> r) {
    final items = <MovieItem>[];
    for (final m in (r['data'] as List? ?? []).whereType<Map>()) {
      final host = '${m['host'] ?? ext.source}';
      final url = joinUrl('${m['link'] ?? ''}', host);
      if (url.isEmpty) continue;
      items.add(shelf['${ext.id}|$url'] ??
          MovieItem(
            extId: ext.id,
            url: url,
            title: '${m['name'] ?? ''}'.trim(),
            cover: joinUrl('${m['cover'] ?? ''}', host),
            info: '${m['description'] ?? ''}'.trim(),
          ));
    }
    return (items: items, next: '${r['data2'] ?? ''}');
  }

  Future<({List<MovieItem> items, String next})> list(
      MacroInfo ext, MacroTab tab, String page,
      {bool Function()? stale}) async {
    final r = await _run(ext, tab.script, [tab.input, page], stale: stale);
    return _page(ext, r);
  }

  Future<({List<MovieItem> items, String next})> search(
          MacroInfo ext, String key, String page,
          {bool Function()? stale}) async =>
      _page(ext,
          await _run(ext, _script(ext, 'search'), [key, page], stale: stale));

  /// Lấy thông tin chi tiết của phim và điền vào [item].
  Future<void> detail(MacroInfo ext, MovieItem item,
      {bool Function()? stale}) async {
    final r = await _run(ext, _script(ext, 'detail'), [item.url], stale: stale, low: true);
    final d = r['data'] as Map<String, dynamic>? ?? {};
    final host = '${d['host'] ?? ext.source}';
    String pick(String key, String old) {
      final v = '${d[key] ?? ''}'.trim();
      return v.isEmpty ? old : v;
    }

    if (item.customTitle.isEmpty) item.title = pick('name', item.title);
    if (!item.coverLock) item.cover = joinUrl(pick('cover', item.cover), host);
    final extra = plainText('${d['detail'] ?? d['author'] ?? ''}');
    if (extra.isNotEmpty) item.info = extra.replaceAll('\n', ' · ');
    item.description = plainText('${d['description'] ?? ''}');
  }

  /// Danh sách tập. Mục lục nhiều trang thì gửi trước từng đợt cho nhanh.
  Future<List<Episode>> toc(MacroInfo ext, MovieItem item,
      {void Function(int page, int pages, int found)? onPage,
      bool Function()? stop,
      bool refresh = false}) async {
    final cached = _tocCache[item.key];
    if (!refresh && cached != null && cached.isNotEmpty) return cached;
    if (!refresh) {
      final disk = await _tocFromDisk(item);
      if (disk != null) {
        _tocCache[item.key] = disk;
        return disk;
      }
    }
    var pages = [item.url];
    if (ext.scripts['page'] != null) {
      final r = await _run(ext, _script(ext, 'page'), [item.url]);
      pages = [for (final p in r['data'] as List? ?? []) '$p'];
    }
    final out = <Episode>[];
    final seen = <String>{};
    var cut = false;
    for (var i = 0; i < pages.length; i++) {
      if (stop?.call() == true) {
        cut = true;
        break;
      }
      if (ext.threads > 1 && i > 0 && (i - 1) % ext.threads == 0) {
        await prefetch(
            ext, pages.sublist(i, math.min(pages.length, i + ext.threads)),
            stop: stop);
      }
      final r = await _run(ext, _script(ext, 'toc'), [pages[i]]);
      for (final m in (r['data'] as List? ?? []).whereType<Map>()) {
        final url = joinUrl('${m['url'] ?? ''}', '${m['host'] ?? ext.source}');
        if (url.isNotEmpty && seen.add(url)) {
          out.add(Episode('${m['name'] ?? ''}'.trim(), url));
        }
      }
      onPage?.call(i + 1, pages.length, out.length);
    }
    if (!cut && out.isNotEmpty) {
      _tocCache[item.key] = out;
      _tocToDisk(item, out);
    }
    return out;
  }

  Future<File> _tocFile(MovieItem item) async {
    final dir = Directory('${(await _root()).path}/toc_cache');
    await dir.create(recursive: true);
    final name = base64Url.encode(utf8.encode(item.key)).replaceAll('=', '');
    return File('${dir.path}/${name.length > 120 ? name.substring(0, 120) : name}.json');
  }

  /// Danh sách tập lưu ở máy 6 giờ: mở lại phim không phải chạy lại nguồn.
  Future<List<Episode>?> _tocFromDisk(MovieItem item) async {
    try {
      final f = await _tocFile(item);
      if (!await f.exists()) return null;
      if (DateTime.now().difference(await f.lastModified()) > const Duration(hours: 6)) {
        return null;
      }
      final j = jsonDecode(await f.readAsString()) as Map<String, dynamic>;
      if (j['key'] != item.key) return null;
      final out = [
        for (final e in (j['eps'] as List).whereType<List>())
          Episode('${e[0]}', '${e[1]}')
      ];
      return out.isEmpty ? null : out;
    } catch (_) {
      return null;
    }
  }

  void _tocToDisk(MovieItem item, List<Episode> eps) {
    () async {
      try {
        final f = await _tocFile(item);
        await f.writeAsString(jsonEncode({
          'key': item.key,
          'eps': [for (final e in eps) [e.title, e.url]],
        }));
      } catch (_) {}
    }();
  }

  /// Lấy link phát của một tập (script "chap").
  final Map<String, ({DateTime at, StreamInfo info})> _streamCache = {};
  final Map<String, Future<StreamInfo>> _streamBusy = {};

  /// Nhớ link phát 10 phút và gộp các yêu cầu trùng nhau, để mở lại hoặc chuyển tập đã tải trước thì tức thì.
  Future<StreamInfo> stream(MacroInfo ext, Episode episode,
      {bool fresh = false, bool low = false}) {
    final key = '${ext.id}|${episode.url}';
    if (!fresh) {
      final c = _streamCache[key];
      if (c != null && DateTime.now().difference(c.at) < const Duration(minutes: 10)) {
        return Future.value(c.info);
      }
      final busy = _streamBusy[key];
      if (busy != null) return busy;
    }
    final f = () async {
      final r = await _run(ext, _script(ext, 'chap'), [episode.url], low: low);
      final info = parseStream(ext, r['data']);
      if (info.sources.isNotEmpty) {
        _streamCache[key] = (at: DateTime.now(), info: info);
        if (_streamCache.length > 40) _streamCache.remove(_streamCache.keys.first);
      }
      return info;
    }();
    _streamBusy[key] = f;
    f.whenComplete(() => _streamBusy.remove(key)).then((_) {}, onError: (Object _) {});
    return f;
  }

  /// Tải trước link phát của tập (lỗi thì bỏ qua).
  void warmStream(MacroInfo ext, Episode episode) {
    stream(ext, episode, low: true).then((_) {}, onError: (Object _) {});
  }

  /// Hiểu kết quả của script "chap": một link, một danh sách link theo chất
  /// lượng, hoặc một đối tượng {url, headers, type}. HTML có iframe thì lấy
  /// địa chỉ trong iframe.
  StreamInfo parseStream(MacroInfo ext, Object? data) {
    final sources = <StreamSource>[];
    final headers = <String, String>{};
    var hint = '';

    void add(String label, Object? raw) {
      final u = joinUrl('$raw'.trim(), ext.site);
      if (u.startsWith('http://') || u.startsWith('https://')) {
        if (!sources.any((s) => s.url == u)) sources.add(StreamSource(label, u));
      }
    }

    String labelOf(Map m, int i) {
      for (final k in const ['name', 'label', 'quality', 'title']) {
        final v = '${m[k] ?? ''}'.trim();
        if (v.isNotEmpty) return v;
      }
      return 'Đường ${i + 1}';
    }

    late void Function(List) fromList;

    void fromMap(Map m) {
      final hs = m['headers'];
      if (hs is Map) {
        hs.forEach((k, v) => headers['$k'] = '$v');
      }
      final ref = '${m['referer'] ?? m['referrer'] ?? ''}'.trim();
      if (ref.isNotEmpty) headers['Referer'] = ref;
      final t = '${m['type'] ?? m['format'] ?? ''}'.trim();
      if (t.isNotEmpty) hint = t;
      var found = false;
      for (final k in const ['sources', 'links', 'list']) {
        final v = m[k];
        if (v is List) {
          fromList(v);
          found = true;
        }
      }
      if (found) return;
      for (final k in const ['url', 'link', 'src', 'file', 'stream']) {
        final v = '${m[k] ?? ''}'.trim();
        if (v.isNotEmpty) {
          add(labelOf(m, sources.length), v);
          return;
        }
      }
    }

    fromList = (List l) {
      for (var i = 0; i < l.length; i++) {
        final e = l[i];
        if (e is Map) {
          // Mỗi phần tử có link riêng và nhãn riêng.
          final before = sources.length;
          final label = labelOf(e, i);
          for (final k in const ['url', 'link', 'src', 'file', 'stream']) {
            final v = '${e[k] ?? ''}'.trim();
            if (v.isNotEmpty) {
              add(label, v);
              break;
            }
          }
          if (sources.length == before) fromMap(e);
        } else {
          add('Đường ${i + 1}', e);
        }
      }
    };

    Object? d = data;
    if (d is String) {
      final t = d.trim();
      if (t.startsWith('{') || t.startsWith('[')) {
        try {
          d = jsonDecode(t);
        } catch (_) {}
      }
    }
    if (d is String) {
      final t = d.trim();
      if (t.startsWith('<')) {
        final m = RegExp(r'''(?:src|data-src|href)\s*=\s*["']([^"']+)["']''')
            .firstMatch(t);
        if (m != null) {
          add('Mặc định', m.group(1));
          hint = 'embed';
        }
      } else {
        add('Mặc định', t);
      }
    } else if (d is Map) {
      fromMap(d);
    } else if (d is List) {
      fromList(d);
    }
    if (sources.isEmpty) {
      throw const MacroError('Tập này chưa lấy được link phát.');
    }
    return StreamInfo(sources: sources, headers: headers, hint: hint);
  }

  // ------------------------------------------------------------- ảnh bìa

  Directory? _coverDir;

  Future<Directory> _coverRoot() async {
    final cached = _coverDir;
    if (cached != null) return cached;
    final tmp = await getTemporaryDirectory();
    final dir = Directory('${tmp.path}/macro_covers');
    await dir.create(recursive: true);
    unawaited(_trimCovers(dir));
    return _coverDir = dir;
  }

  /// Giữ thư mục ảnh bìa dưới khoảng 120 MB, xóa ảnh cũ nhất trước.
  Future<void> _trimCovers(Directory dir) async {
    try {
      final files = <File>[];
      var total = 0;
      await for (final f in dir.list()) {
        if (f is File) {
          files.add(f);
          total += await f.length();
        }
      }
      if (total < 120 * 1024 * 1024) return;
      files.sort((a, b) => a.lastModifiedSync().compareTo(b.lastModifiedSync()));
      for (final f in files) {
        if (total < 80 * 1024 * 1024) break;
        total -= await f.length();
        await f.delete();
      }
    } catch (_) {}
  }

  /// Ảnh bìa tải một lần rồi giữ trên máy, mở lại không phải tải lại.
  Future<Uint8List> coverBytes(String url, String referer) async {
    final file = File('${(await _coverRoot()).path}/${hashName(url)}.img');
    if (await file.exists()) return file.readAsBytes();
    final bytes = await _download(url, referer: referer, limit: 8 * 1024 * 1024);
    try {
      await file.writeAsBytes(bytes);
    } catch (_) {}
    return bytes;
  }

  Future<void> dropCover(String url) async {
    try {
      final file = File('${(await _coverRoot()).path}/${hashName(url)}.img');
      if (await file.exists()) await file.delete();
    } catch (_) {}
  }
}
