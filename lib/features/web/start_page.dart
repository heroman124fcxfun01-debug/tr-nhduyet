import 'dart:async';

import 'package:flutter/material.dart';
import 'package:phosphor_flutter/phosphor_flutter.dart';

import '../../core/widgets/rise_in.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/lux.dart';
import '../../core/widgets/neo_components.dart';
import '../../core/widgets/neo_controls.dart';
import '../../core/widgets/cat_route.dart';
import '../../core/widgets/lux_widgets.dart';
import '../macro/library/macro_models.dart';
import '../macro/library/macro_store.dart';
import '../macro/library/movie_detail_screen.dart';
import '../macro/macro_mini.dart';
import '../macro/youtube/yt_native.dart';
import '../macro/youtube/yt_native_player.dart';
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
  void initState() {
    super.initState();
    unawaited(NativeYt.i.loadHistory());
  }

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

  Widget _thumb(String url, double w, double h, PhosphorDuotoneIconData fallback) {
    final cs = Theme.of(context).colorScheme;
    Widget ph() => Container(
          width: w,
          height: h,
          color: cs.surfaceContainerHighest,
          child: PhosphorIcon(fallback, color: cs.onSurfaceVariant),
        );
    // Ảnh giữ nguyên, chỉ thêm khung vàng.
    return Container(
      foregroundDecoration: const GoldFrame(radius: 12),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(12),
        child: url.isEmpty
            ? ph()
            : Image.network(url,
                width: w,
                height: h,
                fit: BoxFit.cover,
                cacheWidth: 480,
                gaplessPlayback: true,
                errorBuilder: (_, __, ___) => ph()),
      ),
    );
  }

  /// Thẻ nổi: tiêu đề mục, hình, tên và nút bấm.
  Widget _card({
    required String head,
    required PhosphorDuotoneIconData icon,
    required Widget thumb,
    required String title,
    String sub = '',
    required String action,
    required PhosphorDuotoneIconData actionIcon,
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
              LuxCardHeader(icon, head),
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
                LuxButton(label: action, icon: actionIcon, black: true, height: 38, onTap: onTap),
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
      listenable: Listenable.merge([web, MacroStore.instance, NativeYt.i]),
      builder: (context, _) {
        final shown = web.bookmarks.take(12).toList();
        final movie = _lastMovie();
        final yt = NativeYt.i.history.isEmpty ? null : NativeYt.i.history.first;
        // Từ trên xuống: video YouTube, nhạc (chưa có thì ẩn), tủ phim, rồi khung Duyệt web (tìm kiếm + yêu thích). Sát dock ở dưới.
        return LayoutBuilder(
          builder: (context, cons) => SingleChildScrollView(
            reverse: true,
            padding: const EdgeInsets.fromLTRB(16, 24, 16, 160),
            child: ConstrainedBox(
              constraints: BoxConstraints(minHeight: cons.maxHeight - 186),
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
                      icon: PhosphorIconsDuotone.youtubeLogo,
                      thumb: _thumb(yt.thumb.isEmpty ? 'https://i.ytimg.com/vi/${videoIdOf(yt.url)}/mqdefault.jpg' : yt.thumb,
                          96, 54, PhosphorIconsDuotone.youtubeLogo),
                      title: yt.title.isEmpty ? 'Video xem gần đây' : yt.title,
                      sub: 'Xem gần đây',
                      action: 'Mở',
                      actionIcon: PhosphorIconsDuotone.play,
                      onTap: () => openYtVideo(context, yt),
                    )),
                  if (movie != null)
                    RiseIn(
                      key: const ValueKey('home-movie'),
                      index: 1,
                      child: _card(
                      head: 'Tủ phim',
                      icon: PhosphorIconsDuotone.filmSlate,
                      thumb: _thumb(movie.cover, 54, 76, PhosphorIconsDuotone.filmStrip),
                      title: movie.customTitle.isNotEmpty
                          ? movie.customTitle
                          : movie.title,
                      sub: movie.episodeCount > 1
                          ? 'Tập ${movie.episodeIndex + 1}/${movie.episodeCount}'
                          : movie.info,
                      action: 'Xem tiếp',
                      actionIcon: PhosphorIconsDuotone.skipForward,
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
                        const LuxCardHeader(PhosphorIconsDuotone.globe, 'Duyệt web'),
                        const SizedBox(height: 10),
                        GestureDetector(
                          onTap: widget.onFocusAddress,
                          child: Container(
                            height: 44,
                            padding: const EdgeInsets.symmetric(horizontal: 14),
                            decoration: neoCapsuleDecoration(context),
                            child: Row(
                              children: [
                                PhosphorIcon(PhosphorIconsDuotone.magnifyingGlass,
                                    color: Lux.icon(Lux.isDark(context))),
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
                                          width: 40,
                                          height: 40,
                                          alignment: Alignment.center,
                                          decoration: LuxDecoration(
                                              black: true, dark: Lux.isDark(context), radius: 12, depth: 2),
                                          child: Text(
                                            b.title.isEmpty
                                                ? '?'
                                                : String.fromCharCode(
                                                        b.title.runes.first)
                                                    .toUpperCase(),
                                            style: const TextStyle(
                                                fontSize: 16,
                                                fontWeight: FontWeight.w900,
                                                color: Lux.goldOnBlack),
                                          ),
                                        ),
                                        const SizedBox(height: 5),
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
