/// Thanh phát nhỏ ở đáy mục Nhạc và màn "đang phát" (ảnh bìa lớn, tua, trộn, lặp, hàng đợi).
library;

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:phosphor_flutter/phosphor_flutter.dart';

import '../../../core/theme/lux.dart';
import '../../../core/widgets/pane_look.dart';
import '../../../core/widgets/lux_widgets.dart';
import '../../macro/youtube/yt_comments.dart';
import '../music_models.dart';
import '../music_player.dart';
import 'osu_style.dart';
import 'ytm_lyrics.dart';
import 'ytm_models.dart';
import 'ytm_nav.dart';
import 'ytm_player.dart';
import 'ytm_store.dart';
import 'ytm_widgets.dart';

/// Thanh phát nhỏ của YouTube Music (đặt ở đáy, chỗ dock).
class YtmMiniPlayer extends StatelessWidget {
  const YtmMiniPlayer({super.key});

  @override
  Widget build(BuildContext context) {
    final p = YtmPlayer.i;
    return ListenableBuilder(
      listenable: p,
      builder: (context, _) {
        final s = p.current;
        if (s == null) return const SizedBox.shrink();
        return MiniCapsule(
          art: YtmArt(s.thumbnail, size: 30, radius: 15),
          ring: ValueListenableBuilder<Duration>(
            valueListenable: p.position,
            builder: (_, pos, __) {
              final total = p.duration.inMilliseconds;
              return MiniRing(total > 0 ? pos.inMilliseconds / total : 0);
            },
          ),
          title: s.title,
          sub: p.error.isNotEmpty ? p.error : (p.loading ? 'Đang tải…' : s.artistText),
          alert: p.error.isNotEmpty,
          playing: p.playing,
          busy: p.loading || p.buffering,
          onToggle: p.toggle,
          onPrev: p.prev,
          onNext: p.next,
          onTap: () => showYtmNowPlaying(context),
          onDismiss: p.stop,
        );
      },
    );
  }
}

/// Đường dự phòng khi luồng bị chặn: trình phát nhúng chính thức của YouTube (không phát nền).
void _officialPlayer(BuildContext context, SongItem s) {
  Navigator.of(context).pop();
  unawaited(YtmPlayer.i.stop());
  unawaited(MusicPlayer.instance.playOne(Track(
      source: 'ytmusic',
      sourceId: s.videoId,
      title: s.title,
      artist: s.artistText,
      cover: s.thumbnail,
      durationMs: s.duration?.inMilliseconds ?? 0)));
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

/// Nút tròn rộng rãi hơn mặc định để nét vẽ không chạm vào viền.
ButtonStyle _roomy(double size) => ButtonStyle(
    minimumSize: WidgetStatePropertyAll(Size(size, size)), padding: const WidgetStatePropertyAll(EdgeInsets.zero));

Future<void> showYtmNowPlaying(BuildContext context) {
  return showModalBottomSheet<void>(
    context: context,
    useRootNavigator: true,
    isScrollControlled: true,
    useSafeArea: true,
    backgroundColor: Colors.transparent,
    builder: (_) => Osu.on
        ? Theme(
            data: PaneLook.music.theme(),
            child: LookScope(
                look: PaneLook.music, child: OsuText(theme: PaneLook.music.theme(), child: const _NowPlaying())))
        : const _NowPlaying(),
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
    final osu = Osu.on;
    final cs = theme.colorScheme;
    final soft = cs.onSurface.withValues(alpha: 0.65);
    final accent = osu ? Osu.pink : Lux.accentText(Lux.isDark(context));
    final p = YtmPlayer.i;
    final width = MediaQuery.sizeOf(context).width;
    return Container(
      height: MediaQuery.sizeOf(context).height * 0.94,
      clipBehavior: Clip.antiAlias,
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
          final scroll = CustomScrollView(slivers: [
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
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 14),
                  child: Row(children: [
                  if (osu)
                    OsuRound(PhosphorIconsDuotone.caretDown, label: 'Thu gọn', size: 38, onTap: () => Navigator.pop(context))
                  else
                    IconButton(
                        tooltip: 'Thu gọn',
                        style: _roomy(36),
                        onPressed: () => Navigator.pop(context),
                        icon: const PhosphorIcon(PhosphorIconsDuotone.caretDown, size: 18)),
                  Expanded(
                    child: Text(p.from.isEmpty ? 'Đang phát' : p.from,
                        textAlign: TextAlign.center,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w800, color: soft)),
                  ),
                  if (osu)
                    OsuRound(PhosphorIconsDuotone.dotsThreeVertical,
                        label: 'Tuỳ chọn bài', size: 38, color: Osu.pink, onTap: () => ytmSongMenu(context, s))
                  else
                    IconButton(
                        tooltip: 'Tuỳ chọn bài',
                        style: _roomy(36),
                        onPressed: () => ytmSongMenu(context, s),
                        icon: const PhosphorIcon(PhosphorIconsDuotone.dotsThreeVertical, size: 18)),
                  ]),
                ),
                const SizedBox(height: 10),
                RepaintBoundary(
                  child: AnimatedSwitcher(
                    duration: const Duration(milliseconds: 260),
                    child: osu
                        ? OsuDisc(
                            key: ValueKey('disc-${s.videoId}'),
                            size: (width - 44).clamp(200.0, 360.0),
                            playing: p.playing,
                            child: YtmArt(s.thumbnail, size: (width - 44).clamp(200.0, 360.0) * 0.72, circle: true))
                        : YtmArt(s.thumbnail,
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
                    if (osu)
                      OsuRound(PhosphorIconsDuotone.heart,
                          solid: liked, label: 'Thích', size: 44, color: Osu.pink, onTap: () => ytmToggleLike(context, s))
                    else
                      IconButton(
                      style: _roomy(38),
                      onPressed: () => ytmToggleLike(context, s),
                      icon: PhosphorIcon(PhosphorIconsDuotone.heart,
                          size: 18,
                          color: liked ? accent : soft,
                          duotoneSecondaryOpacity: liked ? 1 : 0.2),
                    ),
                  ]),
                ),
                if (p.error.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(24, 6, 24, 0),
                    child: Column(children: [
                      Text(p.error, textAlign: TextAlign.center, style: TextStyle(fontSize: 13, color: cs.error)),
                      const SizedBox(height: 8),
                      LuxButton(
                        label: 'Phát bằng trình phát YouTube',
                        icon: PhosphorIconsDuotone.youtubeLogo,
                        height: 32,
                        onTap: () => _officialPlayer(context, s),
                      ),
                      const SizedBox(height: 4),
                      Text('Trình phát chính thức: chỉ phát khi đang mở app.',
                          textAlign: TextAlign.center, style: TextStyle(fontSize: 11.5, color: soft)),
                    ]),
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
                          child: SliderTheme(
                              data: osu ? osuSlider(SliderTheme.of(context)) : SliderTheme.of(context),
                              child: Slider(
                            value: at,
                            max: max,
                            onChanged: total <= 0 ? null : (v) => setState(() => _drag = v),
                            onChangeEnd: (v) {
                              unawaited(p.seek(Duration(milliseconds: v.round())));
                              setState(() => _drag = null);
                            },
                          )),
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
                if (osu)
                  Row(mainAxisAlignment: MainAxisAlignment.spaceEvenly, children: [
                    OsuRound(PhosphorIconsDuotone.shuffle,
                        label: 'Trộn bài', size: 44, color: p.shuffle ? Osu.pink : Osu.cyan, onTap: p.toggleShuffle),
                    OsuRound(PhosphorIconsDuotone.skipBack, label: 'Bài trước', size: 46, color: Osu.pink, active: false, onTap: p.prev),
                    if (p.loading || p.buffering)
                      const SizedBox(width: 68, height: 68, child: Center(child: CircularProgressIndicator(color: Osu.pink)))
                    else
                      OsuRound(p.playing ? PhosphorIconsDuotone.pause : PhosphorIconsDuotone.play,
                          solid: true, label: p.playing ? 'Tạm dừng' : 'Phát', size: 68, color: Osu.pink, big: true, onTap: p.toggle),
                    OsuRound(PhosphorIconsDuotone.skipForward, label: 'Bài sau', size: 46, color: Osu.pink, active: false, onTap: p.next),
                    OsuRound(p.repeat == 2 ? PhosphorIconsDuotone.repeatOnce : PhosphorIconsDuotone.repeat,
                        label: 'Lặp lại', size: 44, color: p.repeat == 0 ? Osu.cyan : Osu.pink, onTap: p.cycleRepeat),
                  ])
                else
                Row(mainAxisAlignment: MainAxisAlignment.spaceEvenly, children: [
                  IconButton(
                    tooltip: 'Trộn bài',
                    style: _roomy(38),
                    onPressed: p.toggleShuffle,
                    icon: PhosphorIcon(PhosphorIconsDuotone.shuffle,
                        size: 18,
                        color: p.shuffle ? accent : soft,
                        duotoneSecondaryOpacity: p.shuffle ? 1 : 0.2),
                  ),
                  IconButton(
                      tooltip: 'Bài trước',
                      style: _roomy(38),
                      onPressed: p.prev,
                      icon: const PhosphorIcon(PhosphorIconsDuotone.skipBack, size: 18)),
                  _PlayButton(size: 50),
                  IconButton(
                      tooltip: 'Bài sau',
                      style: _roomy(38),
                      onPressed: p.next,
                      icon: const PhosphorIcon(PhosphorIconsDuotone.skipForward, size: 18)),
                  IconButton(
                    tooltip: 'Lặp lại',
                    style: _roomy(38),
                    onPressed: p.cycleRepeat,
                    icon: PhosphorIcon(
                        p.repeat == 2 ? PhosphorIconsDuotone.repeatOnce : PhosphorIconsDuotone.repeat,
                        size: 18,
                        color: p.repeat == 0 ? soft : accent,
                        duotoneSecondaryOpacity: p.repeat == 0 ? 0.2 : 1),
                  ),
                ]),
                const SizedBox(height: 12),
                if (osu)
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 24),
                    child: Row(children: [
                      Expanded(
                          child: _OsuAction('Lời bài hát', PhosphorIconsDuotone.fileText, Osu.pink,
                              () => unawaited(showYtmLyrics(context, s)))),
                      const SizedBox(width: 12),
                      Expanded(
                          child: _OsuAction(
                              'Bình luận',
                              PhosphorIconsDuotone.chatCircleText,
                              Osu.cyan,
                              () => unawaited(showYtComments(context,
                                  url: 'https://www.youtube.com/watch?v=${s.videoId}',
                                  color: theme.scaffoldBackgroundColor)),
                              left: true)),
                    ]),
                  )
                else
                Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                  LuxButton(
                      label: 'Lời bài hát',
                      icon: PhosphorIconsDuotone.textT,
                      height: 30,
                      onTap: () => unawaited(showYtmLyrics(context, s))),
                  const SizedBox(width: 12),
                  LuxButton(
                      label: 'Bình luận',
                      icon: PhosphorIconsDuotone.chatCircleText,
                      height: 30,
                      onTap: () => unawaited(showYtComments(context,
                          url: 'https://www.youtube.com/watch?v=${s.videoId}',
                          color: theme.scaffoldBackgroundColor))),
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
          if (!osu) return scroll;
          return Stack(fit: StackFit.expand, children: [
            // Bìa bài làm nền: giải mã cỡ rất nhỏ rồi kéo to, mờ sẵn mà không tốn như bộ lọc làm mờ.
            if (s.thumbnail.isNotEmpty)
              Image.network(s.thumbnail,
                  fit: BoxFit.cover,
                  cacheWidth: 48,
                  filterQuality: FilterQuality.medium,
                  errorBuilder: (_, __, ___) => const SizedBox.shrink()),
            const DecoratedBox(
                decoration: BoxDecoration(
                    gradient: LinearGradient(
                        begin: Alignment.topCenter,
                        end: Alignment.bottomCenter,
                        stops: [0, 0.45, 0.75],
                        colors: [Color(0x9912111A), Color(0xCC12111A), Color(0xFA12111A)]))),
            scroll,
          ]);
        },
      ),
    );
  }
}

/// Nút vát "Lời bài hát" / "Bình luận".
class _OsuAction extends StatelessWidget {
  const _OsuAction(this.label, this.icon, this.color, this.onTap, {this.left = false});
  final String label;
  final PhosphorDuotoneIconData icon;
  final Color color;
  final VoidCallback onTap;
  final bool left;

  @override
  Widget build(BuildContext context) => GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: OsuSlant(
          edge: color,
          skew: 12,
          left: left,
          child: SizedBox(
            height: 40,
            child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
              PhosphorIcon(icon, size: 17, color: color),
              const SizedBox(width: 7),
              Text(label, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w800)),
            ]),
          ),
        ),
      );
}
