import 'package:flutter/material.dart';

import '../../core/widgets/rise_in.dart';
import '../../core/theme/app_colors.dart';
import '../../core/widgets/neo_components.dart';
import '../../core/widgets/neo_controls.dart';
import '../../core/widgets/cat_route.dart';
import '../macro/library/macro_models.dart';
import '../macro/library/macro_store.dart';
import '../macro/library/movie_detail_screen.dart';
import '../macro/macro_mini.dart';
import '../macro/youtube/yt_player.dart';
import 'web_state.dart';

/// Trang bắt đầu của tab mới: lối tắt tới các trang yêu thích.
class StartPage extends StatefulWidget {
  const StartPage({
    super.key,
    required this.onOpen,
    required this.onFocusAddress,
    required this.onSubmit,
  });

  final ValueChanged<String> onOpen;
  final VoidCallback onFocusAddress;

  /// Gõ ngay ô giữa trang rồi Enter: mở địa chỉ hoặc tìm kiếm.
  final ValueChanged<String> onSubmit;

  @override
  State<StartPage> createState() => _StartPageState();
}

class _StartPageState extends State<StartPage> {
  final _c = TextEditingController();

  ValueChanged<String> get onOpen => widget.onOpen;

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  void _openMovie(MovieItem it) {
    if (it.isWeb) {
      it.openedAt = DateTime.now().millisecondsSinceEpoch;
      MacroStore.instance.saveShelf();
      WebState.instance.openFromShelf
          ?.call(it.resumeUrl.isNotEmpty ? it.resumeUrl : it.url, it.key);
      return;
    }
    appNavKey.currentState
        ?.push(cardsRoute<void>((_) => MovieDetailScreen(item: it)));
  }

  MovieItem? _lastMovie() {
    MovieItem? best;
    for (final i in MacroStore.instance.shelf.values) {
      if (!i.inShelf || i.openedAt <= 0) continue;
      if (best == null || i.openedAt > best.openedAt) best = i;
    }
    return best;
  }

  Widget _thumb(String url, double w, double h, IconData fallback) {
    final cs = Theme.of(context).colorScheme;
    Widget ph() => Container(
          width: w,
          height: h,
          color: cs.surfaceContainerHighest,
          child: Icon(fallback, color: cs.onSurfaceVariant),
        );
    if (url.isEmpty) return ClipRRect(borderRadius: BorderRadius.circular(10), child: ph());
    return ClipRRect(
      borderRadius: BorderRadius.circular(10),
      child: Image.network(url,
          width: w,
          height: h,
          fit: BoxFit.cover,
          cacheWidth: 480,
          gaplessPlayback: true,
          errorBuilder: (_, __, ___) => ph()),
    );
  }

  /// Thẻ nổi: tiêu đề mục, hình, tên và nút bấm.
  Widget _card({
    required String head,
    required IconData icon,
    required Widget thumb,
    required String title,
    String sub = '',
    required String action,
    required VoidCallback onTap,
  }) {
    final cs = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: GestureDetector(
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.all(12),
          decoration: neoRaised(context, radius: 20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(children: [
                Icon(icon, size: 18, color: cs.primary),
                const SizedBox(width: 6),
                Text(head,
                    style: const TextStyle(
                        fontSize: 13.5, fontWeight: FontWeight.w900)),
              ]),
              const SizedBox(height: 10),
              Row(children: [
                thumb,
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(title,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                              fontSize: 14.5, fontWeight: FontWeight.w800)),
                      if (sub.isNotEmpty) ...[
                        const SizedBox(height: 3),
                        Text(sub,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                                fontSize: 12, color: cs.onSurfaceVariant)),
                      ],
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                  decoration: BoxDecoration(
                    color: cs.primary,
                    borderRadius: BorderRadius.circular(99),
                  ),
                  child: Text(action,
                      style: TextStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w800,
                          color: cs.onPrimary)),
                ),
              ]),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final web = WebState.instance;
    final cs = Theme.of(context).colorScheme;
    return ListenableBuilder(
      listenable: Listenable.merge([web, MacroStore.instance, YtLast.v]),
      builder: (context, _) {
        final shown = web.bookmarks.take(12).toList();
        final movie = _lastMovie();
        final yt = YtLast.v.value;
        // Từ trên xuống: video YouTube, nhạc (chưa có thì ẩn), tủ phim, rồi khung Duyệt web (tìm kiếm + yêu thích). Sát dock ở dưới.
        return LayoutBuilder(
          builder: (context, cons) => SingleChildScrollView(
            reverse: true,
            padding: const EdgeInsets.fromLTRB(16, 24, 16, 134),
            child: ConstrainedBox(
              constraints: BoxConstraints(minHeight: cons.maxHeight - 160),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                mainAxisAlignment: MainAxisAlignment.end,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  // Hiện lần lượt từ ô sát dock lên trên.
                  if (yt != null)
                    RiseIn(
                      key: const ValueKey('home-yt'),
                      index: movie != null ? 2 : 1,
                      child: _card(
                      head: 'YouTube',
                      icon: Icons.smart_display_rounded,
                      thumb: _thumb('https://i.ytimg.com/vi/${yt.id}/mqdefault.jpg',
                          96, 54, Icons.smart_display_rounded),
                      title: yt.title.isEmpty ? 'Video xem gần đây' : yt.title,
                      sub: 'Xem gần đây',
                      action: 'Mở',
                      onTap: () => YtPlayer.instance.open(yt.id, yt.title),
                    )),
                  if (movie != null)
                    RiseIn(
                      key: const ValueKey('home-movie'),
                      index: 1,
                      child: _card(
                      head: 'Tủ phim',
                      icon: Icons.movie_filter_rounded,
                      thumb: _thumb(movie.cover, 54, 76, Icons.movie_rounded),
                      title: movie.customTitle.isNotEmpty
                          ? movie.customTitle
                          : movie.title,
                      sub: movie.episodeCount > 1
                          ? 'Tập ${movie.episodeIndex + 1}/${movie.episodeCount}'
                          : movie.info,
                      action: 'Xem tiếp',
                      onTap: () => _openMovie(movie),
                    )),
                  RiseIn(
                    key: const ValueKey('home-web'),
                    index: 0,
                    child: Container(
                    padding: const EdgeInsets.all(12),
                    decoration: neoRaised(context, radius: 20),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(children: [
                          Icon(Icons.public_rounded, size: 18, color: cs.primary),
                          const SizedBox(width: 6),
                          const Text('Duyệt web',
                              style: TextStyle(
                                  fontSize: 13.5, fontWeight: FontWeight.w900)),
                        ]),
                        const SizedBox(height: 10),
                        GestureDetector(
                          onTap: widget.onFocusAddress,
                          child: Container(
                            height: 44,
                            padding: const EdgeInsets.symmetric(horizontal: 14),
                            decoration: neoCapsuleDecoration(context),
                            child: Row(
                              children: [
                                Icon(Icons.search_rounded,
                                    color: cs.onSurfaceVariant),
                                const SizedBox(width: 10),
                                Expanded(
                                  child: Text('Tìm kiếm hoặc nhập địa chỉ',
                                      style: TextStyle(
                                          fontSize: 15,
                                          color: cs.onSurfaceVariant)),
                                ),
                              ],
                            ),
                          ),
                        ),
                        if (shown.isNotEmpty) ...[
                          const SizedBox(height: 12),
                          Wrap(
                            spacing: 10,
                            runSpacing: 8,
                            children: [
                              for (final b in shown)
                                SizedBox(
                                  width: 44,
                                  child: GestureDetector(
                                    onTap: () => onOpen(b.url),
                                    child: Column(
                                      children: [
                                        Container(
                                          width: 28,
                                          height: 28,
                                          alignment: Alignment.center,
                                          decoration:
                                              neoRaised(context, radius: 9),
                                          child: Text(
                                            b.title.isEmpty
                                                ? '?'
                                                : String.fromCharCode(
                                                        b.title.runes.first)
                                                    .toUpperCase(),
                                            style: const TextStyle(
                                                fontSize: 12,
                                                fontWeight: FontWeight.w900),
                                          ),
                                        ),
                                        const SizedBox(height: 3),
                                        Text(b.title,
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                            style:
                                                const TextStyle(fontSize: 9.5)),
                                      ],
                                    ),
                                  ),
                                ),
                            ],
                          ),
                        ],
                      ],
                    ),
                  )),
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}
