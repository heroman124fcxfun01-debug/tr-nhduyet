import 'dart:io';

import 'package:flutter/material.dart';
import 'package:phosphor_flutter/phosphor_flutter.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/theme/lux.dart';
import '../../core/toast.dart';
import '../../core/widgets/cover_art.dart';
import '../../core/widgets/glass.dart';
import '../../core/widgets/lux_widgets.dart';
import '../../core/widgets/neo_controls.dart';
import '../../core/widgets/select.dart';
import 'music_models.dart';
import 'music_player.dart';
import 'music_store.dart';
import 'online/platform_api.dart';

/// Ảnh bìa vuông; không có ảnh thì hiện biểu tượng của nguồn.
class TrackCover extends StatelessWidget {
  const TrackCover(this.t, {super.key, this.size = 46});
  final Track t;
  final double size;

  @override
  Widget build(BuildContext context) {
    final src = musicSrc(t.source);
    final fallback = Container(
      width: size,
      height: size,
      color: src.color.withValues(alpha: 0.22),
      child: PhosphorIcon(src.icon, color: src.color, size: size * 0.5),
    );
    return ClipRRect(
      borderRadius: BorderRadius.circular(size * 0.22),
      child: t.cover.isEmpty
          ? fallback
          : Image.network(
              t.cover,
              width: size,
              height: size,
              // Giải mã đúng cỡ cần vẽ, ảnh lớn không làm khựng khi cuộn.
              cacheHeight: (size * MediaQuery.devicePixelRatioOf(context)).round(),
              fit: BoxFit.cover,
              gaplessPlayback: true,
              errorBuilder: (_, __, ___) => fallback,
            ),
    );
  }
}

/// Nút tải cạnh mỗi bài: tải / đang tải (vòng tiến độ) / đã tải / thử lại. Bài không tải được thì không hiện.
class DlButton extends StatelessWidget {
  const DlButton(this.t, {super.key});
  final Track t;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final store = MusicStore.instance;
    return Select<(bool, double?, bool, bool, bool)>(
      listenable: store,
      select: () {
        final d = store.downloads[t.key];
        return (d != null, d?.fraction, t.hasFile, t.canDownload, store.failed.containsKey(t.key));
      },
      builder: (context, _) {
        final item = store.downloads[t.key];
        if (item != null) {
          return IconButton(
            tooltip: 'Đang tải, bấm để hủy',
            onPressed: () => store.cancelDownload(t.key),
            icon: SizedBox(
              width: 26,
              height: 26,
              child: CircularProgressIndicator(
                value: item.fraction,
                strokeWidth: 3,
                color: cs.primary,
              ),
            ),
          );
        }
        if (t.hasFile && t.source != 'local') {
          return IconButton(
            tooltip: 'Đã tải về máy',
            onPressed: () => showToast(context, 'Đã tải về máy, nghe được không cần mạng.'),
            icon: const PhosphorIcon(PhosphorIconsDuotone.checkCircle, size: 26, color: Color(0xFF16A34A)),
          );
        }
        if (store.failed.containsKey(t.key) && t.canDownload) {
          return IconButton(
            tooltip: 'Tải lỗi, bấm để thử lại',
            onPressed: () async {
              final e = await store.download(t);
              if (e != null && context.mounted) showToast(context, 'Không tải được: $e');
            },
            icon: const PhosphorIcon(PhosphorIconsDuotone.arrowClockwise, size: 26, color: Colors.redAccent),
          );
        }
        if (!t.canDownload) return const SizedBox.shrink();
        return IconButton(
          tooltip: 'Tải về máy',
          onPressed: () async {
            showToast(context, 'Đang tải "${t.title}"…');
            final e = await store.download(t);
            if (e != null && context.mounted) showToast(context, 'Không tải được: $e');
          },
          icon: PhosphorIcon(PhosphorIconsDuotone.downloadSimple, size: 26, color: cs.onSurface),
        );
      },
    );
  }
}

/// Nút lưu vào thư viện riêng.
class SaveButton extends StatelessWidget {
  const SaveButton(this.t, {super.key});
  final Track t;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final store = MusicStore.instance;
    return Select<bool>(
      listenable: store,
      select: () => store.isSaved(t.key),
      builder: (context, on) {
        return IconButton(
          tooltip: on ? 'Bỏ khỏi thư viện' : 'Lưu vào thư viện riêng',
          onPressed: () {
            if (on) {
              store.unsave(t.key);
            } else {
              store.save(t);
              showToast(context, 'Đã lưu vào thư viện riêng.');
            }
          },
          icon: PhosphorIcon(PhosphorIconsDuotone.bookmarkSimple,
              size: 26, color: on ? Lux.thread : cs.onSurface, duotoneSecondaryOpacity: on ? 1 : 0.2),
        );
      },
    );
  }
}

/// Một dòng bài hát: ảnh bìa, tên, nghệ sĩ + nhãn nguồn, nút lưu / tải / menu.
class TrackTile extends StatelessWidget {
  const TrackTile({
    super.key,
    required this.t,
    required this.onTap,
    this.showSave = false,
    this.onRemove,
    this.removeLabel = 'Xóa khỏi danh sách này',
  });

  final Track t;
  final VoidCallback onTap;
  final bool showSave;
  final VoidCallback? onRemove;
  final String removeLabel;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final src = musicSrc(t.source);
    return Select<(bool, bool)>(
      listenable: MusicPlayer.instance,
      select: () {
        final p = MusicPlayer.instance;
        final on = p.current?.key == t.key;
        return (on, on && p.playing);
      },
      builder: (context, state) {
        final (on, playing) = state;
        return InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(14),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
            child: Row(
              children: [
                Stack(
                  alignment: Alignment.center,
                  children: [
                    TrackCover(t),
                    if (playing)
                      Container(
                        width: 46,
                        height: 46,
                        decoration: BoxDecoration(
                          color: Colors.black.withValues(alpha: 0.45),
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: const PhosphorIcon(PhosphorIconsDuotone.waveform, color: Colors.white, size: 26),
                      ),
                  ],
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(t.title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.w700,
                              color: on ? Lux.accentText(Lux.isDark(context)) : cs.onSurface)),
                      const SizedBox(height: 2),
                      Row(
                        children: [
                          PhosphorIcon(src.icon, size: 14, color: src.color),
                          const SizedBox(width: 4),
                          Expanded(
                            child: Text(
                              t.artist.isEmpty ? src.name : '${t.artist} · ${src.name}',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                  fontSize: 13, color: cs.onSurface.withValues(alpha: 0.65)),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
                if (showSave) SaveButton(t),
                DlButton(t),
                IconButton(
                  tooltip: 'Thêm',
                  onPressed: () => trackMenu(context, t, onRemove: onRemove, removeLabel: removeLabel),
                  icon: PhosphorIcon(PhosphorIconsDuotone.dotsThreeVertical, size: 26, color: cs.onSurface),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}

/// Menu của một bài.
void trackMenu(BuildContext context, Track t,
    {VoidCallback? onRemove, String removeLabel = 'Xóa khỏi danh sách này'}) {
  final store = MusicStore.instance;
  showNeoMenu(context, [
    NeoMenuItem('Thông tin bài', PhosphorIconsDuotone.info, () => showTrackInfo(context, t)),
    NeoMenuItem('Phát tiếp', PhosphorIconsDuotone.queue, () {
      MusicPlayer.instance.enqueue(t);
      showToast(context, 'Đã thêm vào hàng đợi.');
    }),
    NeoMenuItem('Thêm vào danh sách phát', PhosphorIconsDuotone.listPlus,
        () => pickPlaylist(context, t)),
    if (!store.isSaved(t.key))
      NeoMenuItem('Lưu vào thư viện riêng', PhosphorIconsDuotone.bookmarkSimple, () {
        store.save(t);
        showToast(context, 'Đã lưu vào thư viện riêng.');
      })
    else
      NeoMenuItem('Bỏ khỏi thư viện riêng', PhosphorIconsDuotone.bookmarkSimple, () => store.unsave(t.key)),
    if (onRemove != null) NeoMenuItem(removeLabel, PhosphorIconsDuotone.minusCircle, onRemove),
    if (t.hasFile && t.source != 'local')
      NeoMenuItem('Xóa tệp đã tải', PhosphorIconsDuotone.trash, () => store.deleteFile(t),
          color: Colors.redAccent),
  ]);
}

/// Bảng thông tin bài: bìa, nghệ sĩ, album, độ dài, thông tin thêm của nền tảng.
Future<void> showTrackInfo(BuildContext context, Track t) {
  final more = PlatformApi.details(t).catchError((Object _) => <String, String>{});
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    showDragHandle: true,
    builder: (ctx) {
      final src = musicSrc(t.source);
      final url = t.webUrl;
      Widget row(String k, String v) => Padding(
            padding: const EdgeInsets.symmetric(vertical: 4),
            child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              SizedBox(width: 110, child: Text(k, style: const TextStyle(fontWeight: FontWeight.w700))),
              Expanded(child: Text(v)),
            ]),
          );
      return SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(22, 0, 22, 24),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          TrackCover(t, size: 160),
          const SizedBox(height: 12),
          Text(t.title,
              textAlign: TextAlign.center,
              style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w900)),
          const SizedBox(height: 12),
          if (t.artist.isNotEmpty) row('Nghệ sĩ', t.artist),
          if (t.album.isNotEmpty) row('Album', t.album),
          if (t.durationMs > 0) row('Độ dài', fmtDur(Duration(milliseconds: t.durationMs))),
          row('Nguồn', src.name),
          for (final e in t.extra.entries) row(e.key, e.value),
          FutureBuilder<Map<String, String>>(
            future: more,
            builder: (_, s) => Column(children: [
              for (final e in (s.data ?? const <String, String>{}).entries) row(e.key, e.value),
            ]),
          ),
          if (url.isNotEmpty)
            TextButton.icon(
              onPressed: () => launchUrl(Uri.parse(url), mode: LaunchMode.externalApplication),
              icon: const PhosphorIcon(PhosphorIconsDuotone.arrowSquareOut),
              label: Text('Mở trên ${src.name}'),
            ),
        ]),
      );
    },
  );
}

/// Chọn danh sách phát của mình để thêm bài vào (hoặc tạo mới).
Future<void> pickPlaylist(BuildContext context, Track t) async {
  final store = MusicStore.instance;
  final mine = store.playlists.where((p) => p.mine).toList();
  final r = await showDialog<String>(
    context: context,
    builder: (ctx) => SimpleDialog(
      title: const Text('Thêm vào danh sách phát'),
      children: [
        for (final p in mine)
          SimpleDialogOption(
            onPressed: () => Navigator.pop(ctx, p.id),
            child: Text(p.name, style: const TextStyle(fontSize: 16)),
          ),
        SimpleDialogOption(
          onPressed: () => Navigator.pop(ctx, '__new'),
          child: const Row(children: [
            PhosphorIcon(PhosphorIconsDuotone.plus),
            SizedBox(width: 8),
            Text('Danh sách mới', style: TextStyle(fontSize: 16)),
          ]),
        ),
      ],
    ),
  );
  if (r == null) return;
  MusicPlaylist? p;
  if (r == '__new') {
    if (!context.mounted) return;
    final name = await askText(context, 'Tên danh sách phát', '');
    if (name == null) return;
    p = store.createPlaylist(name);
  } else {
    p = mine.firstWhere((x) => x.id == r);
  }
  store.addToPlaylist(p, t);
  if (context.mounted) showToast(context, 'Đã thêm vào "${p.name}".');
}

/// Hộp nhập một dòng chữ.
Future<String?> askText(BuildContext context, String title, String initial,
    {String hint = ''}) async {
  final c = TextEditingController(text: initial);
  final r = await showDialog<String>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: Text(title),
      content: TextField(
        controller: c,
        autofocus: true,
        style: const TextStyle(fontSize: 16),
        decoration: InputDecoration(hintText: hint),
        onSubmitted: (v) => Navigator.pop(ctx, v),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Hủy')),
        TextButton(onPressed: () => Navigator.pop(ctx, c.text), child: const Text('Xong')),
      ],
    ),
  );
  c.dispose();
  return r;
}

/// Thanh phát nhỏ ở đáy màn Music.
class MiniPlayer extends StatelessWidget {
  const MiniPlayer({super.key, this.onTap});

  /// Bấm vào thanh: mặc định mở màn đang phát; mục YouTube mở trang xem.
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final p = MusicPlayer.instance;
    // Lớp vẽ riêng: thanh tiến độ nhích không làm vẽ lại cả trang phía sau.
    return RepaintBoundary(child: ListenableBuilder(
      listenable: p,
      builder: (context, _) {
        final t = p.current;
        if (t == null) return const SizedBox.shrink();
        final frac = p.duration.inMilliseconds > 0
            ? (p.position.inMilliseconds / p.duration.inMilliseconds).clamp(0.0, 1.0)
            : 0.0;
        // Vuốt ngang để tắt và cất thanh nhạc.
        return Dismissible(
          key: ValueKey('mini-${p.openSerial}'),
          confirmDismiss: (_) async {
            await p.stop();
            return false;
          },
          child: GestureDetector(
          // Bài nhúng đã có khung phát ngay phía trên, bấm vào thanh thì xem thông tin bài.
          onTap: onTap ?? () => p.embed ? showTrackInfo(context, t) : showNowPlaying(context),
          child: GlassBox(
            radius: 22,
            blur: 0,
            padding: const EdgeInsets.fromLTRB(8, 6, 4, 6),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Row(
                  children: [
                    TrackCover(t, size: 44),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(p.embed && p.embedTitle.isNotEmpty ? p.embedTitle : t.title,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w800)),
                          Text(
                            p.error.isNotEmpty
                                ? p.error
                                : p.loading
                                    ? 'Đang chuẩn bị…'
                                    : p.embed && p.embedArtist.isNotEmpty
                                        ? p.embedArtist
                                        : (t.artist.isEmpty ? musicSrc(t.source).name : t.artist),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                                fontSize: 12.5,
                                color: p.error.isNotEmpty
                                    ? Colors.redAccent
                                    : cs.onSurface.withValues(alpha: 0.65)),
                          ),
                        ],
                      ),
                    ),
                    IconButton(
                      onPressed: p.prev,
                      icon: PhosphorIcon(PhosphorIconsDuotone.skipBack, size: 30, color: cs.onSurface),
                    ),
                    p.loading
                        ? const Padding(
                            padding: EdgeInsets.all(12),
                            child: SizedBox(
                                width: 24,
                                height: 24,
                                child: CircularProgressIndicator(strokeWidth: 3)),
                          )
                        : LuxRoundButton(
                            p.playing ? PhosphorIconsDuotone.pause : PhosphorIconsDuotone.play,
                            black: true,
                            size: 40,
                            iconSize: 20,
                            onTap: p.toggle,
                          ),
                    IconButton(
                      onPressed: p.next,
                      icon: PhosphorIcon(PhosphorIconsDuotone.skipForward, size: 30, color: cs.onSurface),
                    ),
                  ],
                ),
                const SizedBox(height: 4),
                ClipRRect(
                  borderRadius: BorderRadius.circular(3),
                  child: LinearProgressIndicator(
                    value: frac,
                    minHeight: 3,
                    backgroundColor: cs.onSurface.withValues(alpha: 0.12),
                  ),
                ),
              ],
            ),
          ),
        ));
      },
    ));
  }
}

/// Những thứ làm thay đổi bố cục màn "đang phát". Vị trí bài không nằm ở đây, nên nhịp chạy
/// nhạc chỉ vẽ lại thanh tua chứ không vẽ lại cả màn.
Object npLayoutKey() {
  final p = MusicPlayer.instance;
  final t = p.current;
  final c = p.videoCtl;
  return (
    (t, t?.title, t?.artist, t?.cover, p.index, p.queue.length),
    (p.loading, p.playing, p.error, p.note, p.step, p.shuffle, p.repeat),
    (p.video, p.hasVideo, c, c?.value.aspectRatio, p.muxList.length, p.qIdx),
  );
}

/// Phần thanh tua: tự nghe trình phát, giữ vị trí đang kéo, vẽ thành lớp riêng.
class SeekArea extends StatefulWidget {
  const SeekArea({super.key, required this.builder, this.onSeeked});
  final Widget Function(BuildContext context, double pos, double max,
      ValueChanged<double>? onChanged, ValueChanged<double> onChangeEnd) builder;
  final VoidCallback? onSeeked;

  @override
  State<SeekArea> createState() => _SeekAreaState();
}

class _SeekAreaState extends State<SeekArea> {
  double? _drag;

  @override
  Widget build(BuildContext context) {
    final p = MusicPlayer.instance;
    return RepaintBoundary(
      child: ListenableBuilder(
        listenable: p,
        builder: (context, _) {
          final total = p.duration.inMilliseconds.toDouble();
          final max = total <= 0 ? 1.0 : total;
          final pos = (_drag ?? p.position.inMilliseconds.toDouble()).clamp(0.0, max).toDouble();
          return widget.builder(
            context,
            pos,
            max,
            total <= 0 ? null : (v) => setState(() => _drag = v),
            (v) {
              p.seek(Duration(milliseconds: v.round()));
              setState(() => _drag = null);
              widget.onSeeked?.call();
            },
          );
        },
      ),
    );
  }
}

Future<void> showNowPlaying(BuildContext context) {
  return showModalBottomSheet<void>(
    context: context,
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
  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final p = MusicPlayer.instance;
    return Select<Object>(
      listenable: p,
      select: npLayoutKey,
      builder: (context, _) {
        final t = p.current;
        if (t == null) {
          return const SizedBox(height: 120);
        }
        final w = MediaQuery.sizeOf(context).width;
        return Container(
          decoration: BoxDecoration(
            color: Theme.of(context).scaffoldBackgroundColor,
            borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
          ),
          padding: const EdgeInsets.fromLTRB(22, 10, 22, 22),
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  width: 44,
                  height: 5,
                  decoration: BoxDecoration(
                      color: cs.onSurface.withValues(alpha: 0.25), borderRadius: BorderRadius.circular(3)),
                ),
                const SizedBox(height: 18),
                TrackCover(t, size: (w - 90).clamp(180.0, 320.0)),
                const SizedBox(height: 18),
                Text(t.title,
                    textAlign: TextAlign.center,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w800)),
                const SizedBox(height: 4),
                Text(t.artist.isEmpty ? musicSrc(t.source).name : '${t.artist} · ${musicSrc(t.source).name}',
                    textAlign: TextAlign.center,
                    style: TextStyle(fontSize: 15, color: cs.onSurface.withValues(alpha: 0.65))),
                if (p.error.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.only(top: 8),
                    child: Text(p.error,
                        textAlign: TextAlign.center,
                        style: const TextStyle(color: Colors.redAccent, fontSize: 14)),
                  ),
                const SizedBox(height: 10),
                SeekArea(
                  builder: (context, pos, max, onChanged, onChangeEnd) => Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Slider(value: pos, max: max, onChanged: onChanged, onChangeEnd: onChangeEnd),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Text(fmtDur(Duration(milliseconds: pos.round())), style: const TextStyle(fontSize: 13)),
                          Text(fmtDur(p.duration), style: const TextStyle(fontSize: 13)),
                        ],
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 6),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                  children: [
                    IconButton(
                      onPressed: p.toggleShuffle,
                      icon: PhosphorIcon(PhosphorIconsDuotone.shuffle,
                          size: 28,
                          color: p.shuffle ? Lux.accentText(Lux.isDark(context)) : cs.onSurface.withValues(alpha: 0.6),
                          duotoneSecondaryOpacity: p.shuffle ? 1 : 0.2),
                    ),
                    IconButton(
                        onPressed: p.prev,
                        icon: PhosphorIcon(PhosphorIconsDuotone.skipBack, size: 40, color: cs.onSurface)),
                    p.loading
                        ? const Padding(
                            padding: EdgeInsets.all(14),
                            child: SizedBox(
                                width: 34, height: 34, child: CircularProgressIndicator(strokeWidth: 3.5)),
                          )
                        : LuxRoundButton(
                            p.playing ? PhosphorIconsDuotone.pause : PhosphorIconsDuotone.play,
                            black: true,
                            size: 64,
                            iconSize: 30,
                            onTap: p.toggle,
                          ),
                    IconButton(
                        onPressed: p.next,
                        icon: PhosphorIcon(PhosphorIconsDuotone.skipForward, size: 40, color: cs.onSurface)),
                    IconButton(
                      onPressed: p.cycleRepeat,
                      icon: PhosphorIcon(p.repeat == 2 ? PhosphorIconsDuotone.repeatOnce : PhosphorIconsDuotone.repeat,
                          size: 28,
                          color: p.repeat == 0
                              ? cs.onSurface.withValues(alpha: 0.6)
                              : Lux.accentText(Lux.isDark(context)),
                          duotoneSecondaryOpacity: p.repeat == 0 ? 0.2 : 1),
                    ),
                  ],
                ),
                const SizedBox(height: 4),
                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    SaveButton(t),
                    const SizedBox(width: 18),
                    DlButton(t),
                    const SizedBox(width: 18),
                    IconButton(
                      tooltip: 'Thêm vào danh sách phát',
                      onPressed: () => pickPlaylist(context, t),
                      icon: PhosphorIcon(PhosphorIconsDuotone.listPlus, size: 28, color: cs.onSurface),
                    ),
                    const SizedBox(width: 18),
                    IconButton(
                      tooltip: 'Tắt trình phát',
                      onPressed: () {
                        p.stop();
                        Navigator.pop(context);
                      },
                      icon: PhosphorIcon(PhosphorIconsDuotone.stopCircle, size: 28, color: cs.onSurface),
                    ),
                  ],
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}

/// Ảnh bìa một danh sách phát: mẫu, ảnh nhập từ máy, hoặc bìa bài đầu tiên.
class PlaylistCover extends StatelessWidget {
  const PlaylistCover(this.pl, {super.key, this.size = 46});
  final MusicPlaylist pl;
  final double size;

  @override
  Widget build(BuildContext context) {
    final list = MusicStore.instance.tracksOf(pl);
    final Widget? original = list.isEmpty || list.first.cover.isEmpty ? null : TrackCover(list.first, size: size);
    final color = pl.mine ? Theme.of(context).colorScheme.primary : musicSrc(pl.source).color;
    final plain = original ??
        ColoredBox(
          color: color.withValues(alpha: 0.2),
          child: Center(
              child: PhosphorIcon(pl.mine ? PhosphorIconsDuotone.queue : musicSrc(pl.source).icon,
                  color: color, size: size * 0.5)),
        );
    Widget child = plain;
    if (CoverTemplate.isTemplate(pl.cover)) {
      child = CoverTemplate(pl.cover, original: original);
    } else if (pl.cover.startsWith('f:')) {
      child = Image.file(File(pl.cover.substring(2)),
          fit: BoxFit.cover,
          cacheWidth: (size * MediaQuery.devicePixelRatioOf(context) * 1.5).round(),
          errorBuilder: (_, __, ___) => plain);
    }
    return ClipRRect(
      borderRadius: BorderRadius.circular(size * 0.22),
      child: SizedBox(width: size, height: size, child: child),
    );
  }
}

/// Mở bảng đổi ảnh bìa cho một danh sách phát.
Future<void> pickPlaylistCover(BuildContext context, MusicPlaylist pl) async {
  final list = MusicStore.instance.tracksOf(pl);
  final r = await showCoverPicker(context,
      original: list.isEmpty || list.first.cover.isEmpty ? null : TrackCover(list.first, size: 90),
      current: pl.cover);
  if (r == null) return;
  if (r != 'import') {
    MusicStore.instance.setCover(pl, r);
    return;
  }
  try {
    final f = await importCoverImage('music_cov');
    if (f != null) MusicStore.instance.setCover(pl, f);
  } catch (_) {
    if (context.mounted) showToast(context, 'Không đặt được ảnh bìa này.');
  }
}
