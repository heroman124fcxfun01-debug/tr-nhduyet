import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:path_provider/path_provider.dart';
import 'package:phosphor_flutter/phosphor_flutter.dart';

import '../../../core/theme/lux.dart';
import '../../../core/toast.dart';
import '../../../core/widgets/glass.dart';
import '../../../core/widgets/neo_components.dart';
import 'macro_models.dart';
import 'macro_store.dart';
import 'macro_widgets.dart';

/// Thể loại chọn cho từng phim.
const List<String> kGenres = [
  'Tiên hiệp',
  'Anime',
  'Phim',
  'Huyền huyễn',
  'Tình cảm',
  'Trinh thám',
];

const Color _gold = Lux.thread;

Widget _chipBox(BuildContext context, String label, bool on, VoidCallback onTap,
    {PhosphorDuotoneIconData? icon}) {
  final cs = Theme.of(context).colorScheme;
  return GestureDetector(
    behavior: HitTestBehavior.opaque,
    onTap: onTap,
    child: AnimatedContainer(
      duration: const Duration(milliseconds: 180),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
      decoration: LuxDecoration(black: on, dark: Lux.isDark(context), depth: 2, shadow: false),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (icon != null) ...[
            PhosphorIcon(icon, size: 14, color: on ? Lux.goldOnBlack : cs.onSurface),
            const SizedBox(width: 4),
          ],
          Text(label,
              style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w800,
                  color: on ? Lux.goldOnBlack : cs.onSurface)),
        ],
      ),
    ),
  );
}

Future<T?> _sheet<T>(BuildContext context, WidgetBuilder body, {bool hug = false}) {
  return showModalBottomSheet<T>(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    builder: (ctx) => Padding(
      padding: EdgeInsets.fromLTRB(12, 0, 12, 12 + MediaQuery.viewInsetsOf(ctx).bottom),
      child: GlassBox(
        blur: 0,
        radius: 28,
        shrink: hug,
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 14),
        child: ConstrainedBox(
          constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(ctx).height * 0.82),
          child: Builder(builder: body),
        ),
      ),
    ),
  );
}

/// Bảng tích khi bấm ngôi sao: Yêu thích và các mục phân loại. Chỉ lưu khi bấm OK.
Future<void> showFilmMarks(BuildContext context, MovieItem item) async {
  // Phim chưa tích gì thì tích sẵn "Yêu thích".
  var favorite = item.favorite || item.tags.isEmpty;
  final tags = {...item.tags};
  await _sheet<void>(context, hug: true, (ctx) {
    return StatefulBuilder(
      builder: (ctx, set) {
        final cs = Theme.of(ctx).colorScheme;
        Widget row(String label, bool on, VoidCallback onTap) => GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: () => set(onTap),
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 4),
                child: Row(children: [
                  PhosphorIcon(on ? PhosphorIconsDuotone.checkSquare : PhosphorIconsDuotone.square,
                      size: 24, color: on ? _gold : cs.onSurfaceVariant),
                  const SizedBox(width: 12),
                  Text(label, style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w700)),
                ]),
              ),
            );
        return SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Text('Lưu phim vào mục', style: TextStyle(fontSize: 15, fontWeight: FontWeight.w900)),
              const SizedBox(height: 8),
              row('Yêu thích', favorite, () => favorite = !favorite),
              for (final t in kFilmTags)
                row(t, tags.contains(t), () => tags.contains(t) ? tags.remove(t) : tags.add(t)),
              const SizedBox(height: 10),
              Align(
                alignment: Alignment.centerRight,
                child: NeoPrimaryButton(
                  text: 'OK',
                  height: 38,
                  onTap: () async {
                    Navigator.of(ctx).pop();
                    await MacroStore.instance.setMarks(item,
                        favorite: favorite, tags: [for (final t in kFilmTags) if (tags.contains(t)) t]);
                  },
                ),
              ),
            ],
          ),
        );
      },
    );
  });
}

/// Chép ảnh người dùng chọn vào thư mục của app (bìa không phụ thuộc file gốc) và trả đường dẫn mới.
Future<String?> importCoverImage({String? oldPath}) async {
  final res = await FilePicker.platform.pickFiles(type: FileType.image, compressionQuality: 0);
  final src = res?.files.single.path;
  if (src == null) return null;
  final docs = await getApplicationDocumentsDirectory();
  final dir = Directory('${docs.path}/macro_cov');
  await dir.create(recursive: true);
  final dot = src.lastIndexOf('.');
  final ext = dot > src.lastIndexOf('/') && dot > 0 ? src.substring(dot) : '.jpg';
  final out = File('${dir.path}/${DateTime.now().millisecondsSinceEpoch}$ext');
  await File(src).copy(out.path);
  if (oldPath != null && oldPath.startsWith(dir.path)) {
    try {
      await File(oldPath).delete();
    } catch (_) {}
  }
  return out.path;
}

/// Sửa bìa và tên gộp một chỗ: bìa (kiểu riêng, ảnh nền từ máy) ở trên, tên và thể loại ở dưới.
Future<void> showEditInfoSheet(BuildContext context, MovieItem item,
    {required VoidCallback onPickStyle}) async {
  final store = MacroStore.instance;
  final name = TextEditingController(text: item.title);
  String? picked;
  var clear = false;
  var genre = item.genre;
  await _sheet<void>(context, (ctx) {
    return StatefulBuilder(
      builder: (ctx, set) {
        final shownCover = picked ?? item.cover;
        return SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text('Sửa bìa và tên',
                  style: TextStyle(fontSize: 15, fontWeight: FontWeight.w900)),
              const SizedBox(height: 12),
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  CoverImage(shownCover,
                      referer: store.refererOf(item), width: 100, height: 142, radius: 14),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        _chipBox(ctx, 'Kiểu bìa riêng', false, () {
                          Navigator.of(ctx).pop();
                          onPickStyle();
                        }, icon: PhosphorIconsDuotone.sparkle),
                        _chipBox(ctx, 'Nhập ảnh nền', false, () async {
                          final p = await importCoverImage(
                              oldPath: picked ?? (item.coverLock ? item.cover : null));
                          if (p != null) set(() {
                            picked = p;
                            clear = false;
                          });
                        }, icon: PhosphorIconsDuotone.image),
                        if (item.coverLock || picked != null)
                          _chipBox(ctx, 'Bỏ ảnh riêng', false, () {
                            set(() {
                              picked = null;
                              clear = true;
                            });
                          }, icon: PhosphorIconsDuotone.arrowUUpLeft),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 14),
              const Text('Tên phim',
                  style: TextStyle(fontSize: 12, fontWeight: FontWeight.w800)),
              const SizedBox(height: 6),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 14),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(16),
                ),
                child: TextField(
                  controller: name,
                  maxLines: 3,
                  minLines: 1,
                  style: const TextStyle(color: Colors.black87, fontSize: 14),
                  decoration: const InputDecoration(
                    isDense: true,
                    filled: false,
                    border: InputBorder.none,
                    enabledBorder: InputBorder.none,
                    focusedBorder: InputBorder.none,
                    hintText: 'Nhập tên mới',
                    hintStyle: TextStyle(color: Colors.black38),
                    contentPadding: EdgeInsets.symmetric(vertical: 12),
                  ),
                ),
              ),
              const SizedBox(height: 14),
              const Text('Thể loại',
                  style: TextStyle(fontSize: 12, fontWeight: FontWeight.w800)),
              const SizedBox(height: 6),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final g in kGenres)
                    _chipBox(ctx, g, genre == g, () => set(() => genre = genre == g ? '' : g)),
                ],
              ),
              const SizedBox(height: 16),
              Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  Expanded(child: NeoSurfacePillButton(
                      text: 'Hủy', height: 38, onTap: () => Navigator.of(ctx).pop())),
                  const SizedBox(width: 10),
                  Expanded(child: NeoPrimaryButton(
                    text: 'Lưu',
                    height: 38,
                    onTap: () async {
                      await store.editInfo(item,
                          title: name.text,
                          genre: genre,
                          cover: picked,
                          clearCover: clear);
                      if (ctx.mounted) Navigator.of(ctx).pop();
                    },
                  )),
                ],
              ),
            ],
          ),
        );
      },
    );
  });
  name.dispose();
}

String _hostOf(String url) {
  final u = Uri.tryParse(url);
  return (u == null || u.host.isEmpty) ? url : u.host.replaceFirst('www.', '');
}

/// Địa chỉ web của một bìa: bìa lưu từ trình duyệt thì link đang xem dở, bìa Macro thì trang phim của nguồn.
String webUrlOf(MovieItem m) =>
    m.isWeb ? (m.resumeUrl.isNotEmpty ? m.resumeUrl : m.url) : m.url;

/// Bảng thông tin gộp nguồn: bìa, tên, các link gộp để chọn link chính (Macro / Web).
/// [list] là các bìa vừa chọn (hoặc cả nhóm khi [manage]). Trả true khi đã lưu.
Future<bool> showMergeSheet(
  BuildContext context,
  List<MovieItem> list, {
  bool manage = false,
  void Function(MovieItem item, bool web)? onOpen,
}) async {
  final store = MacroStore.instance;
  // Gom cả những bìa đã nằm trong nhóm cũ.
  final all = <MovieItem>[];
  void add(MovieItem m) {
    if (all.any((x) => x.key == m.key)) return;
    all.add(m);
  }

  final primary = list.firstWhere((e) => e.merged.isNotEmpty, orElse: () => list.first);
  add(primary);
  for (final m in list) {
    for (final x in store.membersOf(m)) {
      add(x);
    }
  }
  String macroKey = primary.mainMacro.isNotEmpty &&
          all.any((e) => e.key == primary.mainMacro && !e.isWeb)
      ? primary.mainMacro
      : (all.where((e) => !e.isWeb).map((e) => e.key).firstOrNull ?? '');
  String webKey = primary.mainWeb.isNotEmpty && all.any((e) => e.key == primary.mainWeb)
      ? primary.mainWeb
      : (all.where((e) => e.isWeb).map((e) => e.key).firstOrNull ?? all.first.key);
  var cover = primary.cover;
  var coverOwner = primary;
  final name = TextEditingController(text: primary.title);
  var saved = false;

  await _sheet<void>(context, (ctx) {
    return StatefulBuilder(
      builder: (ctx, set) {
        return SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(manage ? 'Quản lý nguồn' : 'Thông tin phim gộp',
                  style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w900)),
              const SizedBox(height: 12),
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  CoverImage(cover,
                      referer: store.refererOf(coverOwner),
                      width: 92,
                      height: 130,
                      radius: 14),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 12),
                          decoration: BoxDecoration(
                            color: Colors.white,
                            borderRadius: BorderRadius.circular(14),
                          ),
                          child: TextField(
                            controller: name,
                            maxLines: 3,
                            minLines: 1,
                            style: const TextStyle(color: Colors.black87, fontSize: 14),
                            decoration: const InputDecoration(
                              isDense: true,
                              filled: false,
                              border: InputBorder.none,
                              enabledBorder: InputBorder.none,
                              focusedBorder: InputBorder.none,
                              hintText: 'Tên phim',
                              hintStyle: TextStyle(color: Colors.black38),
                              contentPadding: EdgeInsets.symmetric(vertical: 11),
                            ),
                          ),
                        ),
                        const SizedBox(height: 8),
                        const Text('Chạm một bìa nhỏ để chọn làm bìa chung:',
                            style: TextStyle(fontSize: 11)),
                        const SizedBox(height: 6),
                        SizedBox(
                          height: 56,
                          child: ListView(
                            scrollDirection: Axis.horizontal,
                            children: [
                              for (final m in all)
                                if (m.cover.isNotEmpty)
                                  Padding(
                                    padding: const EdgeInsets.only(right: 8),
                                    child: GestureDetector(
                                      onTap: () => set(() {
                                        cover = m.cover;
                                        coverOwner = m;
                                      }),
                                      child: Opacity(
                                        opacity: cover == m.cover ? 1 : 0.55,
                                        child: CoverImage(m.cover,
                                            referer: store.refererOf(m),
                                            width: 40,
                                            height: 56,
                                            radius: 8),
                                      ),
                                    ),
                                  ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 14),
              Text('Link gộp (${all.length})',
                  style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w800)),
              const SizedBox(height: 6),
              for (final m in all)
                Container(
                  margin: const EdgeInsets.only(bottom: 8),
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(16),
                    color: Colors.white.withValues(alpha: 0.2),
                    border: Border.all(color: Colors.white.withValues(alpha: 0.5)),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          PhosphorIcon(m.isWeb ? PhosphorIconsDuotone.globe : PhosphorIconsDuotone.puzzlePiece,
                              size: 16),
                          const SizedBox(width: 6),
                          Expanded(
                            child: Text(
                              '${m.isWeb ? 'Web' : (store.extOf(m)?.name ?? kExpiredSource)} · ${m.title}',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                  fontSize: 12.5, fontWeight: FontWeight.w800),
                            ),
                          ),
                          if (manage && m.key != primary.key)
                            GestureDetector(
                              onTap: () async {
                                await store.unmerge(primary, m.key);
                                set(() {
                                  all.removeWhere((x) => x.key == m.key);
                                  if (macroKey == m.key) macroKey = '';
                                  if (webKey == m.key) webKey = primary.key;
                                });
                              },
                              child: const Padding(
                                padding: EdgeInsets.all(4),
                                child: PhosphorIcon(PhosphorIconsDuotone.linkBreak, size: 18),
                              ),
                            ),
                        ],
                      ),
                      const SizedBox(height: 2),
                      Text(_hostOf(webUrlOf(m)),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(fontSize: 11)),
                      const SizedBox(height: 8),
                      Wrap(
                        spacing: 8,
                        runSpacing: 6,
                        children: [
                          if (!m.isWeb)
                            _chipBox(ctx, 'Macro chính', macroKey == m.key,
                                () => set(() => macroKey = m.key),
                                icon: PhosphorIconsDuotone.playCircle),
                          _chipBox(ctx, 'Web chính', webKey == m.key,
                              () => set(() => webKey = m.key),
                              icon: PhosphorIconsDuotone.globe),
                          if (manage && onOpen != null) ...[
                            if (!m.isWeb)
                              _chipBox(ctx, 'Mở Macro', false, () {
                                Navigator.of(ctx).pop();
                                onOpen(m, false);
                              }),
                            _chipBox(ctx, 'Mở Web', false, () {
                              Navigator.of(ctx).pop();
                              onOpen(m, true);
                            }),
                          ],
                        ],
                      ),
                    ],
                  ),
                ),
              const SizedBox(height: 6),
              Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  Expanded(child: NeoSurfacePillButton(
                      text: 'Hủy', height: 38, onTap: () => Navigator.of(ctx).pop())),
                  const SizedBox(width: 10),
                  Expanded(child: NeoPrimaryButton(
                    text: manage ? 'Lưu' : 'Gộp',
                    height: 38,
                    onTap: () async {
                      final others = [for (final m in all) if (m.key != primary.key) m];
                      await store.mergeInto(primary, others,
                          title: name.text,
                          cover: cover != primary.cover ? cover : null,
                          mainMacro: macroKey,
                          mainWeb: webKey);
                      saved = true;
                      if (ctx.mounted) Navigator.of(ctx).pop();
                    },
                  )),
                ],
              ),
            ],
          ),
        );
      },
    );
  });
  name.dispose();
  if (saved && context.mounted) {
    showToast(context, manage ? 'Đã lưu.' : 'Đã gộp ${all.length} nguồn.');
  }
  return saved;
}

/// Bìa chưa gộp: cho mở nhanh bằng Macro hoặc Web.
Future<void> showSingleSourceSheet(BuildContext context, MovieItem m,
    {required void Function(MovieItem item, bool web) onOpen}) async {
  final store = MacroStore.instance;
  await _sheet<void>(context, (ctx) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text('Quản lý nguồn',
            style: TextStyle(fontSize: 15, fontWeight: FontWeight.w900)),
        const SizedBox(height: 10),
        Row(
          children: [
            CoverImage(m.cover, referer: store.refererOf(m), width: 46, height: 66, radius: 12),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(m.title,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontWeight: FontWeight.w800)),
                  Text('${m.isWeb ? 'Web' : (store.extOf(m)?.name ?? kExpiredSource)} · ${_hostOf(webUrlOf(m))}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontSize: 11)),
                ],
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            if (!m.isWeb)
              _chipBox(ctx, 'Mở bằng Macro', false, () {
                Navigator.of(ctx).pop();
                onOpen(m, false);
              }, icon: PhosphorIconsDuotone.playCircle),
            _chipBox(ctx, 'Mở bằng Web', false, () {
              Navigator.of(ctx).pop();
              onOpen(m, true);
            }, icon: PhosphorIconsDuotone.globe),
          ],
        ),
        const SizedBox(height: 10),
        const Text(
            'Muốn gộp nhiều nguồn cùng tên: bấm biểu tượng gộp nguồn ở thanh phía trên tủ phim.',
            style: TextStyle(fontSize: 11)),
      ],
    );
  });
}
