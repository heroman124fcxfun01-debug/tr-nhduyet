/// Thanh phát nhỏ trên đầu mục Nhạc và màn "đang phát" (ảnh bìa lớn, tua, trộn, lặp, hàng đợi).
library;

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:phosphor_flutter/phosphor_flutter.dart';

import '../../../core/theme/lux.dart';
import '../../../core/widgets/glass.dart';
import '../../../core/widgets/lux_widgets.dart';
import 'ytm_nav.dart';
import 'ytm_player.dart';
import 'ytm_store.dart';
import 'ytm_widgets.dart';

/// Chiều cao phần thanh phát chiếm (kể cả khoảng cách) để các trang chừa chỗ.
const double kYtmMiniHeight = 70;

class YtmMiniPlayer extends StatelessWidget {
  const YtmMiniPlayer({super.key});

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final p = YtmPlayer.i;
    return RepaintBoundary(
      child: ListenableBuilder(
        listenable: p,
        builder: (context, _) {
          final s = p.current;
          if (s == null) return const SizedBox.shrink();
          final sub = p.error.isNotEmpty ? p.error : (p.loading ? 'Đang tải…' : s.artistText);
          // Vuốt ngang để tắt hẳn.
          return Dismissible(
            key: const ValueKey('ytm-mini'),
            confirmDismiss: (_) async {
              await p.stop();
              return false;
            },
            child: GestureDetector(
              onTap: () => showYtmNowPlaying(context),
              child: GlassBox(
                radius: 20,
                blur: 0,
                padding: const EdgeInsets.fromLTRB(8, 6, 4, 4),
                child: Column(mainAxisSize: MainAxisSize.min, children: [
                  Row(children: [
                    YtmArt(s.thumbnail, size: 42, radius: 10),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Text(s.title,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w800)),
                        Text(sub,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                                fontSize: 12,
                                color: p.error.isNotEmpty ? cs.error : cs.onSurface.withValues(alpha: 0.65))),
                      ]),
                    ),
                    IconButton(
                        visualDensity: VisualDensity.compact,
                        onPressed: p.prev,
                        icon: const PhosphorIcon(PhosphorIconsDuotone.skipBack, size: 24)),
                    _PlayButton(size: 38),
                    IconButton(
                        visualDensity: VisualDensity.compact,
                        onPressed: p.next,
                        icon: const PhosphorIcon(PhosphorIconsDuotone.skipForward, size: 24)),
                  ]),
                  const SizedBox(height: 4),
                  ValueListenableBuilder<Duration>(
                    valueListenable: p.position,
                    builder: (_, pos, __) {
                      final total = p.duration.inMilliseconds;
                      return ClipRRect(
                        borderRadius: BorderRadius.circular(2),
                        child: LinearProgressIndicator(
                          value: total > 0 ? (pos.inMilliseconds / total).clamp(0.0, 1.0) : 0,
                          minHeight: 2.5,
                          backgroundColor: cs.onSurface.withValues(alpha: 0.12),
                        ),
                      );
                    },
                  ),
                ]),
              ),
            ),
          );
        },
      ),
    );
  }
}

/// Nút phát / tạm dừng, xoay tròn khi đang lấy bài.
class _PlayButton extends StatelessWidget {
  const _PlayButton({required this.size});
  final double size;

  @override
  Widget build(BuildContext context) {
    final p = YtmPlayer.i;
    return ListenableBuilder(
      listenable: p,
      builder: (_, __) => SizedBox(
        width: size + 4,
        height: size + 4,
        child: Center(
          child: p.loading || p.buffering
              ? SizedBox(width: size * 0.6, height: size * 0.6, child: const CircularProgressIndicator(strokeWidth: 2.5))
              : LuxRoundButton(
                  p.playing ? PhosphorIconsDuotone.pause : PhosphorIconsDuotone.play,
                  black: true,
                  size: size,
                  iconSize: size * 0.48,
                  onTap: p.toggle,
                ),
        ),
      ),
    );
  }
}

Future<void> showYtmNowPlaying(BuildContext context) {
  return showModalBottomSheet<void>(
    context: context,
    useRootNavigator: true,
    isScrollControlled: true,
    useSafeArea: true,
    backgroundColor: Colors.transparent,
    builder: (_) => const _NowPlaying(),
  );
}

class _NowPlaying extends StatefulWidget {
  const _NowPlaying();

  @override
  State<_NowPlaying> createState() => _NowPlayingState();
}

class _NowPlayingState extends State<_NowPlaying> {
  double? _drag;

  void _openArtist(String id, String name) {
    Navigator.of(context, rootNavigator: true).pop();
    YtmNav.i.push(YtmArtistRoute(id, name));
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final soft = cs.onSurface.withValues(alpha: 0.65);
    final accent = Lux.accentText(Lux.isDark(context));
    final p = YtmPlayer.i;
    final width = MediaQuery.sizeOf(context).width;
    return Container(
      height: MediaQuery.sizeOf(context).height * 0.94,
      decoration: BoxDecoration(
        color: theme.scaffoldBackgroundColor,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
      ),
      child: ListenableBuilder(
        listenable: Listenable.merge([p, YtmStore.i]),
        builder: (context, _) {
          final s = p.current;
          if (s == null) return const Center(child: Text('Chưa phát bài nào.'));
          final liked = YtmStore.i.liked.contains(s.videoId);
          final upNext = p.queue.length - p.index - 1;
          return CustomScrollView(slivers: [
            SliverToBoxAdapter(
              child: Column(children: [
                const SizedBox(height: 8),
                Container(
                  width: 44,
                  height: 5,
                  decoration: BoxDecoration(
                      color: cs.onSurface.withValues(alpha: 0.25), borderRadius: BorderRadius.circular(3)),
                ),
                const SizedBox(height: 8),
                Row(children: [
                  IconButton(
                      onPressed: () => Navigator.pop(context),
                      icon: const PhosphorIcon(PhosphorIconsDuotone.caretDown, size: 24)),
                  Expanded(
                    child: Text(p.from.isEmpty ? 'Đang phát' : p.from,
                        textAlign: TextAlign.center,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w800, color: soft)),
                  ),
                  IconButton(
                      onPressed: () => ytmSongMenu(context, s),
                      icon: const PhosphorIcon(PhosphorIconsDuotone.dotsThreeVertical, size: 22)),
                ]),
                const SizedBox(height: 10),
                RepaintBoundary(
                  child: AnimatedSwitcher(
                    duration: const Duration(milliseconds: 260),
                    child: YtmArt(s.thumbnail,
                        key: ValueKey(s.videoId), size: (width - 80).clamp(160.0, 340.0), radius: 22),
                  ),
                ),
                const SizedBox(height: 18),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 24),
                  child: Row(children: [
                    Expanded(
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Text(s.title,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(fontSize: 19, fontWeight: FontWeight.w900, height: 1.2)),
                        const SizedBox(height: 3),
                        GestureDetector(
                          onTap: () {
                            final a = s.artists.where((a) => a.id != null);
                            if (a.isNotEmpty) _openArtist(a.first.id!, a.first.name);
                          },
                          child: Text(s.artistText,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(fontSize: 14.5, color: soft)),
                        ),
                      ]),
                    ),
                    IconButton(
                      onPressed: () => ytmToggleLike(context, s),
                      icon: PhosphorIcon(PhosphorIconsDuotone.heart,
                          size: 28,
                          color: liked ? accent : soft,
                          duotoneSecondaryOpacity: liked ? 1 : 0.2),
                    ),
                  ]),
                ),
                if (p.error.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(24, 6, 24, 0),
                    child: Text(p.error, textAlign: TextAlign.center, style: TextStyle(fontSize: 13, color: cs.error)),
                  ),
                RepaintBoundary(
                  child: ValueListenableBuilder<Duration>(
                    valueListenable: p.position,
                    builder: (_, pos, __) {
                      final total = p.duration.inMilliseconds.toDouble();
                      final max = total <= 0 ? 1.0 : total;
                      final at = (_drag ?? pos.inMilliseconds.toDouble()).clamp(0.0, max);
                      return Column(children: [
                        Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 8),
                          child: Slider(
                            value: at,
                            max: max,
                            onChanged: total <= 0 ? null : (v) => setState(() => _drag = v),
                            onChangeEnd: (v) {
                              unawaited(p.seek(Duration(milliseconds: v.round())));
                              setState(() => _drag = null);
                            },
                          ),
                        ),
                        Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 30),
                          child: Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
                            Text(ytmTime(Duration(milliseconds: at.round())),
                                style: TextStyle(fontSize: 12, color: soft)),
                            Text(ytmTime(p.duration), style: TextStyle(fontSize: 12, color: soft)),
                          ]),
                        ),
                      ]);
                    },
                  ),
                ),
                Row(mainAxisAlignment: MainAxisAlignment.spaceEvenly, children: [
                  IconButton(
                    tooltip: 'Trộn bài',
                    onPressed: p.toggleShuffle,
                    icon: PhosphorIcon(PhosphorIconsDuotone.shuffle,
                        size: 26,
                        color: p.shuffle ? accent : soft,
                        duotoneSecondaryOpacity: p.shuffle ? 1 : 0.2),
                  ),
                  IconButton(
                      onPressed: p.prev, icon: const PhosphorIcon(PhosphorIconsDuotone.skipBack, size: 38)),
                  _PlayButton(size: 66),
                  IconButton(
                      onPressed: p.next, icon: const PhosphorIcon(PhosphorIconsDuotone.skipForward, size: 38)),
                  IconButton(
                    tooltip: 'Lặp lại',
                    onPressed: p.cycleRepeat,
                    icon: PhosphorIcon(
                        p.repeat == 2 ? PhosphorIconsDuotone.repeatOnce : PhosphorIconsDuotone.repeat,
                        size: 26,
                        color: p.repeat == 0 ? soft : accent,
                        duotoneSecondaryOpacity: p.repeat == 0 ? 0.2 : 1),
                  ),
                ]),
                const SizedBox(height: 10),
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 0, 16, 0),
                  child: Row(children: [
                    const Expanded(
                        child: Text('Tiếp theo', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w900))),
                    Text('Tự phát bài tương tự', style: TextStyle(fontSize: 12, color: soft)),
                    const SizedBox(width: 4),
                    Transform.scale(
                      scale: 0.82,
                      child: Switch(
                        value: p.autoRadio,
                        onChanged: (v) => setState(() => p.autoRadio = v),
                      ),
                    ),
                  ]),
                ),
              ]),
            ),
            SliverPadding(
              padding: const EdgeInsets.only(bottom: 28),
              sliver: SliverList.builder(
                itemCount: upNext > 0 ? upNext : 0,
                itemBuilder: (context, i) {
                  final at = p.index + 1 + i;
                  if (at >= p.queue.length) return const SizedBox.shrink();
                  final q = p.queue[at];
                  return YtmSongTile(q,
                      key: ValueKey('${q.videoId}-$at'),
                      dense: true,
                      onTap: () => p.jump(at),
                      onRemove: () => p.removeAt(at));
                },
              ),
            ),
          ]);
        },
      ),
    );
  }
}
