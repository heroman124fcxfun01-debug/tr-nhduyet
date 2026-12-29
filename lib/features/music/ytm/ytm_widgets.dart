/// Mảnh giao diện dùng chung của mục Nhạc: ảnh bìa, dòng bài hát, ô vuông, hàng trượt ngang, ô giữ chỗ
/// lúc đang tải, menu của một bài và các việc cần đăng nhập.
library;

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:phosphor_flutter/phosphor_flutter.dart';

import '../../../core/theme/lux.dart';
import '../../../core/toast.dart';
import '../../../core/widgets/floating_nav.dart' show kTopButton;
import '../../../core/widgets/glass.dart';
import '../../../core/widgets/lux_widgets.dart';
import '../../../core/widgets/pane_look.dart';
import '../../../core/widgets/neo_controls.dart';
import '../../macro/youtube/yt_account.dart';
import '../../macro/youtube/yt_login_page.dart';
import '../../macro/youtube/yt_tools.dart';
import '../music_widgets.dart' show askText;
import 'osu_style.dart';
import 'ytm_look.dart';
import 'ytm_models.dart';
import 'ytm_nav.dart';
import 'ytm_player.dart';
import 'ytm_session.dart';
import 'ytm_store.dart';

String ytmTime(Duration d) {
  final s = d.inSeconds < 0 ? 0 : d.inSeconds;
  final h = s ~/ 3600;
  final m = s % 3600 ~/ 60;
  final sec = '${s % 60}'.padLeft(2, '0');
  return h > 0 ? '$h:${'$m'.padLeft(2, '0')}:$sec' : '$m:$sec';
}

/// Ảnh bìa (hoặc ảnh tròn của nghệ sĩ), hiện mờ dần khi tải xong.
/// Đầu trang mục Nhạc: nút về (nếu có), viên tìm kiếm dài mảnh, nút lọc / cài đặt.
class YtmTopBar extends StatelessWidget {
  const YtmTopBar(
      {super.key,
      required this.field,
      required this.onMenu,
      this.onBack,
      this.onLibrary,
      this.inLibrary = false,
      this.onDark,
      this.onDarkHold,
      this.dark = false,
      this.onLocal,
      this.inLocal = false});
  final Widget field;
  final VoidCallback onMenu;
  final VoidCallback? onBack;

  /// Nút riêng mở bộ sưu tập nhạc ([inLibrary]: đang ở đó, bấm để về).
  final VoidCallback? onLibrary;
  final bool inLibrary;

  /// Nút mặt trăng đổi sáng / tối (giữ lâu: bảng phong cách) và nút nhạc trên máy.
  /// Trang nào không truyền thì không hiện.
  final VoidCallback? onDark;
  final VoidCallback? onDarkHold;
  final bool dark;
  final VoidCallback? onLocal;
  final bool inLocal;

  @override
  Widget build(BuildContext context) {
    Theme.of(context);
    if (Osu.on) {
      return Padding(
        padding: const EdgeInsets.fromLTRB(12, 6, 12, 8),
        child: Row(children: [
          if (onBack != null) ...[
            OsuRound(PhosphorIconsDuotone.arrowLeft, label: 'Về', size: kTopButton, onTap: onBack),
            const SizedBox(width: 8),
          ],
          Expanded(
            child: Container(
              height: kTopButton,
              padding: const EdgeInsets.symmetric(horizontal: 12),
              decoration: osuCard(kTopButton / 2),
              child: field,
            ),
          ),
          if (onDark != null) ...[
            const SizedBox(width: 7),
            GestureDetector(
              onLongPress: onDarkHold,
              child: OsuRound(PhosphorIconsDuotone.moon, label: 'Sáng / tối', size: kTopButton, lit: dark, onTap: onDark),
            ),
          ],
          if (onLocal != null) ...[
            const SizedBox(width: 7),
            OsuRound(PhosphorIconsDuotone.fileAudio, label: 'Nhạc trên máy', size: kTopButton, lit: inLocal, onTap: onLocal),
          ],
          if (onLibrary != null) ...[
            const SizedBox(width: 7),
            OsuRound(PhosphorIconsDuotone.books, label: 'Bộ sưu tập nhạc', size: kTopButton, lit: inLibrary, onTap: onLibrary),
          ],
          const SizedBox(width: 7),
          OsuRound(PhosphorIconsDuotone.slidersHorizontal, label: 'Lọc và cài đặt', size: kTopButton, onTap: onMenu),
        ]),
      );
    }
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 4, 12, 8),
      child: Row(
        children: [
          if (onBack != null) ...[
            LuxRoundButton(PhosphorIconsDuotone.arrowLeft, size: 31, iconSize: 15, onTap: onBack),
            const SizedBox(width: 8),
          ],
          Expanded(
            child: GlassBox(
              height: 34,
              radius: 99,
              blur: 0,
              padding: const EdgeInsets.symmetric(horizontal: 12),
              child: field,
            ),
          ),
          if (onDark != null) ...[
            const SizedBox(width: 7),
            GestureDetector(
              onLongPress: onDarkHold,
              child: LuxRoundButton(PhosphorIconsDuotone.moon, size: 31, iconSize: 15, black: dark, onTap: onDark),
            ),
          ],
          if (onLocal != null) ...[
            const SizedBox(width: 7),
            Tooltip(
              message: 'Nhạc trên máy',
              child: LuxRoundButton(PhosphorIconsDuotone.fileAudio,
                  size: 31, iconSize: 15, black: inLocal, onTap: onLocal),
            ),
          ],
          if (onLibrary != null) ...[
            const SizedBox(width: 7),
            Tooltip(
              message: 'Bộ sưu tập nhạc',
              child: LuxRoundButton(PhosphorIconsDuotone.books,
                  size: 31, iconSize: 15, black: inLibrary, onTap: onLibrary),
            ),
          ],
          const SizedBox(width: 7),
          Tooltip(
            message: 'Lọc và cài đặt',
            child: LuxRoundButton(PhosphorIconsDuotone.slidersHorizontal, size: 31, iconSize: 15, onTap: onMenu),
          ),
        ],
      ),
    );
  }
}

/// Thanh phát nhỏ nằm trong khung kính ở đáy (chỗ dock), cạnh nút tròn: ảnh tròn có vòng tiến độ, tên bài,
/// nút phát / dừng và bài sau. Vuốt ngang để tắt, chạm để mở màn đang phát.
class MiniCapsule extends StatelessWidget {
  const MiniCapsule({
    super.key,
    required this.art,
    required this.ring,
    required this.title,
    required this.sub,
    required this.playing,
    required this.busy,
    required this.onToggle,
    required this.onPrev,
    required this.onNext,
    required this.onTap,
    required this.onDismiss,
    this.alert = false,
  });

  /// Ảnh bìa 30×30 (sẽ cắt tròn).
  final Widget art;

  /// Vòng tiến độ quanh ảnh.
  final Widget ring;
  final String title;
  final String sub;
  final bool alert;
  final bool playing;
  final bool busy;
  final VoidCallback onToggle;
  final VoidCallback onPrev;
  final VoidCallback onNext;
  final VoidCallback onTap;
  final VoidCallback onDismiss;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Dismissible(
      key: const ValueKey('mini-capsule'),
      confirmDismiss: (_) async {
        onDismiss();
        return false;
      },
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: Row(
          children: [
            const SizedBox(width: 2),
            SizedBox(
              width: 36,
              height: 36,
              child: Stack(
                alignment: Alignment.center,
                children: [
                  Positioned.fill(child: RepaintBoundary(child: ring)),
                  ClipOval(child: SizedBox(width: 30, height: 30, child: art)),
                ],
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontSize: 13.5, height: 1.25, fontWeight: FontWeight.w800)),
                  Text(sub,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                          fontSize: 12,
                          height: 1.3,
                          color: alert ? cs.error : cs.onSurface.withValues(alpha: 0.62))),
                ],
              ),
            ),
            const SizedBox(width: 4),
            _skip('Bài trước', PhosphorIconsDuotone.skipBack, onPrev, cs.onSurface),
            SizedBox(
              width: 33,
              height: 33,
              child: Center(
                child: busy
                    ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2.2))
                    : LuxRoundButton(playing ? PhosphorIconsDuotone.pause : PhosphorIconsDuotone.play,
                        black: true, size: 30, iconSize: 15, onTap: onToggle),
              ),
            ),
            _skip('Bài sau', PhosphorIconsDuotone.skipForward, onNext, cs.onSurface),
          ],
        ),
      ),
    );
  }

  Widget _skip(String label, PhosphorDuotoneIconData icon, VoidCallback onTap, Color color) => Semantics(
        button: true,
        label: label,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: onTap,
          child: SizedBox(width: 30, height: 45, child: Center(child: PhosphorIcon(icon, size: 19, color: color))),
        ),
      );
}

/// Vòng tiến độ mảnh quanh ảnh của [MiniCapsule].
class MiniRing extends StatelessWidget {
  const MiniRing(this.value, {super.key});
  final double value;

  @override
  Widget build(BuildContext context) => CircularProgressIndicator(
        value: value.clamp(0.0, 1.0),
        strokeWidth: 2,
        color: Lux.thread,
        backgroundColor: Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.12),
      );
}

class YtmArt extends StatelessWidget {
  const YtmArt(this.url, {super.key, this.size = 48, this.radius = 8, this.circle = false});

  final String url;
  final double size;
  final double radius;
  final bool circle;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final fallback = Container(
      width: size,
      height: size,
      color: cs.onSurface.withValues(alpha: 0.08),
      child: Center(
        child: PhosphorIcon(circle ? PhosphorIconsDuotone.user : PhosphorIconsDuotone.musicNotes,
            size: size * 0.42, color: cs.onSurface.withValues(alpha: 0.5)),
      ),
    );
    return ClipRRect(
      borderRadius: BorderRadius.circular(circle ? size : radius),
      child: url.isEmpty
          ? fallback
          : Image.network(
              url,
              width: size,
              height: size,
              fit: BoxFit.cover,
              // Giải mã đúng cỡ cần vẽ để cuộn không khựng.
              cacheHeight: (size * MediaQuery.devicePixelRatioOf(context)).round(),
              gaplessPlayback: true,
              frameBuilder: (_, child, frame, sync) => sync
                  ? child
                  : Stack(children: [
                      fallback,
                      AnimatedOpacity(
                          opacity: frame == null ? 0 : 1,
                          duration: const Duration(milliseconds: 220),
                          curve: Curves.easeOut,
                          child: child),
                    ]),
              errorBuilder: (_, __, ___) => fallback,
            ),
    );
  }
}

/// Một dòng bài hát.
class YtmSongTile extends StatelessWidget {
  const YtmSongTile(this.song,
      {super.key, required this.onTap, this.number, this.dense = false, this.onRemove, this.flat = false});

  /// Nằm trong khung chung: không có thẻ riêng, chỉ bài đang phát được tô.
  final bool flat;

  final SongItem song;
  final VoidCallback onTap;

  /// Số thứ tự thay cho ảnh (trang album).
  final int? number;
  final bool dense;
  final VoidCallback? onRemove;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final size = dense ? 38.0 : 42.0;
    return ListenableBuilder(
      listenable: YtmPlayer.i,
      builder: (context, _) {
        final on = YtmPlayer.i.current?.videoId == song.videoId;
        final black = on && Osu.on; // thẻ đen: chữ vàng
        final soft = black ? const Color(0xFFD8D0C0) : cs.onSurface.withValues(alpha: 0.62);
        final accent = black
            ? Lux.goldOnBlack
            : Osu.on
                ? Osu.pink
                : Lux.accentText(Lux.isDark(context));
        final sub = [
          if (song.premiumOnly) 'Premium',
          if (song.artistText.isNotEmpty) song.artistText,
          if (song.album?.name != null && !dense) song.album!.name,
        ].join(' • ');
        final row = InkWell(
          onTap: onTap,
          onLongPress: () => ytmSongMenu(context, song, onRemove: onRemove),
          borderRadius: BorderRadius.circular(12),
          child: Padding(
            padding: Osu.on
                ? const EdgeInsets.fromLTRB(7, 4, 10, 4)
                : EdgeInsets.fromLTRB(8, dense ? 4 : 6, 0, dense ? 4 : 6),
            child: Row(children: [
              if (number != null)
                SizedBox(
                    width: 34,
                    child: Center(
                        child: on
                            ? PhosphorIcon(PhosphorIconsDuotone.waveform, size: 20, color: accent)
                            : Text('$number', style: TextStyle(fontSize: 14, color: soft))))
              else
                Stack(children: [
                  ytmCover(song, size: size),
                  if (on)
                    Positioned.fill(
                      child: DecoratedBox(
                        decoration: BoxDecoration(
                            color: Colors.black.withValues(alpha: 0.45), borderRadius: BorderRadius.circular(8)),
                        child: const Center(
                            child: PhosphorIcon(PhosphorIconsDuotone.waveform, size: 22, color: Lux.goldOnBlack)),
                      ),
                    ),
                ]),
              const SizedBox(width: 10),
              Expanded(
                child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(song.title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(fontSize: 14, height: 1.25, fontWeight: FontWeight.w700, color: on ? accent : null)),
                  Text(sub,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(fontSize: 12, height: 1.25, color: soft)),
                ]),
              ),
              if (song.duration != null && (!dense || Osu.on))
                Padding(
                  padding: const EdgeInsets.only(left: 6),
                  child: Osu.on
                      ? OsuChip(ytmTime(song.duration!), on: on)
                      : Text(ytmTime(song.duration!), style: TextStyle(fontSize: 12, color: soft)),
                ),
              GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: () => ytmSongMenu(context, song, onRemove: onRemove),
                child: SizedBox(
                    width: 26,
                    height: 34,
                    child: Center(child: PhosphorIcon(PhosphorIconsDuotone.dotsThreeVertical, size: 15, color: soft))),
              ),
            ]),
          ),
        );
        if (!Osu.on) return row;
        if (flat) {
          if (!on) return row;
          return DecoratedBox(
              decoration: LuxDecoration(black: true, dark: Osu.dark, radius: 10, depth: 0, shadow: false), child: row);
        }
        return Padding(
          padding: const EdgeInsets.symmetric(horizontal: 2, vertical: 3),
          child: OsuSlant(on: on, child: row),
        );
      },
    );
  }
}

/// Mở một mục bất kỳ: bài thì phát (kèm đài), còn lại mở trang của nó.
void openYtmItem(BuildContext context, YtmItem item) {
  switch (item) {
    case SongItem s:
      unawaited(YtmPlayer.i.playSong(s));
    case AlbumItem a:
      YtmNav.i.push(YtmCollectionRoute(a.browseId, a.title, a.thumbnail));
    case ArtistItem r:
      YtmNav.i.push(YtmArtistRoute(r.browseId, r.title));
    case PlaylistItem p:
      // Đài tự động (RD..., trừ danh sách do YouTube Music soạn) không có trang: phát luôn.
      if (p.playlistId.startsWith('RD') && !p.playlistId.startsWith('RDCLAK')) {
        unawaited(YtmPlayer.i.playRadio(playlistId: p.playlistId, from: p.title));
      } else {
        YtmNav.i.push(YtmCollectionRoute(p.browseId, p.title, p.thumbnail));
      }
  }
}

String _caption(YtmItem item) => switch (item) {
      SongItem s => s.artistText,
      AlbumItem a => [if (a.type != null) a.type!, if (a.year != null) '${a.year}', a.artistText]
          .where((e) => e.isNotEmpty)
          .join(' • '),
      ArtistItem r => r.subtitle ?? 'Nghệ sĩ',
      PlaylistItem p => p.subtitle ?? 'Danh sách phát',
    };

/// Một ô vuông: ảnh, tên, dòng phụ.
class YtmCard extends StatelessWidget {
  const YtmCard(this.item, {super.key, this.size = 112, this.onTap, this.raised = false});

  /// Bìa và tên nằm chung một thẻ nổi khối (xem cột, lướt ngang). [size] là cạnh bìa.
  final bool raised;

  final YtmItem item;
  final double size;

  /// Thay cho việc mở mục (vd phát từ vị trí này trong danh sách).
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final soft = Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.62);
    final artist = item is ArtistItem;
    Widget caption(Widget child, double lines) =>
        raised ? SizedBox(height: MediaQuery.textScalerOf(context).scale(lines), child: child) : child;
    final card = SizedBox(
      width: size,
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: onTap ?? () => openYtmItem(context, item),
        onLongPress: item is SongItem ? () => ytmSongMenu(context, item as SongItem) : null,
        child: Column(
          crossAxisAlignment: artist ? CrossAxisAlignment.center : CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            ytmCover(item, size: size, radius: 8),
            const SizedBox(height: 6),
            caption(
                Text(item.title,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    textAlign: artist ? TextAlign.center : TextAlign.start,
                    style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, height: 1.25)),
                12.5 * 1.25 * 2 + 1),
            caption(
                Text(_caption(item),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontSize: 11, height: 1.3, color: soft)),
                11 * 1.3 + 1),
          ],
        ),
      ),
    );
    if (!raised) return card;
    return Container(
      padding: const EdgeInsets.all(6),
      decoration: luxRaised(Lux.isDark(context)),
      child: card,
    );
  }
}

/// Thẻ lớn kiểu osu!: ảnh tràn thẻ, tên nằm trên ảnh.
class OsuBigCard extends StatelessWidget {
  const OsuBigCard(this.item, {super.key});
  final YtmItem item;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 158,
      child: ClipRRect(
        borderRadius: BorderRadius.circular(12),
        child: Stack(fit: StackFit.expand, children: [
          FittedBox(fit: BoxFit.cover, clipBehavior: Clip.hardEdge, child: ytmCover(item, size: 158, radius: 0)),
          const DecoratedBox(
              decoration: BoxDecoration(
                  gradient: LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      colors: [Color(0x1012111A), Color(0x6612111A), Color(0xF212111A)]))),
          Padding(
            padding: const EdgeInsets.all(9),
            child: Column(mainAxisAlignment: MainAxisAlignment.end, crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(item.title,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontSize: 13, height: 1.2, fontWeight: FontWeight.w800, color: Colors.white)),
              const SizedBox(height: 4),
              Row(children: [
                const PhosphorIcon(PhosphorIconsDuotone.headphones, size: 13, color: Colors.white70),
                const SizedBox(width: 5),
                Expanded(
                    child: Text(_caption(item),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontSize: 11.5, color: Colors.white70))),
              ]),
            ]),
          ),
          Material(
            color: Colors.transparent,
            child: InkWell(
              onTap: () => openYtmItem(context, item),
              onLongPress: item is SongItem ? () => ytmSongMenu(context, item as SongItem) : null,
              child: DecoratedBox(
                  decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(12), border: Border.all(color: Lux.thread, width: 1.4))),
            ),
          ),
        ]),
      ),
    );
  }
}

/// Đầu đề một hàng, có "Xem thêm" nếu còn.
class YtmSectionTitle extends StatelessWidget {
  const YtmSectionTitle(this.title, {super.key, this.onMore});

  final String title;
  final VoidCallback? onMore;

  @override
  Widget build(BuildContext context) {
    Theme.of(context);
    final text = Text(title,
        maxLines: 2,
        overflow: TextOverflow.ellipsis,
        style: TextStyle(fontSize: Osu.on ? 17 : 16, fontWeight: Osu.on ? FontWeight.w800 : FontWeight.w900));
    return Padding(
      padding: const EdgeInsets.fromLTRB(14, 8, 8, 6),
      child: Row(children: [
        Expanded(
          child: Osu.on
              ? Row(children: [Flexible(child: text), const SizedBox(width: 10), const OsuMark()])
              : text,
        ),
        if (onMore != null) LuxButton(label: 'Xem thêm', height: 26, fontSize: 11.5, onTap: onMore),
      ]),
    );
  }
}

/// Một hàng của trang chủ / trang nghệ sĩ: nhiều bài hát thì xếp 4 dòng một cột, trượt ngang;
/// còn lại là các ô vuông trượt ngang.
class YtmShelf extends StatelessWidget {
  const YtmShelf(this.section, {super.key});

  final YtmSection section;

  @override
  Widget build(BuildContext context) {
    final more = section.more;
    final songs = section.items.whereType<SongItem>().toList();
    final grid = songs.length == section.items.length && songs.length > 2;
    // Nền trong suốt: mỗi hàng một khung trắng / đen để tên bài đọc được trên ảnh nền.
    return Framed(
        padding: const EdgeInsets.only(bottom: 10),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
      YtmSectionTitle(section.title,
          onMore: more == null ? null : () => YtmNav.i.push(YtmMoreRoute(section.title, more))),
      if (grid)
        // Mỗi lần vuốt sang đúng một cột, dừng giữa khung; không lộ mép cột bên cạnh.
        Builder(builder: (context) {
          const rows = 4;
          // Đủ chỗ cho ảnh 38 và hai dòng chữ ở cỡ chữ đang dùng.
          final text = MediaQuery.textScalerOf(context).scale(34) + 10;
          final h = text < 48 ? 48.0 : text;
          final per = songs.length < rows ? songs.length : rows;
          final pages = PageView.builder(
            key: PageStorageKey('ytm-shelf-${section.title}'),
            itemCount: (songs.length / rows).ceil(),
            itemBuilder: (_, col) => Column(children: [
              for (var i = col * rows; i < songs.length && i < (col + 1) * rows; i++)
                SizedBox(
                    height: h,
                    child: YtmSongTile(songs[i],
                        dense: true, flat: true, onTap: () => YtmPlayer.i.playSong(songs[i]))),
            ]),
          );
          final list = SizedBox(
              height: h * per, child: ClipRRect(borderRadius: BorderRadius.circular(8), child: pages));
          return Osu.on
              ? Padding(padding: const EdgeInsets.symmetric(horizontal: 10), child: OsuFrame(child: list))
              : Padding(padding: const EdgeInsets.symmetric(horizontal: 6), child: list);
        })
      else
        SizedBox(
          height: Osu.on && section.items.every((e) => e is! ArtistItem)
              ? 132
              : 112 + 6 + MediaQuery.textScalerOf(context).scale(48),
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 14),
            itemCount: section.items.length,
            separatorBuilder: (_, __) => const SizedBox(width: 10),
            itemBuilder: (_, i) => Osu.on && section.items.every((e) => e is! ArtistItem)
                ? OsuBigCard(section.items[i])
                : YtmCard(section.items[i]),
          ),
        ),
    ]));
  }
}

/// Ô giữ chỗ nhấp nháy nhẹ trong lúc đang tải (thay cho vòng xoay giữa trang).
class YtmSkeleton extends StatefulWidget {
  const YtmSkeleton({super.key, this.rows = 7});

  final int rows;

  @override
  State<YtmSkeleton> createState() => _YtmSkeletonState();
}

class _YtmSkeletonState extends State<YtmSkeleton> with SingleTickerProviderStateMixin {
  late final AnimationController _c =
      AnimationController(vsync: this, duration: const Duration(milliseconds: 900))..repeat(reverse: true);

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final ink = Theme.of(context).colorScheme.onSurface;
    Widget bar(double w, double h) => Container(
          width: w,
          height: h,
          decoration: BoxDecoration(color: ink.withValues(alpha: 0.10), borderRadius: BorderRadius.circular(7)),
        );
    return FadeTransition(
      opacity: Tween<double>(begin: 0.45, end: 1).animate(CurvedAnimation(parent: _c, curve: Curves.easeInOut)),
      child: RepaintBoundary(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(14, 8, 14, 0),
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
            for (var i = 0; i < widget.rows; i++)
              Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: Row(children: [
                  bar(50, 50),
                  const SizedBox(width: 12),
                  Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    bar(i.isEven ? 190 : 150, 13),
                    const SizedBox(height: 8),
                    bar(i.isEven ? 110 : 130, 10),
                  ]),
                ]),
              ),
          ]),
        ),
      ),
    );
  }
}

/// Báo lỗi kèm nút thử lại.
class YtmError extends StatelessWidget {
  const YtmError(this.message, {super.key, this.onRetry});

  final String message;
  final VoidCallback? onRetry;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.all(28),
      child: Center(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Text(message,
              textAlign: TextAlign.center,
              style: TextStyle(
                  fontSize: 14.5,
                  height: 1.45,
                  color: Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.75))),
          if (onRetry != null) ...[
            const SizedBox(height: 14),
            LuxButton(label: 'Thử lại', icon: PhosphorIconsDuotone.arrowClockwise, black: true, onTap: onRetry),
          ],
        ]),
      ),
    );
  }
}

// ---------------------------------------------------------------- việc cần tài khoản

/// Đăng nhập Google (dùng chung phiên với trình duyệt của app) rồi tải thư viện.
Future<void> ytmSignIn(BuildContext context) async {
  if (await YtmSession.i.signedIn()) {
    await YtmStore.i.refreshSession();
    unawaited(YtmStore.i.loadLibrary(force: true));
    return;
  }
  if (!context.mounted) return;
  final r = await Navigator.of(context, rootNavigator: true)
      .push<YtLoginResult>(MaterialPageRoute(builder: (_) => const YtLoginPage()));
  if (r != null && r.signedIn) {
    YtAccount.i.changed();
    await YtmStore.i.refreshSession();
    unawaited(YtmStore.i.loadLibrary(force: true));
    return;
  }
  if (r != null && context.mounted) {
    showToast(context, r.rejected ? 'Google không cho đăng nhập trong app.' : 'Chưa đăng nhập được.');
  }
}

Future<bool> _needAccount(BuildContext context) async {
  if (await YtmSession.i.signedIn()) return false;
  if (context.mounted) showToast(context, 'Đăng nhập YouTube Music (mục Thư viện) để làm việc này.');
  return true;
}

Future<void> ytmToggleLike(BuildContext context, SongItem song) async {
  if (await _needAccount(context)) return;
  final on = !YtmStore.i.liked.contains(song.videoId);
  try {
    await YtmStore.i.setLiked(song, on);
    if (context.mounted) showToast(context, on ? 'Đã thêm vào Nhạc đã thích.' : 'Đã bỏ khỏi Nhạc đã thích.');
  } catch (e) {
    if (context.mounted) showToast(context, YtmStore.message(e));
  }
}

/// Chọn một playlist của mình (hoặc tạo mới) rồi thêm bài vào.
Future<void> ytmAddToPlaylist(BuildContext context, SongItem song) async {
  if (await _needAccount(context)) return;
  unawaited(YtmStore.i.loadLibrary());
  if (!context.mounted) return;
  final picked = await showModalBottomSheet<String>(
    context: context,
    backgroundColor: Theme.of(context).scaffoldBackgroundColor,
    showDragHandle: true,
    builder: (ctx) => ListenableBuilder(
      listenable: YtmStore.i,
      builder: (ctx, _) {
        final st = YtmStore.i;
        return ListView(shrinkWrap: true, padding: const EdgeInsets.only(bottom: 16), children: [
          ListTile(
            leading: const LuxIconTile(PhosphorIconsDuotone.plus),
            title: const Text('Tạo danh sách phát mới', style: TextStyle(fontWeight: FontWeight.w800)),
            onTap: () => Navigator.pop(ctx, ''),
          ),
          if (st.loadingLibrary && st.playlists.isEmpty) const YtmSkeleton(rows: 3),
          for (final p in st.playlists)
            ListTile(
              leading: YtmArt(p.thumbnail, size: 44),
              title: Text(p.title, maxLines: 1, overflow: TextOverflow.ellipsis),
              subtitle: p.subtitle == null ? null : Text(p.subtitle!, maxLines: 1, overflow: TextOverflow.ellipsis),
              onTap: () => Navigator.pop(ctx, p.playlistId),
            ),
        ]);
      },
    ),
  );
  if (picked == null || !context.mounted) return;
  try {
    if (picked.isEmpty) {
      final name = await askText(context, 'Tên danh sách phát', '');
      if (name == null || name.trim().isEmpty) return;
      await YtmStore.i.client.createPlaylist(name.trim(), song.videoId);
      if (context.mounted) showToast(context, 'Đã tạo "${name.trim()}" trong tài khoản.');
    } else {
      await YtmStore.i.client.addToPlaylist(picked, song.videoId);
      if (context.mounted) showToast(context, 'Đã thêm vào danh sách phát.');
    }
    unawaited(YtmStore.i.loadLibrary(force: true));
  } catch (e) {
    if (context.mounted) showToast(context, YtmStore.message(e));
  }
}

/// Menu của một bài hát.
void ytmSongMenu(BuildContext context, SongItem song, {VoidCallback? onRemove}) {
  final liked = YtmStore.i.liked.contains(song.videoId);
  final artist = song.artists.where((a) => a.id != null);
  final album = song.album;
  showNeoMenu(context, [
    NeoMenuItem('Phát kế tiếp', PhosphorIconsDuotone.playCircle, () => YtmPlayer.i.playNext(song)),
    NeoMenuItem('Thêm vào hàng đợi', PhosphorIconsDuotone.queue, () => YtmPlayer.i.addToQueue(song)),
    NeoMenuItem('Bắt đầu đài từ bài này', PhosphorIconsDuotone.broadcast, () => YtmPlayer.i.playSong(song)),
    NeoMenuItem(liked ? 'Bỏ thích' : 'Thích', PhosphorIconsDuotone.heart, () => ytmToggleLike(context, song),
        filled: liked),
    NeoMenuItem('Thêm vào danh sách phát', PhosphorIconsDuotone.listPlus, () => ytmAddToPlaylist(context, song)),
    NeoMenuItem('Tải về máy', PhosphorIconsDuotone.downloadSimple,
        () => YtTools.download(context, song.videoId, song.title)),
    if (artist.isNotEmpty)
      NeoMenuItem('Đến trang nghệ sĩ', PhosphorIconsDuotone.user,
          () => YtmNav.i.push(YtmArtistRoute(artist.first.id!, artist.first.name))),
    if (album != null && album.id != null)
      NeoMenuItem('Đến album', PhosphorIconsDuotone.vinylRecord,
          () => YtmNav.i.push(YtmCollectionRoute(album.id!, album.name, song.thumbnail))),
    if (onRemove != null) NeoMenuItem('Bỏ khỏi hàng đợi', PhosphorIconsDuotone.x, onRemove),
  ]);
}
