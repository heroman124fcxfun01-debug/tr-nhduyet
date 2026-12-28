import 'dart:async';
import 'dart:ui' show ImageFilter;

import 'package:flutter/material.dart';
import 'package:phosphor_flutter/phosphor_flutter.dart';

import '../../core/widgets/rise_in.dart';
import '../../core/theme/lux.dart';
import '../../core/widgets/floating_nav.dart' show dockInset, dockStackTop, kTopButton;
import '../../core/widgets/cat_route.dart';
import '../../core/widgets/lux_widgets.dart';
import '../../core/widgets/neo_controls.dart' show neoCapsuleDecoration;
import '../macro/library/macro_models.dart';
import '../macro/library/macro_store.dart';
import '../macro/library/macro_widgets.dart' show CoverImage;
import '../music/ytm/ytm_player.dart';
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
    required this.onTabs,
    required this.onMenu,
    required this.tabCount,
    required this.onYouTube,
    required this.onMusic,
  });

  final VoidCallback onTabs;
  final VoidCallback onMenu;
  final int tabCount;
  final VoidCallback onYouTube;
  final VoidCallback onMusic;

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

  Widget _art(String url, PhosphorDuotoneIconData fallback) {
    Widget ph() => Container(
          decoration: const BoxDecoration(gradient: Lux.blackGradient),
          alignment: Alignment.center,
          child: PhosphorIcon(fallback, size: 46, color: Lux.goldOnBlack),
        );
    if (url.isEmpty) return ph();
    return Image.network(url,
        fit: BoxFit.cover, cacheWidth: 480, gaplessPlayback: true, errorBuilder: (_, __, ___) => ph());
  }

  /// Phim xem gần nhất: thẻ lớn giữa trang.
  Widget _hero(MovieItem movie) {
    final title = movie.customTitle.isNotEmpty ? movie.customTitle : movie.title;
    final sub = movie.episodeCount > 1 ? 'Tập ${movie.episodeIndex + 1}/${movie.episodeCount}' : movie.info;
    final referer = MacroStore.instance.refererOf(movie);
    Widget cover(double radius) => CoverImage(movie.cover, referer: referer, radius: radius);
    return GestureDetector(
      onTap: () => _openMovie(movie),
      child: Container(
        decoration: luxPanel(context, radius: 18),
        padding: const EdgeInsets.all(10),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(12),
          child: SizedBox(
            height: 178,
            child: Stack(fit: StackFit.expand, children: [
              RepaintBoundary(
                  child: ImageFiltered(
                      imageFilter: ImageFilter.blur(sigmaX: 16, sigmaY: 16, tileMode: TileMode.clamp),
                      child: cover(0))),
              const ColoredBox(color: Color(0x8C000000)),
              Padding(
                padding: const EdgeInsets.all(11),
                child: Row(children: [
                  Container(
                    width: 108,
                    foregroundDecoration: const GoldFrame(radius: 8),
                    child: ClipRRect(borderRadius: BorderRadius.circular(8), child: cover(8)),
                  ),
                  const SizedBox(width: 11),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        const Text('Phim mới xem',
                            style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: Lux.goldOnBlack)),
                        const SizedBox(height: 6),
                        Text(title,
                            maxLines: 3,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                                fontSize: 16, height: 1.15, fontWeight: FontWeight.w900, color: Colors.white)),
                        if (sub.isNotEmpty) ...[
                          const SizedBox(height: 6),
                          Text(sub,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(fontSize: 12.5, color: Colors.white70)),
                        ],
                        const SizedBox(height: 10),
                        LuxButton(
                            label: 'Xem tiếp',
                            icon: PhosphorIconsDuotone.skipForward,
                            black: true,
                            height: 32,
                            fontSize: 12,
                            onTap: () => _openMovie(movie)),
                      ],
                    ),
                  ),
                ]),
              ),
            ]),
          ),
        ),
      ),
    );
  }

  /// Ô vuông: hình ở trên, tên ở dưới.
  Widget _square(String label, PhosphorDuotoneIconData icon, String art, VoidCallback onTap) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        decoration: luxPanel(context),
        padding: const EdgeInsets.fromLTRB(7, 7, 7, 8),
        child: Column(children: [
          AspectRatio(
              aspectRatio: 1.55,
              child: ClipRRect(borderRadius: BorderRadius.circular(14), child: _art(art, icon))),
          const SizedBox(height: 7),
          Row(mainAxisAlignment: MainAxisAlignment.center, children: [
            PhosphorIcon(icon, size: 15, color: Lux.icon(Lux.isDark(context))),
            const SizedBox(width: 6),
            Text(label, style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w800)),
          ]),
        ]),
      ),
    );
  }

  String _greeting() {
    final h = DateTime.now().hour;
    if (h < 11) return 'Chào buổi sáng';
    if (h < 14) return 'Chào buổi trưa';
    if (h < 18) return 'Chào buổi chiều';
    return 'Chào buổi tối';
  }

  @override
  Widget build(BuildContext context) {
    final web = WebState.instance;
    final cs = Theme.of(context).colorScheme;
    return ListenableBuilder(
      listenable: Listenable.merge([web, MacroStore.instance, NativeYt.i, YtmPlayer.i]),
      builder: (context, _) {
        final shown = web.bookmarks.take(12).toList();
        final movie = _lastMovie();
        final yt = NativeYt.i.history.isEmpty ? null : NativeYt.i.history.first;
        // Từ trên xuống: lời chào, phim mới xem, hai ô YouTube / YT Music, khung Duyệt web. Sát dock ở dưới.
        final ytArt = yt == null
            ? ''
            : (yt.thumb.isEmpty ? 'https://i.ytimg.com/vi/${videoIdOf(yt.url)}/mqdefault.jpg' : yt.thumb);
        final bottom = dockStackTop(dockInset(context)) + 18;
        final top = MediaQuery.paddingOf(context).top + 8;
        return LayoutBuilder(
          builder: (context, cons) => SingleChildScrollView(
            reverse: true,
            padding: EdgeInsets.fromLTRB(16, top, 16, bottom),
            child: ConstrainedBox(
              constraints: BoxConstraints(minHeight: (cons.maxHeight - top - bottom).clamp(0.0, double.infinity)),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Padding(
                    padding: const EdgeInsets.only(bottom: 10),
                    child: Container(
                      height: kTopButton,
                      padding: const EdgeInsets.symmetric(horizontal: 14),
                      decoration: luxPanel(context, radius: 99),
                      child: Center(
                          widthFactor: 1,
                          child: Text(_greeting(), style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w800))),
                    ),
                  ),
                  Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                  if (movie != null)
                    RiseIn(
                        key: const ValueKey('home-movie'),
                        index: 2,
                        child: Padding(padding: const EdgeInsets.only(bottom: 10), child: _hero(movie))),
                  RiseIn(
                    key: const ValueKey('home-yt'),
                    index: 1,
                    child: Padding(
                      padding: const EdgeInsets.only(bottom: 10),
                      child: Row(children: [
                        Expanded(
                            child: _square('YouTube', PhosphorIconsDuotone.youtubeLogo, ytArt,
                                () => yt == null ? widget.onYouTube() : openYtVideo(context, yt))),
                        const SizedBox(width: 10),
                        Expanded(
                            child: _square('YT Music', PhosphorIconsDuotone.musicNotes,
                                YtmPlayer.i.current?.thumbnail ?? '', widget.onMusic)),
                      ]),
                    ),
                  ),
                  RiseIn(
                    key: const ValueKey('home-web'),
                    index: 0,
                    child: Container(
                    padding: const EdgeInsets.all(12),
                    decoration: luxPanel(context),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(children: [
                        Expanded(child: GestureDetector(
                          onTap: widget.onFocusAddress,
                          child: Container(
                            height: kTopButton,
                            padding: const EdgeInsets.symmetric(horizontal: 12),
                            decoration: neoCapsuleDecoration(context),
                            child: Row(
                              children: [
                                PhosphorIcon(PhosphorIconsDuotone.magnifyingGlass,
                                    size: 15, color: Lux.icon(Lux.isDark(context))),
                                const SizedBox(width: 10),
                                Expanded(
                                  child: Text('Tìm hoặc nhập địa chỉ',
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: TextStyle(
                                          fontSize: 12.5,
                                          color: cs.onSurfaceVariant)),
                                ),
                              ],
                            ),
                          ),
                        )),
                        const SizedBox(width: 8),
                        LuxRoundButton(PhosphorIconsDuotone.tabs, size: kTopButton, onTap: widget.onTabs),
                        const SizedBox(width: 6),
                        LuxRoundButton(PhosphorIconsDuotone.dotsThree, size: kTopButton, onTap: widget.onMenu),
                        ]),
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
                                          width: 35,
                                          height: 35,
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
                                                fontSize: 14.5,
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
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}
