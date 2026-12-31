import 'dart:async';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import '../../../core/widgets/lux_widgets.dart';
import 'package:phosphor_flutter/phosphor_flutter.dart';

import '../../../core/app_settings.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/theme/lux.dart';
import '../../../core/widgets/glass.dart';
import '../../../core/widgets/neo_components.dart';
import '../../../core/widgets/neo_controls.dart';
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
                child: const PhosphorIcon(PhosphorIconsDuotone.caretLeft, size: 17),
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
                PhosphorIcon(PhosphorIconsDuotone.magnifyingGlass, size: 20, color: cs.onSurfaceVariant),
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
                          child: PhosphorIcon(PhosphorIconsDuotone.x,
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
      child: Container(
        alignment: Alignment.center,
        padding: const EdgeInsets.symmetric(horizontal: 14),
        decoration: LuxDecoration(black: selected, dark: Lux.isDark(context), depth: 2, shadow: false),
        child: Text(label,
            style: TextStyle(
              fontSize: 12.5,
              fontWeight: FontWeight.w800,
              color: selected ? Lux.goldOnBlack : null,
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
      child: const Center(child: PhosphorIcon(PhosphorIconsDuotone.filmStrip)),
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
                    cacheWidth: ((width ?? 180) * MediaQuery.devicePixelRatioOf(context)).round(),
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
        color: Lux.thread,
        backgroundColor: context.neo.secondaryPaper,
      ),
    );
  }
}

/// Dòng chữ hướng dẫn ở giữa màn hình khi danh sách trống.
class EmptyHint extends StatelessWidget {
  const EmptyHint(this.text, {super.key, this.icon = PhosphorIconsDuotone.filmSlate});

  final String text;
  final PhosphorDuotoneIconData icon;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            PhosphorIcon(icon, size: 42, color: cs.onSurfaceVariant),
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
    final ep = item.isWeb
        ? (item.info.isNotEmpty ? item.info : (item.watching ? 'Đang xem' : 'Chưa xem'))
        : item.episodeCount > 0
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
          radius: 12,
          padding: const EdgeInsets.all(8),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              CoverImage(item.cover,
                  referer: MacroStore.instance.refererOf(item),
                  width: 46,
                  height: 66,
                  radius: 6),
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
                            child: PhosphorIcon(PhosphorIconsDuotone.star,
                                size: 15, color: Lux.thread, duotoneSecondaryOpacity: 1),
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
                                ? Lux.accentText(Lux.isDark(context))
                                : cs.onSurface)),
                    const SizedBox(height: 1),
                    Row(
                      children: [
                        if (expired)
                          const Padding(
                            padding: EdgeInsets.only(right: 4),
                            child: PhosphorIcon(PhosphorIconsDuotone.warningCircle,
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
                  child: PhosphorIcon(PhosphorIconsDuotone.dotsThreeVertical, size: 18),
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

/// Nền mờ đặt sau chữ dưới bìa: đổi hình nền nào chữ vẫn đọc được.
class TextPlate extends StatelessWidget {
  const TextPlate({super.key, required this.child, this.radius = 10});

  final Widget child;
  final double radius;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 3),
      decoration: BoxDecoration(
        color: cs.surface.withValues(alpha: 0.86),
        borderRadius: BorderRadius.circular(radius),
      ),
      child: child,
    );
  }
}

/// Một ô trong lưới cột ở Macro: ảnh và tên nằm chung một khối nổi bo góc. Mặt khối đặc (không
/// theo độ trong suốt đã chỉnh) để chữ không chìm vào hình nền.
class GridCard extends StatelessWidget {
  const GridCard({super.key, required this.child, this.radius = 14, this.pad = 5});

  final Widget child;
  final double radius;
  final double pad;

  @override
  Widget build(BuildContext context) => Container(
        decoration: LuxDecoration(dark: Lux.isDark(context), radius: radius),
        padding: EdgeInsets.all(pad),
        child: child,
      );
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
      child: GridCard(
        radius: 12,
        child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: Stack(
              fit: StackFit.expand,
              children: [
                DecoratedBox(
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(8),
                    boxShadow: [
                      BoxShadow(
                          color: Colors.black.withValues(alpha: 0.16),
                          blurRadius: 10,
                          offset: const Offset(0, 4)),
                    ],
                  ),
                  child: CoverImage(item.cover, referer: referer, radius: 8),
                ),
                if (item.inShelf)
                  Positioned(
                    top: 6,
                    right: 6,
                    child: GlassBox(
                      blur: 0,
                      width: 20,
                      height: 20,
                      child: PhosphorIcon(
                          item.favorite
                              ? PhosphorIconsDuotone.star
                              : PhosphorIconsDuotone.bookmarkSimple,
                          size: 12,
                          color: Lux.thread,
                          duotoneSecondaryOpacity: 1),
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 4),
          // Chừa đúng hai dòng cho tên để mọi bìa cao bằng nhau.
          Padding(
            padding: const EdgeInsets.fromLTRB(3, 1, 3, 0),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SizedBox(
                  height: MediaQuery.textScalerOf(context).scale(11) * 1.2 * 2 + 2,
                  child: Text(item.title,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                          fontSize: 11, fontWeight: FontWeight.w800, height: 1.2)),
                ),
                SizedBox(
                  height: MediaQuery.textScalerOf(context).scale(9.5) * 1.5,
                  child: Text(item.info,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(fontSize: 9.5, color: cs.onSurfaceVariant)),
                ),
              ],
            ),
          ),
        ],
      )),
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
/// Thư viện kiểu khung bìa. Kiểu 0 là kiểu cũ (giữ nguyên), các kiểu sau là mới.
class CoverStyles {
  CoverStyles._();

  static const names = [
    'Hiện tại',
    'Kính viền sáng',
    'Polaroid',
    'Neon',
    'Rạp phim',
    'Tối giản',
    '3D nghiêng',
    'Sách 3D',
    'Vé xem phim',
    'Khung tranh vàng',
    'Truyện tranh',
    'Cầu vồng',
    'TV cổ',
    'Điện thoại',
    'Cửa sổ web',
    'Hộp đĩa DVD',
    'Pixel game',
    'Sticker',
    'Ghim giấy',
    'Hoàng hôn',
    'Kính mờ',
    '3D lật',
    'Nổi bật',
  ];

  /// Bọc ảnh bìa theo kiểu [style]; [cover] nhận bán kính bo của ảnh bên trong.
  static Widget frame(int style, double r, Widget Function(double radius) cover) {
    switch (style) {
      case 1:
        return DecoratedBox(
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(r),
            border: Border.all(color: Colors.white.withValues(alpha: 0.9), width: 2.5),
            boxShadow: [
              BoxShadow(color: Colors.white.withValues(alpha: 0.35), blurRadius: 16),
              BoxShadow(
                  color: Colors.black.withValues(alpha: 0.2),
                  blurRadius: 12,
                  offset: const Offset(0, 5)),
            ],
          ),
          child: Padding(padding: const EdgeInsets.all(2.5), child: cover(r - 2)),
        );
      case 2:
        return DecoratedBox(
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(6),
            boxShadow: [
              BoxShadow(
                  color: Colors.black.withValues(alpha: 0.25),
                  blurRadius: 10,
                  offset: const Offset(0, 5)),
            ],
          ),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(6, 6, 6, 20),
            child: cover(2),
          ),
        );
      case 3:
        const neon = Color(0xFF00E5FF);
        return DecoratedBox(
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(r),
            border: Border.all(color: neon, width: 2),
            boxShadow: [
              BoxShadow(color: neon.withValues(alpha: 0.65), blurRadius: 14, spreadRadius: 1),
            ],
          ),
          child: Padding(padding: const EdgeInsets.all(2), child: cover(r - 2)),
        );
      case 4:
        // Rạp phim: dải phim đen có hàng lỗ kéo phim hai bên.
        Widget sprockets() => SizedBox(
              width: 13,
              child: LayoutBuilder(builder: (_, c) {
                final n = (c.maxHeight / 15).floor().clamp(1, 60).toInt();
                return Column(
                  mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                  children: [
                    for (var i = 0; i < n; i++)
                      Container(
                        width: 6,
                        height: 9,
                        decoration: BoxDecoration(
                          color: Colors.white.withValues(alpha: 0.88),
                          borderRadius: BorderRadius.circular(2),
                        ),
                      ),
                  ],
                );
              }),
            );
        return DecoratedBox(
          decoration: BoxDecoration(
            color: const Color(0xFF111114),
            borderRadius: BorderRadius.circular(8),
            boxShadow: [
              BoxShadow(
                  color: Colors.black.withValues(alpha: 0.4),
                  blurRadius: 12,
                  offset: const Offset(0, 5)),
            ],
          ),
          child: Row(
            children: [
              sprockets(),
              Expanded(child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 4),
                  child: cover(2))),
              sprockets(),
            ],
          ),
        );
      case 5:
        return DecoratedBox(
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(r * 0.4),
            border: Border.all(color: Colors.white.withValues(alpha: 0.3)),
          ),
          child: cover(r * 0.4),
        );
      case 6:
        // 3D nghiêng: bìa nghiêng có chiều sâu, đổ bóng xuống nền.
        return Transform(
          alignment: FractionalOffset.center,
          transform: Matrix4.identity()
            ..setEntry(3, 2, 0.0014)
            ..rotateY(-0.34)
            ..rotateX(0.04),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
            child: DecoratedBox(
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(r),
                boxShadow: [
                  BoxShadow(
                      color: Colors.black.withValues(alpha: 0.4),
                      blurRadius: 16,
                      offset: const Offset(10, 10)),
                ],
              ),
              child: cover(r),
            ),
          ),
        );
      case 7:
        // Sách 3D: gáy sách tối bên trái, mép giấy trắng bên phải, hơi xoay.
        final rr = r * 0.4;
        return Transform(
          alignment: FractionalOffset.center,
          transform: Matrix4.identity()
            ..setEntry(3, 2, 0.001)
            ..rotateY(-0.16),
          child: DecoratedBox(
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(rr),
              boxShadow: [
                BoxShadow(
                    color: Colors.black.withValues(alpha: 0.35),
                    blurRadius: 12,
                    offset: const Offset(6, 6)),
              ],
            ),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(rr),
              child: Row(
                children: [
                  Container(
                    width: 10,
                    decoration: const BoxDecoration(
                      gradient: LinearGradient(
                        colors: [Color(0xFF15151B), Color(0xFF3A3A46)],
                      ),
                    ),
                  ),
                  Expanded(child: cover(0)),
                  Container(
                    width: 5,
                    decoration: const BoxDecoration(
                      gradient: LinearGradient(
                        colors: [Color(0xFFEDEDED), Color(0xFFFFFFFF)],
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
      case 8:
        // Vé xem phim: nền kem, khuyết hai bên như vé xé.
        return ClipPath(
          clipper: _TicketClipper(),
          child: Container(
            color: const Color(0xFFF6E7C1),
            padding: const EdgeInsets.fromLTRB(8, 8, 8, 26),
            child: cover(4),
          ),
        );
      case 9:
        // Khung tranh vàng: khung dày vân vàng, viền trong nâu.
        return DecoratedBox(
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(5),
            gradient: const LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [
                Color(0xFFFFE9A0),
                Color(0xFFC9971C),
                Color(0xFFFFE9A0),
                Color(0xFFB07F12),
              ],
            ),
            boxShadow: [
              BoxShadow(
                  color: Colors.black.withValues(alpha: 0.35),
                  blurRadius: 12,
                  offset: const Offset(0, 6)),
            ],
          ),
          child: Padding(
            padding: const EdgeInsets.all(7),
            child: DecoratedBox(
              decoration: BoxDecoration(
                border: Border.all(color: const Color(0xFF6E4E0C), width: 2),
              ),
              child: Padding(padding: const EdgeInsets.all(2), child: cover(1)),
            ),
          ),
        );
      case 10:
        // Truyện tranh: viền đen dày, bóng đổ cứng lệch góc.
        return Padding(
          padding: const EdgeInsets.only(right: 5, bottom: 5),
          child: DecoratedBox(
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(r * 0.6),
              border: Border.all(color: Colors.black, width: 3),
              boxShadow: const [
                BoxShadow(color: Colors.black, offset: Offset(5, 5)),
              ],
            ),
            child: cover(r * 0.6 - 3),
          ),
        );
      case 11:
        return Container(
          padding: const EdgeInsets.all(3),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(r),
            gradient: const SweepGradient(colors: [
              Color(0xFFFF4D4D), Color(0xFFFFB84D), Color(0xFFFFF04D),
              Color(0xFF4DFF88), Color(0xFF4DB8FF), Color(0xFFB84DFF),
              Color(0xFFFF4D4D),
            ]),
            boxShadow: [
              BoxShadow(
                  color: Colors.black.withValues(alpha: 0.25),
                  blurRadius: 10,
                  offset: const Offset(0, 4)),
            ],
          ),
          child: cover(r - 3),
        );
      case 12:
        // TV cổ: thân xám, màn hình bo tròn, hai núm vặn dưới.
        return DecoratedBox(
          decoration: BoxDecoration(
            color: const Color(0xFF8A7A66),
            borderRadius: BorderRadius.circular(12),
            boxShadow: [
              BoxShadow(
                  color: Colors.black.withValues(alpha: 0.35),
                  blurRadius: 10,
                  offset: const Offset(0, 5)),
            ],
          ),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(7, 7, 7, 0),
            child: Column(
              children: [
                Expanded(
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(color: const Color(0xFF2B2B2B), width: 3),
                    ),
                    child: cover(10),
                  ),
                ),
                SizedBox(
                  height: 18,
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.end,
                    children: [
                      for (var i = 0; i < 2; i++)
                        Container(
                          width: 8,
                          height: 8,
                          margin: const EdgeInsets.only(left: 6),
                          decoration: const BoxDecoration(
                              color: Color(0xFF2B2B2B), shape: BoxShape.circle),
                        ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        );
      case 13:
        // Điện thoại: viền đen dày, tai thỏ nhỏ phía trên.
        return DecoratedBox(
          decoration: BoxDecoration(
            color: const Color(0xFF0E0E10),
            borderRadius: BorderRadius.circular(r + 6),
            border: Border.all(color: const Color(0xFF3A3A40), width: 1.5),
            boxShadow: [
              BoxShadow(
                  color: Colors.black.withValues(alpha: 0.4),
                  blurRadius: 12,
                  offset: const Offset(0, 6)),
            ],
          ),
          child: Padding(
            padding: const EdgeInsets.all(5),
            child: Stack(
              children: [
                cover(r),
                Positioned(
                  top: 5,
                  left: 0,
                  right: 0,
                  child: Center(
                    child: Container(
                      width: 26,
                      height: 6,
                      decoration: BoxDecoration(
                          color: const Color(0xFF0E0E10),
                          borderRadius: BorderRadius.circular(4)),
                    ),
                  ),
                ),
              ],
            ),
          ),
        );
      case 14:
        // Cửa sổ trình duyệt: thanh tiêu đề với ba chấm.
        return DecoratedBox(
          decoration: BoxDecoration(
            color: const Color(0xFFF1F1F4),
            borderRadius: BorderRadius.circular(10),
            boxShadow: [
              BoxShadow(
                  color: Colors.black.withValues(alpha: 0.28),
                  blurRadius: 10,
                  offset: const Offset(0, 5)),
            ],
          ),
          child: Column(
            children: [
              SizedBox(
                height: 18,
                child: Row(
                  children: [
                    const SizedBox(width: 7),
                    for (final c in const [
                      Color(0xFFFF5F57), Color(0xFFFEBC2E), Color(0xFF28C840)
                    ])
                      Container(
                        width: 7,
                        height: 7,
                        margin: const EdgeInsets.only(right: 4),
                        decoration: BoxDecoration(color: c, shape: BoxShape.circle),
                      ),
                  ],
                ),
              ),
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(4, 0, 4, 4),
                  child: cover(5),
                ),
              ),
            ],
          ),
        );
      case 15:
        // Hộp đĩa DVD: gáy đen bên trái, dải trắng phía trên.
        return DecoratedBox(
          decoration: BoxDecoration(
            color: const Color(0xFF14141A),
            borderRadius: BorderRadius.circular(5),
            boxShadow: [
              BoxShadow(
                  color: Colors.black.withValues(alpha: 0.4),
                  blurRadius: 10,
                  offset: const Offset(0, 5)),
            ],
          ),
          child: Row(
            children: [
              Container(
                width: 12,
                margin: const EdgeInsets.symmetric(vertical: 6),
                color: const Color(0xFF2A2A34),
              ),
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(3, 6, 6, 6),
                  child: Column(
                    children: [
                      Container(height: 5, color: Colors.white.withValues(alpha: 0.9)),
                      const SizedBox(height: 3),
                      Expanded(child: cover(1)),
                    ],
                  ),
                ),
              ),
            ],
          ),
        );
      case 16:
        // Pixel game: góc vuông, viền bậc thang, bóng cứng.
        return Padding(
          padding: const EdgeInsets.only(right: 4, bottom: 4),
          child: DecoratedBox(
            decoration: const BoxDecoration(
              color: Color(0xFF2B2B3A),
              boxShadow: [BoxShadow(color: Color(0xFF111118), offset: Offset(4, 4))],
            ),
            child: Padding(
              padding: const EdgeInsets.all(4),
              child: DecoratedBox(
                decoration: BoxDecoration(
                  border: Border.all(color: const Color(0xFFFFD83D), width: 2),
                ),
                child: cover(0),
              ),
            ),
          ),
        );
      case 17:
        // Sticker: viền trắng dày, hơi nghiêng.
        return Transform.rotate(
          angle: -0.045,
          child: DecoratedBox(
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(r + 4),
              boxShadow: [
                BoxShadow(
                    color: Colors.black.withValues(alpha: 0.3),
                    blurRadius: 8,
                    offset: const Offset(2, 5)),
              ],
            ),
            child: Padding(
              padding: const EdgeInsets.all(5),
              child: cover(r),
            ),
          ),
        );
      case 18:
        // Ghim giấy: ảnh dán băng keo lên giấy, hơi nghiêng.
        return Transform.rotate(
          angle: 0.04,
          child: Stack(
            clipBehavior: Clip.none,
            children: [
              DecoratedBox(
                decoration: BoxDecoration(
                  color: const Color(0xFFFBF3DC),
                  boxShadow: [
                    BoxShadow(
                        color: Colors.black.withValues(alpha: 0.25),
                        blurRadius: 8,
                        offset: const Offset(2, 4)),
                  ],
                ),
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(7, 12, 7, 12),
                  child: cover(2),
                ),
              ),
              Positioned(
                top: -4,
                left: 0,
                right: 0,
                child: Center(
                  child: Container(
                    width: 38,
                    height: 12,
                    color: const Color(0xFFE8D27A).withValues(alpha: 0.85),
                  ),
                ),
              ),
            ],
          ),
        );
      case 19:
        return Container(
          padding: const EdgeInsets.all(3),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(r),
            gradient: const LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [Color(0xFFFFB347), Color(0xFFFF4D8D), Color(0xFF7A4DFF)],
            ),
            boxShadow: [
              BoxShadow(
                  color: const Color(0xFFFF4D8D).withValues(alpha: 0.55),
                  blurRadius: 16),
            ],
          ),
          child: cover(r - 3),
        );
      case 20:
        // Kính mờ: khung trắng trong suốt dày quanh ảnh.
        return DecoratedBox(
          decoration: BoxDecoration(
            color: Colors.white.withValues(alpha: 0.28),
            borderRadius: BorderRadius.circular(r + 6),
            border: Border.all(color: Colors.white.withValues(alpha: 0.7), width: 1.5),
            boxShadow: [
              BoxShadow(
                  color: Colors.black.withValues(alpha: 0.2),
                  blurRadius: 12,
                  offset: const Offset(0, 5)),
            ],
          ),
          child: Padding(
            padding: const EdgeInsets.all(8),
            child: cover(r),
          ),
        );
      case 21:
        // 3D lật: nghiêng theo chiều ngược lại, kèm nghiêng lên trên.
        return Transform(
          alignment: FractionalOffset.center,
          transform: Matrix4.identity()
            ..setEntry(3, 2, 0.0016)
            ..rotateY(0.3)
            ..rotateX(-0.08),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
            child: DecoratedBox(
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(r),
                boxShadow: [
                  BoxShadow(
                      color: Colors.black.withValues(alpha: 0.4),
                      blurRadius: 16,
                      offset: const Offset(-10, 10)),
                ],
              ),
              child: cover(r),
            ),
          ),
        );
      case 22:
        // Nổi bật: bóng đổ rất lớn và viền sáng mỏng, như thẻ đang nhấc lên.
        return Padding(
          padding: const EdgeInsets.only(bottom: 8),
          child: DecoratedBox(
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(r),
              border: Border.all(color: Colors.white.withValues(alpha: 0.5), width: 1),
              boxShadow: [
                BoxShadow(
                    color: Colors.black.withValues(alpha: 0.45),
                    blurRadius: 26,
                    spreadRadius: 1,
                    offset: const Offset(0, 14)),
              ],
            ),
            child: cover(r),
          ),
        );
      default:
        return Raised3D(radius: r, child: cover(r));
    }
  }
}

/// Khối nổi nhẹ kiểu 3D: bóng nhiều lớp (rộng + sát), viền sáng ở mép trên trái,
/// vệt sáng chéo và tối dần về góc dưới phải như tấm bìa dày đặt trên bàn.
class Raised3D extends StatelessWidget {
  const Raised3D({super.key, required this.child, this.radius = 16});

  final Widget child;
  final double radius;

  @override
  Widget build(BuildContext context) {
    final r = BorderRadius.circular(radius);
    // Vẽ sẵn thành một lớp riêng: cuộn lưới và mở menu không phải vẽ lại bóng nhiều lớp.
    return RepaintBoundary(
      child: DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: r,
        boxShadow: [
          // Bóng rộng, mềm, đổ xuống dưới.
          BoxShadow(
              color: Colors.black.withValues(alpha: 0.26),
              blurRadius: 18,
              spreadRadius: -2,
              offset: const Offset(2, 10)),
          // Bóng sát chân, tạo cảm giác có độ dày.
          BoxShadow(
              color: Colors.black.withValues(alpha: 0.30),
              blurRadius: 4,
              offset: const Offset(1, 3)),
        ],
      ),
      child: ClipRRect(
        borderRadius: r,
        child: Stack(
          fit: StackFit.passthrough,
          children: [
            child,
            Positioned.fill(
              child: IgnorePointer(
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    borderRadius: r,
                    gradient: LinearGradient(
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                      colors: [
                        Colors.white.withValues(alpha: 0.22),
                        Colors.white.withValues(alpha: 0.0),
                        Colors.black.withValues(alpha: 0.0),
                        Colors.black.withValues(alpha: 0.22),
                      ],
                      stops: const [0.0, 0.35, 0.6, 1.0],
                    ),
                    border: Border.all(
                        color: Colors.white.withValues(alpha: 0.28), width: 1),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
      ),
    );
  }
}

class ShelfPoster extends StatelessWidget {
  const ShelfPoster({
    super.key,
    required this.item,
    required this.referer,
    required this.onTap,
    required this.onMenu,
    this.dense = false,
    this.big = false,
    this.raised = false,
  });

  final MovieItem item;
  final String referer;
  final VoidCallback onTap;
  final VoidCallback onMenu;

  /// Lưới: bìa và tên nằm chung một thẻ khối nổi.
  final bool raised;

  /// Lưới 4–5 cột: chữ và thanh nhỏ lại.
  final bool dense;

  /// Kiểu vuốt ngang: bìa lớn, bo góc nhiều.
  final bool big;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final r = big ? 10.0 : (dense ? 5.0 : 7.0);
    final ep = item.isWeb
        ? item.info
        : item.episodeCount > 0
            ? '${item.watching || item.done.isNotEmpty ? item.episodeIndex + 1 : 0}/${item.episodeCount}'
            : (item.watching ? 'Tập ${item.episodeIndex + 1}' : '');
    final titleSize = big ? 13.5 : (dense ? 10.0 : 11.5);
    return ListenableBuilder(
      listenable: AppSettings.instance,
      builder: (context, _) => _body(context, cs, r, ep, titleSize),
    );
  }

  Widget _body(BuildContext context, ColorScheme cs, double r, String ep,
      double titleSize) {
    final style =
        item.coverStyle >= 0 ? item.coverStyle : AppSettings.instance.coverStyle;
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      onLongPress: onMenu,
      child: _panel(context, Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: Stack(
              fit: StackFit.expand,
              children: [
                CoverStyles.frame(style, r,
                    (rad) => CoverImage(item.cover, referer: referer, radius: rad)),
                if (item.isWeb)
                  Positioned(
                    top: 6,
                    left: 6,
                    child: GlassBox(
                      blur: 0,
                      width: dense ? 20 : 26,
                      height: dense ? 20 : 26,
                      child: PhosphorIcon(PhosphorIconsDuotone.globe, size: dense ? 13 : 16),
                    ),
                  ),
                if (item.favorite)
                  Positioned(
                    top: 5,
                    right: 5,
                    // Không dùng GlassBox: viền đôi của nó che mất hình sao ở cỡ nhỏ.
                    child: Container(
                      width: dense ? 11 : 13,
                      height: dense ? 11 : 13,
                      alignment: Alignment.center,
                      decoration: const BoxDecoration(
                          color: Color(0x99000000), shape: BoxShape.circle),
                      child: PhosphorIcon(PhosphorIconsDuotone.star,
                          size: dense ? 9 : 10, color: Lux.thread, duotoneSecondaryOpacity: 1),
                    ),
                  ),
                // Lưới: bìa web ghi số tập đang xem (bìa macro không cần).
                if (!big && item.isWeb && item.info.isNotEmpty)
                  Positioned(
                    left: dense ? 4 : 8,
                    bottom: dense ? 9 : 13,
                    child: GlassBox(
                      blur: 0,
                      padding: EdgeInsets.symmetric(horizontal: dense ? 4 : 8, vertical: dense ? 1 : 2),
                      child: Text(item.info,
                          style: TextStyle(fontSize: dense ? 8.5 : 10.5, fontWeight: FontWeight.w800)),
                    ),
                  ),
                // Lưới: vệt sáng tiến độ nằm sát đáy bìa, số tập (25/52) ngay bên cạnh.
                // Bìa web đã có nhãn tập riêng ở trên nên không ghi lại.
                if (!big)
                  Positioned(
                    left: dense ? 5 : 8,
                    right: dense ? 4 : 6,
                    bottom: dense ? 3 : 4,
                    child: Row(
                      children: [
                        Expanded(child: GlowProgress(item.epProgress, height: dense ? 3 : 4)),
                        if (!item.isWeb && ep.isNotEmpty) ...[
                          SizedBox(width: dense ? 3 : 5),
                          // Nền tối nhỏ sau số để bìa sáng màu vẫn đọc được.
                          DecoratedBox(
                            decoration: BoxDecoration(
                              color: const Color(0x99000000),
                              borderRadius: BorderRadius.circular(6),
                            ),
                            child: Padding(
                              padding: EdgeInsets.symmetric(horizontal: dense ? 3 : 4, vertical: 1),
                              child: Text(ep,
                                  maxLines: 1,
                                  style: TextStyle(
                                      fontSize: dense ? 8 : 9,
                                      height: 1.2,
                                      fontWeight: FontWeight.w800,
                                      color: Colors.white)),
                            ),
                          ),
                        ],
                      ],
                    ),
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
                          fontSize: 9.5, fontWeight: FontWeight.w800)),
                ],
              ],
            ),
          ],
          const SizedBox(height: 4),
          _plate(
            Column(
              crossAxisAlignment:
                  big ? CrossAxisAlignment.center : CrossAxisAlignment.start,
              children: [
                SizedBox(
                  height: MediaQuery.textScalerOf(context).scale(titleSize * 1.2 * 2) + 2,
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
                  Text(
                      item.isWeb
                          ? (item.info.isEmpty ? 'Đang xem' : 'Đang xem ${item.info.toLowerCase()}')
                          : 'Đang xem tập ${item.episodeIndex + 1}',
                      style: TextStyle(
                          fontSize: 11.5,
                          fontWeight: FontWeight.w700,
                          color: cs.onSurfaceVariant)),
              ],
            ),
          ),
        ],
      )),
    );
  }

  Widget _plate(Widget child) => raised
      ? Padding(padding: const EdgeInsets.fromLTRB(4, 2, 4, 0), child: child)
      : TextPlate(child: child);

  Widget _panel(BuildContext context, Widget child) =>
      raised ? GridCard(radius: dense ? 9 : 12, pad: dense ? 4 : 6, child: child) : child;
}


/// Hình vé xem phim: chữ nhật bo góc, khuyết hình bán nguyệt ở giữa hai cạnh bên.
class _TicketClipper extends CustomClipper<Path> {
  @override
  Path getClip(Size s) {
    const r = 8.0, n = 7.0;
    final y = s.height * 0.62;
    return Path()
      ..moveTo(r, 0)
      ..lineTo(s.width - r, 0)
      ..quadraticBezierTo(s.width, 0, s.width, r)
      ..lineTo(s.width, y - n)
      ..arcToPoint(Offset(s.width, y + n),
          radius: const Radius.circular(n), clockwise: false)
      ..lineTo(s.width, s.height - r)
      ..quadraticBezierTo(s.width, s.height, s.width - r, s.height)
      ..lineTo(r, s.height)
      ..quadraticBezierTo(0, s.height, 0, s.height - r)
      ..lineTo(0, y + n)
      ..arcToPoint(Offset(0, y - n),
          radius: const Radius.circular(n), clockwise: false)
      ..lineTo(0, r)
      ..quadraticBezierTo(0, 0, r, 0)
      ..close();
  }

  @override
  bool shouldReclip(covariant CustomClipper<Path> oldClipper) => false;
}
