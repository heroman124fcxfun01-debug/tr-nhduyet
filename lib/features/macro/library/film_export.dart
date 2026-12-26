import 'macro_models.dart';
import 'macro_store.dart';

/// Danh sách tất cả phim trong tủ: mỗi phim một hàng "tên - tập đang xem đến", phim yêu thích
/// ghi thêm chữ "yêu thích". Phim gộp nhiều nguồn chỉ tính một hàng.
List<String> filmLines(Map<String, MovieItem> shelf) {
  final rows = <(String, String)>[];
  for (final main in shelf.values) {
    if (main.mergedInto.isNotEmpty) continue;
    final group = [main, for (final k in main.merged) if (shelf[k] != null) shelf[k]!];
    if (!group.any((i) => i.inShelf)) continue;
    final mark = group.any((i) => i.favorite) ? ' - yêu thích' : '';
    // Tiến độ lấy theo nguồn được mở gần nhất trong những nguồn đã xem.
    MovieItem? seen;
    for (final i in group) {
      if (!i.watching && i.done.isEmpty) continue;
      if (seen == null || i.openedAt > seen.openedAt) seen = i;
    }
    final name = (main.customTitle.isNotEmpty ? main.customTitle : main.title)
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim();
    final String progress;
    if (seen == null) {
      progress = main.isWeb ? 'lưu từ web' : 'chưa xem';
    } else if (seen.episodeCount <= 0) {
      progress = seen.isWeb ? 'lưu từ web' : 'tập ${seen.episodeIndex + 1}';
    } else {
      progress = 'tập ${seen.episodeIndex + 1}/${seen.episodeCount}${seen.finished ? ' (xem hết)' : ''}';
    }
    rows.add((name, '$progress$mark'));
  }
  rows.sort((a, b) => MacroStore.titleKey(a.$1).compareTo(MacroStore.titleKey(b.$1)));
  return [for (var i = 0; i < rows.length; i++) '${i + 1}. ${rows[i].$1} - ${rows[i].$2}'];
}
