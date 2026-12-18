import 'dart:async';

import 'package:http/http.dart' as http;

import 'macro_models.dart';
import 'macro_store.dart';

/// Quét thử từng nguồn đã cài bằng cách dùng thật:
/// danh sách phim -> danh sách tập -> link phát của tập đầu.
class MacroHealth {
  MacroHealth(this.store);

  final MacroStore store;

  static const _agent =
      'Mozilla/5.0 (Linux; Android 14) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/126.0 Mobile Safari/537.36';

  /// Kiểm tra máy còn mạng, để mất mạng không làm mọi nguồn bị đánh dấu đỏ.
  Future<bool> online() async {
    try {
      await http
          .head(Uri.parse('https://www.google.com/generate_204'))
          .timeout(const Duration(seconds: 10));
      return true;
    } catch (_) {
      return false;
    }
  }

  /// Trả về null nếu nguồn dùng được, ngược lại là lý do lỗi.
  Future<String?> check(MacroInfo ext, bool Function() stop) async {
    final List<MovieItem> items;
    try {
      items = await _sample(ext);
    } catch (e) {
      return await _siteProblem(ext) ?? 'Không tải được danh sách: $e';
    }
    if (items.isEmpty) {
      return await _siteProblem(ext) ?? 'Không tải được phim nào';
    }

    // Phim đầu có thể là quảng cáo hoặc bị khóa nên thử thêm phim nữa.
    Object? failure;
    for (final item in items.take(2)) {
      if (stop()) return null;
      try {
        final episodes = await store.toc(ext, item, refresh: true);
        if (episodes.isEmpty) throw const MacroError('Không lấy được danh sách tập');
        await store.stream(ext, episodes.first);
        return null;
      } catch (e) {
        failure = e;
      }
    }
    return 'Không lấy được link phát: $failure';
  }

  Future<List<MovieItem>> _sample(MacroInfo ext) async {
    Object? failure;
    for (final key in const ['home', 'genre']) {
      if (ext.scripts[key] == null) continue;
      try {
        for (final tab in (await store.tabs(ext, key)).take(2)) {
          final page = await store.list(ext, tab, '');
          if (page.items.isNotEmpty) return page.items;
        }
      } catch (e) {
        failure = e;
      }
    }
    if (ext.scripts['search'] != null) {
      final page = await store.search(ext, 'a', '');
      if (page.items.isNotEmpty) return page.items;
    }
    if (failure != null) throw failure;
    return const [];
  }

  /// Lỗi ở chính trang web của nguồn (HTTP, mất kết nối), nếu có.
  Future<String?> _siteProblem(MacroInfo ext) async {
    final site = ext.site;
    if (site.startsWith('http://')) {
      return 'Trang dùng http:// (không bảo mật)';
    }
    if (!isSafePublicUrl(site)) return 'Địa chỉ nguồn không hợp lệ';
    try {
      final res = await http
          .get(Uri.parse(site), headers: {'User-Agent': _agent})
          .timeout(const Duration(seconds: 20));
      return res.statusCode >= 400 ? 'Trang nguồn lỗi: HTTP ${res.statusCode}' : null;
    } on TimeoutException {
      return 'Trang nguồn lỗi: quá 20 giây không phản hồi';
    } catch (_) {
      return 'Trang nguồn lỗi: không kết nối được';
    }
  }
}
