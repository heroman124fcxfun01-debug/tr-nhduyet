import 'dart:async';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../../core/theme/app_colors.dart';
import '../../core/theme/app_theme.dart';
import '../../core/widgets/glass.dart';
import '../../core/widgets/neo_components.dart';
import '../../core/widgets/neo_controls.dart';
import 'macro_models.dart';
import 'macro_store.dart';

/// Thanh tiêu đề có nút quay lại kiểu khối nổi.
class MacroHeader extends StatelessWidget {
  const MacroHeader({
    super.key,
    required this.title,
    this.subtitle,
    this.titleAction,
    this.actions = const [],
    this.showBack = true,
  });

  final String title;
  final String? subtitle;

  /// Nút nhỏ nằm ngay cạnh chữ tiêu đề.
  final Widget? titleAction;
  final List<Widget> actions;

  /// Tắt khi màn nằm thẳng trên thanh dock (không có màn trước để quay lại).
  final bool showBack;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(14, 10, 14, 8),
      child: Row(
        children: [
          if (showBack) ...[
            GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: () => Navigator.of(context).pop(),
              child: GlassBox(
                blur: 0,
                width: 40,
                height: 40,
                child: const Icon(Icons.arrow_back_ios_new_rounded, size: 17),
              ),
            ),
            const SizedBox(width: 10),
          ],
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Flexible(
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Text(title,
                            maxLines: 1,
                            style: TextStyle(
                                fontSize: showBack ? 18 : 26,
                                fontWeight: FontWeight.w900)),
                      ),
                    ),
                    if (titleAction != null) ...[
                      const SizedBox(width: 8),
                      titleAction!,
                    ],
                  ],
                ),
                if (subtitle != null)
                  Text(subtitle!,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                          fontSize: 12,
                          color: Theme.of(context).colorScheme.onSurfaceVariant)),
              ],
            ),
          ),
          for (final a in actions) ...[const SizedBox(width: 8), a],
        ],
      ),
    );
  }
}

/// Viên thuốc tìm kiếm dài, kèm nút bên phải (ví dụ bánh răng).
class MacroSearchPill extends StatelessWidget {
  const MacroSearchPill({
    super.key,
    required this.controller,
    required this.hint,
    this.onSubmitted,
    this.onChanged,
    this.trailing,
  });

  final TextEditingController controller;
  final String hint;
  final ValueChanged<String>? onSubmitted;
  final ValueChanged<String>? onChanged;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Row(
      children: [
        Expanded(
          child: GlassBox(
            blur: 0,
            height: 42,
            padding: const EdgeInsets.symmetric(horizontal: 14),
            child: Row(
              children: [
                Icon(Icons.search_rounded, size: 20, color: cs.onSurfaceVariant),
                const SizedBox(width: 8),
                Expanded(
                  child: TextField(
                    controller: controller,
                    textInputAction: TextInputAction.search,
                    style: const TextStyle(fontSize: 14),
                    decoration: InputDecoration(
                      isDense: true,
                      filled: false,
                      border: InputBorder.none,
                      enabledBorder: InputBorder.none,
                      focusedBorder: InputBorder.none,
                      contentPadding: EdgeInsets.zero,
                      hintText: hint,
                    ),
                    onChanged: onChanged,
                    onSubmitted: onSubmitted,
                  ),
                ),
                ValueListenableBuilder<TextEditingValue>(
                  valueListenable: controller,
                  builder: (context, value, _) => value.text.isEmpty
                      ? const SizedBox.shrink()
                      : GestureDetector(
                          behavior: HitTestBehavior.opaque,
                          onTap: () {
                            controller.clear();
                            onChanged?.call('');
                          },
                          child: Icon(Icons.close_rounded,
                              size: 18, color: cs.onSurfaceVariant),
                        ),
                ),
              ],
            ),
          ),
        ),
        if (trailing != null) ...[const SizedBox(width: 10), trailing!],
      ],
    );
  }
}

/// Viên chọn (tab nhỏ), dùng cho danh mục của một nguồn.
class MacroPill extends StatelessWidget {
  const MacroPill(
      {super.key, required this.label, required this.selected, required this.onTap});

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: GlassBox(
        blur: 0,
        tint: selected ? const Color(0xFFFFD66B) : null,
        padding: const EdgeInsets.symmetric(horizontal: 14),
        child: Text(label,
            style: TextStyle(
              fontSize: 12.5,
              fontWeight: FontWeight.w800,
              color: selected ? const Color(0xFF17130F) : null,
            )),
      ),
    );
  }
}

/// Ảnh bìa tải một lần rồi giữ trên máy, mở lại không phải tải lại.
class CoverProvider extends ImageProvider<CoverProvider> {
  const CoverProvider(this.url, this.referer);

  final String url;
  final String referer;

  @override
  Future<CoverProvider> obtainKey(ImageConfiguration configuration) =>
      SynchronousFuture<CoverProvider>(this);

  @override
  ImageStreamCompleter loadImage(CoverProvider key, ImageDecoderCallback decode) =>
      MultiFrameImageStreamCompleter(codec: _load(key, decode), scale: 1);

  Future<ui.Codec> _load(CoverProvider key, ImageDecoderCallback decode) async {
    try {
      final bytes = await MacroStore.instance.coverBytes(key.url, key.referer);
      return await decode(await ui.ImmutableBuffer.fromUint8List(bytes));
    } catch (_) {
      unawaited(MacroStore.instance.dropCover(key.url));
      // Không giữ lỗi trong bộ đệm ảnh để lần sau tải lại.
      scheduleMicrotask(() => PaintingBinding.instance.imageCache.evict(key));
      rethrow;
    }
  }

  @override
  bool operator ==(Object other) =>
      other is CoverProvider && other.url == url && other.referer == referer;

  @override
  int get hashCode => Object.hash(url, referer);
}

/// Ảnh bìa hoặc biểu tượng; lỗi thì hiện biểu tượng phim.
class CoverImage extends StatelessWidget {
  const CoverImage(this.url,
      {super.key, this.referer = '', this.width, this.height, this.radius = 8});

  final String url;
  final String referer;
  final double? width;
  final double? height;
  final double radius;

  @override
  Widget build(BuildContext context) {
    final fallback = ColoredBox(
      color: context.neo.secondaryPaper,
      child: const Center(child: Icon(Icons.movie_outlined)),
    );
    return Container(
      width: width,
      height: height,
      foregroundDecoration: BoxDecoration(
        borderRadius: BorderRadius.circular(radius),
        border: Border.all(color: context.neo.inkBorder, width: 1.3),
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(radius),
        child: url.startsWith('http')
            ? Image(
                image: ResizeImage(
                  CoverProvider(url, referer),
                  width: ((width ?? 180) * MediaQuery.devicePixelRatioOf(context))
                      .round(),
                ),
                fit: BoxFit.cover,
                errorBuilder: (_, __, ___) => fallback,
              )
            : url.startsWith('/')
                ? Image.file(
                    File(url),
                    fit: BoxFit.cover,
                    errorBuilder: (_, __, ___) => fallback,
                  )
                : fallback,
      ),
    );
  }
}

/// Dải tiến độ nhỏ dưới thẻ phim.
class ProgressStrip extends StatelessWidget {
  const ProgressStrip(this.value, {super.key, this.height = 4});

  final double value;
  final double height;

  @override
  Widget build(BuildContext context) {
    return ClipRRect(
      borderRadius: BorderRadius.circular(99),
      child: LinearProgressIndicator(
        value: value.clamp(0.0, 1.0).toDouble(),
        minHeight: height,
        color: AppColors.emeraldGreen,
        backgroundColor: context.neo.secondaryPaper,
      ),
    );
  }
}

/// Dòng chữ hướng dẫn ở giữa màn hình khi danh sách trống.
class EmptyHint extends StatelessWidget {
  const EmptyHint(this.text, {super.key, this.icon = Icons.movie_filter_outlined});

  final String text;
  final IconData icon;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 42, color: cs.onSurfaceVariant),
            const SizedBox(height: 12),
            Text(text,
                textAlign: TextAlign.center,
                style: TextStyle(color: cs.onSurfaceVariant, height: 1.4)),
          ],
        ),
      ),
    );
  }
}

/// Tên tập hiển thị gọn: "Tập 12" thành "12" cho vừa ô.
String shortEpisode(String title) {
  final t = title.trim();
  final m = RegExp(r'^(?:tập|tap|ep|episode|e)\s*0*(\d+)\s*$',
          caseSensitive: false)
      .firstMatch(t);
  return m != null ? m.group(1)! : t;
}

/// Thẻ phim trong tủ: ảnh bìa, tên, tập đang xem, thanh tiến độ.
class MovieCard extends StatelessWidget {
  const MovieCard({
    super.key,
    required this.item,
    required this.sourceName,
    required this.expired,
    required this.onTap,
    required this.onMenu,
  });

  final MovieItem item;
  final String sourceName;
  final bool expired;
  final VoidCallback onTap;
  final VoidCallback onMenu;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final ep = item.episodeCount > 0
        ? 'Tập ${item.episodeIndex + 1}/${item.episodeCount}'
        : (item.watching ? 'Tập ${item.episodeIndex + 1}' : 'Chưa xem');
    final time = item.positionMs > 0 && item.durationMs > 0
        ? ' · ${_clock(item.positionMs)} / ${_clock(item.durationMs)}'
        : '';
    return Padding(
      padding: const EdgeInsets.only(bottom: 7),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        onLongPress: onMenu,
        child: GlassBox(
          blur: 0,
          radius: 18,
          padding: const EdgeInsets.all(8),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              CoverImage(item.cover,
                  referer: MacroStore.instance.extOf(item)?.source ?? '',
                  width: 46,
                  height: 66,
                  radius: 12),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(item.title,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                  fontSize: 13, fontWeight: FontWeight.w800)),
                        ),
                        if (item.favorite)
                          const Padding(
                            padding: EdgeInsets.only(left: 4),
                            child: Icon(Icons.star_rounded,
                                size: 15, color: AppColors.amberGold),
                          ),
                      ],
                    ),
                    const SizedBox(height: 2),
                    Text('$ep$time',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                            fontSize: 11.5,
                            fontWeight: FontWeight.w700,
                            color: item.finished
                                ? AppColors.emeraldGreen
                                : cs.onSurface)),
                    const SizedBox(height: 1),
                    Row(
                      children: [
                        if (expired)
                          const Padding(
                            padding: EdgeInsets.only(right: 4),
                            child: Icon(Icons.error_outline_rounded,
                                size: 12, color: AppColors.coralRed),
                          ),
                        Expanded(
                          child: Text(expired ? kExpiredSource : sourceName,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                  fontSize: 10.5,
                                  color: expired
                                      ? AppColors.coralRed
                                      : cs.onSurfaceVariant)),
                        ),
                      ],
                    ),
                    const SizedBox(height: 6),
                    ProgressStrip(item.progress),
                  ],
                ),
              ),
              GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: onMenu,
                child: const Padding(
                  padding: EdgeInsets.fromLTRB(6, 6, 2, 6),
                  child: Icon(Icons.more_vert_rounded, size: 18),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  static String _clock(int ms) {
    final total = ms ~/ 1000;
    final h = total ~/ 3600;
    final m = (total % 3600) ~/ 60;
    final s = total % 60;
    String two(int v) => v.toString().padLeft(2, '0');
    return h > 0 ? '$h:${two(m)}:${two(s)}' : '${two(m)}:${two(s)}';
  }
}

/// Ô áp phích trong lưới duyệt nguồn.
class PosterTile extends StatelessWidget {
  const PosterTile({
    super.key,
    required this.item,
    required this.referer,
    required this.onTap,
  });

  final MovieItem item;
  final String referer;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: Stack(
              fit: StackFit.expand,
              children: [
                DecoratedBox(
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(16),
                    boxShadow: [
                      BoxShadow(
                          color: Colors.black.withValues(alpha: 0.16),
                          blurRadius: 10,
                          offset: const Offset(0, 4)),
                    ],
                  ),
                  child: CoverImage(item.cover, referer: referer, radius: 16),
                ),
                if (item.inShelf)
                  Positioned(
                    top: 6,
                    right: 6,
                    child: GlassBox(
                      blur: 0,
                      width: 26,
                      height: 26,
                      child: Icon(
                          item.favorite
                              ? Icons.star_rounded
                              : Icons.bookmark_added_rounded,
                          size: 16,
                          color: AppColors.amberGold),
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 4),
          // Chừa đúng hai dòng cho tên để mọi bìa cao bằng nhau.
          SizedBox(
            height: 12.5 * 1.2 * 2 + 2,
            child: Text(item.title,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                    fontSize: 12.5, fontWeight: FontWeight.w800, height: 1.2)),
          ),
          SizedBox(
            height: 15,
            child: Text(item.info,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(fontSize: 11, color: cs.onSurfaceVariant)),
          ),
        ],
      ),
    );
  }
}

/// Thanh tiến độ là một vệt sáng màu, không có nền bao quanh.
class GlowProgress extends StatelessWidget {
  const GlowProgress(this.value, {super.key, this.height = 3});

  final double value;
  final double height;

  @override
  Widget build(BuildContext context) {
    final v = value.clamp(0.0, 1.0).toDouble();
    return SizedBox(
      height: height + 6,
      child: Stack(
        alignment: Alignment.centerLeft,
        children: [
          // Vệt mờ nhạt cho biết độ dài tối đa.
          Container(
            height: height,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(99),
              color: Colors.white.withValues(alpha: 0.28),
            ),
          ),
          if (v > 0)
            FractionallySizedBox(
              widthFactor: v,
              child: Container(
                height: height,
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(99),
                  gradient: const LinearGradient(
                    colors: [Color(0xFF3DDC97), Color(0xFF4DD0FF)],
                  ),
                  boxShadow: const [
                    BoxShadow(
                        color: Color(0xAA3DDC97),
                        blurRadius: 7,
                        spreadRadius: 0.5),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// Bìa phim trong Tủ phim kiểu lưới / vuốt ngang. Mọi bìa cao bằng nhau: phần
/// tên luôn chừa đúng hai dòng, dài quá thì cắt bằng "...".
class ShelfPoster extends StatelessWidget {
  const ShelfPoster({
    super.key,
    required this.item,
    required this.referer,
    required this.onTap,
    required this.onMenu,
    this.dense = false,
    this.big = false,
  });

  final MovieItem item;
  final String referer;
  final VoidCallback onTap;
  final VoidCallback onMenu;

  /// Lưới 4–5 cột: chữ và thanh nhỏ lại.
  final bool dense;

  /// Kiểu vuốt ngang: bìa lớn, bo góc nhiều.
  final bool big;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final r = big ? 24.0 : (dense ? 12.0 : 16.0);
    final ep = item.episodeCount > 0
        ? '${item.watching || item.done.isNotEmpty ? item.episodeIndex + 1 : 0}/${item.episodeCount}'
        : (item.watching ? 'Tập ${item.episodeIndex + 1}' : '');
    final titleSize = big ? 15.0 : (dense ? 10.5 : 12.5);
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      onLongPress: onMenu,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: Stack(
              fit: StackFit.expand,
              children: [
                DecoratedBox(
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(r),
                    boxShadow: [
                      BoxShadow(
                          color: Colors.black.withValues(alpha: 0.18),
                          blurRadius: 12,
                          offset: const Offset(0, 5)),
                    ],
                  ),
                  child: CoverImage(item.cover, referer: referer, radius: r),
                ),
                if (item.favorite)
                  Positioned(
                    top: 6,
                    right: 6,
                    child: GlassBox(
                      blur: 0,
                      width: dense ? 20 : 26,
                      height: dense ? 20 : 26,
                      child: Icon(Icons.star_rounded,
                          size: dense ? 13 : 17, color: AppColors.amberGold),
                    ),
                  ),
                // Lưới: vệt sáng tiến độ nằm sát đáy bìa.
                if (!big)
                  Positioned(
                    left: dense ? 6 : 10,
                    right: dense ? 6 : 10,
                    bottom: dense ? 3 : 5,
                    child: GlowProgress(item.epProgress, height: dense ? 3 : 4),
                  ),
              ],
            ),
          ),
          if (big) ...[
            // Vuốt ngang: vệt tiến độ nằm dưới bìa, không đè lên bìa.
            const SizedBox(height: 6),
            Row(
              children: [
                Expanded(child: GlowProgress(item.epProgress, height: 4)),
                if (ep.isNotEmpty) ...[
                  const SizedBox(width: 8),
                  Text(ep,
                      style: const TextStyle(
                          fontSize: 11, fontWeight: FontWeight.w800)),
                ],
              ],
            ),
          ],
          const SizedBox(height: 4),
          SizedBox(
            height: titleSize * 1.2 * 2 + 2,
            child: Text(item.title,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                textAlign: big ? TextAlign.center : TextAlign.start,
                style: TextStyle(
                    fontSize: titleSize,
                    fontWeight: FontWeight.w800,
                    height: 1.2)),
          ),
          if (big && item.watching)
            Center(
              child: Text('Đang xem tập ${item.episodeIndex + 1}',
                  style: TextStyle(
                      fontSize: 11.5,
                      fontWeight: FontWeight.w700,
                      color: cs.onSurfaceVariant)),
            ),
        ],
      ),
    );
  }
}
