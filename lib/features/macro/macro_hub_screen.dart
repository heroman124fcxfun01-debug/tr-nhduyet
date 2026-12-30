import 'dart:async';
import 'dart:io';
import 'dart:math' as math;

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:phosphor_flutter/phosphor_flutter.dart';

import '../../core/widgets/rise_in.dart';
import '../../core/app_settings.dart';
import '../../core/text_utils.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/lux.dart';
import '../../core/toast.dart';
import '../../core/widgets/floating_nav.dart';
import '../../core/widgets/batch_cover.dart';
import '../../core/widgets/cover_art.dart';
import '../../core/widgets/glass.dart';
import '../../core/widgets/neo_components.dart';
import '../../core/widgets/neo_controls.dart';
import '../../core/widgets/pane_look.dart';
import '../web/web_state.dart';
import 'library/macro_browse_screen.dart';
import 'library/macro_info_dialog.dart';
import 'library/macro_models.dart';
import 'library/macro_store.dart';
import 'library/macro_store_screen.dart';
import 'library/macro_widgets.dart';
import 'library/shelf_edit.dart' hide importCoverImage;
import '../../core/widgets/cat_route.dart';
import '../../core/widgets/lux_widgets.dart';
import '../../core/widgets/search_popup.dart';
import 'library/movie_detail_screen.dart';
import 'youtube/yt_fast.dart';
import 'youtube/yt_native.dart';

enum _HubTab { shelf, mine, youtube }

/// Mục "Hiển thị": lọc theo tình trạng xem.
enum _ShelfFilter {
  all('Tất cả'),
  watching('Đang xem'),
  finished('Đã xong'),
  progress('Tiến độ');

  const _ShelfFilter(this.label);
  final String label;
}

/// Mục "Yêu thích" trong "Bộ sưu tập" (các mục còn lại là [kFilmTags]).
const String _kFavorite = 'Yêu thích';

enum _ShelfSort { recent, name, added, progressUp, progressDown }

/// Màn Macro: Tủ phim / Kho tiện ích / Nguồn của tôi.
class MacroHubScreen extends StatefulWidget {
  const MacroHubScreen({super.key, required this.nav});

  /// Nút web nổi dùng chung; thanh ba mục của Macro nằm ở chỗ thanh địa chỉ.
  final NavController nav;

  @override
  State<MacroHubScreen> createState() => _MacroHubScreenState();
}

class _MacroHubScreenState extends State<MacroHubScreen> {
  final _store = MacroStore.instance;
  final _search = TextEditingController();
  final _focus = FocusNode();
  bool _searching = false;
  bool _sortOpen = false;
  _HubTab _tab = _HubTab.shelf;
  _ShelfFilter _filter = _ShelfFilter.all;

  /// Bộ sưu tập đang chọn; rỗng là không lọc theo bộ sưu tập.
  String _collection = '';

  /// Ô % của mục "Tiến độ": lọc phim đã xem tới dưới hoặc bằng số này, hoặc từ số này trở lên.
  bool _percentAtLeast = false;
  final _percent = TextEditingController();
  final _percentFocus = FocusNode();
  _ShelfSort _sort = _ShelfSort.recent;
  String _source = '';
  String _genre = '';
  bool _mergeMode = false;
  final Set<String> _sel = {};

  @override
  void initState() {
    super.initState();
    widget.nav.addListener(_navChanged);
    widget.nav.ytBar = () => const YtNativeBar();
    widget.nav.onMacroMenu = _gearMenu;
    widget.nav.macroBack = _back;
    widget.nav.hubSelect = (i) => _selectTab(_HubTab.values[i.clamp(0, 2).toInt()]);
    _store.addListener(_changed);
    AppSettings.instance.addListener(_changed);
    _store.load().then((_) {
      if (mounted) setState(() {});
    });
    YtFast.init();
  }

  @override
  void dispose() {
    widget.nav.macroBar = null;
    widget.nav.onMacroMenu = null;
    widget.nav.macroBack = null;
    widget.nav.hubSelect = null;
    widget.nav.typing = false;
    widget.nav.removeListener(_navChanged);
    widget.nav.ytBar = null;
    _store.removeListener(_changed);
    AppSettings.instance.removeListener(_changed);
    _enterT?.cancel();
    _focus.dispose();
    _search.dispose();
    _percentFocus.dispose();
    _percent.dispose();
    super.dispose();
  }

  void _changed() {
    if (mounted) setState(() {});
  }

  /// Thanh tủ phim nằm trong dock: vẽ lại là báo dock vẽ lại theo.
  @override
  void setState(VoidCallback fn) {
    super.setState(fn);
    // Bảng lọc đóng (hoặc bỏ mục Tiến độ) thì ô % nhả bàn phím.
    if ((!_sortOpen || _filter != _ShelfFilter.progress) && _percentFocus.hasFocus) {
      _percentFocus.unfocus();
    }
    widget.nav.bump();
  }

  Timer? _enterT;
  AppTab _lastNavTab = AppTab.web;

  /// Dock báo đổi trạng thái rất thường (ẩn/hiện khi lướt, xổ công cụ...): không dựng lại cả màn vì thế.
  void _navChanged() {
    if (!mounted) return;
    final tab = widget.nav.tab;
    // Chuyển sang mục khác thì đóng bảng sắp xếp.
    if (_sortOpen && tab != AppTab.macro) setState(() => _sortOpen = false);
    if (tab == _lastNavTab) return;
    _lastNavTab = tab;
    _enterT?.cancel();
    if (tab == AppTab.macro) {
      // Làm mới sau khi trang đã trượt vào xong, để hiệu ứng chuyển mục không bị khựng.
      _enterT = Timer(const Duration(milliseconds: 700), () {
        if (mounted) setState(() {});
      });
    }
  }

  // ---------------------------------------------------------------- hành động

  /// Chọn được nhiều tệp .zip một lần; tệp nào hỏng thì báo riêng, các tệp còn lại vẫn nhập.
  Future<void> _importZip() async {
    final res = await FilePicker.platform.pickFiles(
        type: FileType.custom, allowedExtensions: ['zip'], allowMultiple: true, withData: true);
    final files = res?.files ?? const <PlatformFile>[];
    if (files.isEmpty) return;
    final many = files.length > 1;
    if (many && mounted) showToast(context, 'Đang nhập ${files.length} tệp…');
    final ok = <String, String>{}; // mã nguồn -> tên (hai tệp trùng nguồn chỉ tính một)
    final errors = <String>[];
    for (final f in files) {
      final label = many ? '${f.name}: ' : '';
      try {
        final bytes = f.bytes;
        if (bytes == null) throw const MacroError('Không đọc được tệp.');
        final r = await _store.importLocalAll(bytes);
        for (final e in r.ok) {
          ok[e.id] = e.name;
        }
        errors.addAll(r.errors.map((e) => '$label$e'));
      } catch (e) {
        errors.add('$label$e');
      }
    }
    if (!mounted) return;
    final shown = ok.values.take(6).join(', ');
    final names = ok.length > 6 ? '$shown và ${ok.length - 6} nguồn khác' : shown;
    final done = ok.isEmpty
        ? 'Chưa nhập được nguồn nào.'
        : (ok.length == 1 ? 'Đã nhập nguồn "$names".' : 'Đã nhập ${ok.length} nguồn: $names.');
    if (errors.isEmpty) {
      showToast(context, done);
      return;
    }
    // Có lỗi: hiện hộp thoại để đọc kịp tệp nào không nhập được.
    ScaffoldMessenger.maybeOf(context)?.hideCurrentSnackBar();
    await showNeoFloatingDialog<void>(
      context: context,
      builder: (ctx) => Padding(
        padding: const EdgeInsets.all(18),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(done, style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w800)),
            const SizedBox(height: 10),
            const Text('Không nhập được:',
                style: TextStyle(fontWeight: FontWeight.w900, color: AppColors.coralRedText)),
            const SizedBox(height: 4),
            ConstrainedBox(
              constraints: const BoxConstraints(maxHeight: 260),
              child: SingleChildScrollView(
                child: Text(errors.join('\n'), style: const TextStyle(fontSize: 12.5, height: 1.4)),
              ),
            ),
            const SizedBox(height: 12),
            Align(
              alignment: Alignment.centerRight,
              child: NeoPrimaryButton(text: 'Đóng', height: 38, onTap: () => Navigator.of(ctx).pop()),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _addRepoDialog() async {
    final link = TextEditingController();
    final name = TextEditingController();
    String error = '';
    bool busy = false;
    await showNeoFloatingDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setD) => Padding(
          padding: const EdgeInsets.all(18),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text('Thêm nguồn từ link',
                  style: TextStyle(fontSize: 17, fontWeight: FontWeight.w900)),
              const SizedBox(height: 10),
              TextField(
                controller: link,
                autofocus: true,
                keyboardType: TextInputType.url,
                decoration: const InputDecoration(
                    hintText: 'Link GitHub của kho hoặc plugin.json'),
              ),
              const SizedBox(height: 8),
              TextField(
                controller: name,
                decoration:
                    const InputDecoration(hintText: 'Tên gợi nhớ (không bắt buộc)'),
              ),
              if (error.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: Text(error,
                      style: const TextStyle(color: AppColors.coralRedText)),
                ),
              const SizedBox(height: 14),
              Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  Expanded(child: NeoSurfacePillButton(
                      text: 'Hủy', height: 38, onTap: () => Navigator.of(ctx).pop())),
                  const SizedBox(width: 10),
                  Expanded(child: NeoPrimaryButton(
                    text: busy ? 'Đang tải...' : 'Thêm',
                    height: 38,
                    enabled: !busy,
                    onTap: () async {
                      setD(() {
                        busy = true;
                        error = '';
                      });
                      try {
                        final repo = await _store.addRepo(link.text, name: name.text);
                        if (!mounted) return;
                        Navigator.of(ctx).pop();
                        _openStore(repoKey: repo.key, refresh: true);
                      } catch (e) {
                        setD(() {
                          busy = false;
                          error = '$e';
                        });
                      }
                    },
                  )),
                ],
              ),
            ],
          ),
        ),
      ),
    );
    link.dispose();
    name.dispose();
  }

  Future<void> _manageRepos() async {
    await showNeoFloatingDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setD) => Padding(
          padding: const EdgeInsets.all(18),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text('Quản lý nguồn của tôi',
                  style: TextStyle(fontSize: 17, fontWeight: FontWeight.w900)),
              const SizedBox(height: 10),
              if (_store.repos.isEmpty)
                const Text('Chưa có kho nào. Dùng "Thêm nguồn từ link".')
              else
                for (final r in List.of(_store.repos))
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 5),
                    child: Row(
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(r.name,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(fontWeight: FontWeight.w800)),
                              Text(r.url,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(fontSize: 11)),
                            ],
                          ),
                        ),
                        const SizedBox(width: 8),
                        TwoTapDeletePillButton(
                          onConfirmedDelete: () async {
                            await _store.removeRepo(r.key);
                            setD(() {});
                          },
                        ),
                      ],
                    ),
                  ),
              const SizedBox(height: 12),
              Align(
                alignment: Alignment.centerRight,
                child: NeoPrimaryButton(
                    text: 'Xong', height: 38, onTap: () => Navigator.of(ctx).pop()),
              ),
            ],
          ),
        ),
      ),
    );
    if (mounted) setState(() {});
  }

  Future<void> _checkSources() async {
    if (_store.installed.isEmpty) {
      showToast(context, 'Chưa có nguồn nào để kiểm tra.');
      return;
    }
    final online = await _store.checkSources();
    if (!mounted) return;
    showToast(context, online ? 'Kiểm tra xong.' : 'Mất mạng, đã dừng kiểm tra.');
  }

  void _openStore({String? repoKey, bool refresh = false}) {
    Navigator.of(context).push(lumiaRoute<void>((_) =>
        MacroStoreScreen(initialRepoKey: repoKey, refresh: refresh)));
  }

  void _gearMenu() {
    showNeoMenu(context, [
      NeoMenuItem('Thông tin về Macro', PhosphorIconsDuotone.info,
          () => showMacroInfoDialog(context)),
      NeoMenuItem('Kho tiện ích', PhosphorIconsDuotone.package, _openStore),
      NeoMenuItem('Kiểm tra nguồn', PhosphorIconsDuotone.shieldPlus, _checkSources),
      NeoMenuItem('Nhập macro (.zip)', PhosphorIconsDuotone.fileArrowUp, _importZip),
      NeoMenuItem('Thêm trang web làm nguồn', PhosphorIconsDuotone.globeSimple, _addWebSource),
      NeoMenuItem('Thêm nguồn từ link', PhosphorIconsDuotone.linkSimple, _addRepoDialog),
      NeoMenuItem('Quản lý nguồn của tôi', PhosphorIconsDuotone.folderOpen, _manageRepos),
      NeoMenuItem(
          _store.showAdult ? 'Ẩn nguồn 18+' : 'Hiện nguồn 18+',
          PhosphorIconsDuotone.eye, () {
        _store.showAdult = !_store.showAdult;
        _store.saveShelf();
      }),
    ]);
  }

  void _openItem(MovieItem item) {
    if (_mergeMode) {
      _pickForMerge(item);
      return;
    }
    if (item.merged.isNotEmpty) {
      _openGroup(item);
      return;
    }
    _openSingle(item);
  }

  /// Mở một bìa: bìa lưu từ tab Web thì mở thẳng link, còn lại vào trang phim của Macro.
  void _openSingle(MovieItem item) {
    // Bìa lưu từ tab Web: mở thẳng link tập đã lưu trong trình duyệt.
    if (item.isWeb) {
      _openWebOf(item);
      return;
    }
    Navigator.of(context)
        .push(cardsRoute<void>((_) => MovieDetailScreen(item: item)));
  }

  void _openWebOf(MovieItem m) {
    m.openedAt = DateTime.now().millisecondsSinceEpoch;
    _store.saveShelf();
    WebState.instance.openFromShelf
        ?.call(webUrlOf(m), m.isWeb ? m.key : 'm:${m.key}');
    widget.nav.select(AppTab.web);
  }

  /// Nhóm đã gộp: vào nhanh bằng link Macro chính, không có thì bằng link Web chính.
  void _openGroup(MovieItem primary, {bool web = false}) {
    final members = _store.membersOf(primary);
    MovieItem? pick(String key, bool Function(MovieItem) ok) {
      for (final m in members) {
        if (m.key == key && ok(m)) return m;
      }
      for (final m in members) {
        if (ok(m)) return m;
      }
      return null;
    }

    primary.openedAt = DateTime.now().millisecondsSinceEpoch;
    if (!web) {
      final m = pick(primary.mainMacro, (x) => !x.isWeb);
      if (m != null) {
        Navigator.of(context)
            .push(cardsRoute<void>((_) => MovieDetailScreen(item: m)));
        return;
      }
    }
    final w = pick(primary.mainWeb, (x) => x.isWeb) ?? pick(primary.mainWeb, (x) => true);
    if (w != null) _openWebOf(w);
  }

  // ------------------------------------------------------------ gộp nguồn

  void _toggleMerge() {
    setState(() {
      _mergeMode = !_mergeMode;
      _sel.clear();
    });
    if (_mergeMode) {
      showToast(context, 'Chọn các phim cùng tên cần gộp, rồi bấm Xong ở góc phải.');
    }
  }

  void _pickForMerge(MovieItem it) {
    setState(() {
      if (!_sel.remove(it.key)) {
        final first = _sel.isEmpty;
        _sel.add(it.key);
        // Chọn bìa đầu tiên thì tự chọn luôn các phim cùng tên (bỏ chọn được từng bìa).
        if (first) {
          final k = MacroStore.titleKey(it.title);
          if (k.length >= 2) {
            for (final o in _shelfItems()) {
              if (MacroStore.titleKey(o.title) == k) _sel.add(o.key);
            }
          }
        }
      }
    });
  }

  Future<void> _mergeDone() async {
    final list = [
      for (final k in _sel)
        if (_store.shelf[k] != null) _store.shelf[k]!
    ];
    if (list.length < 2) {
      showToast(context, 'Chọn ít nhất 2 phim để gộp.');
      return;
    }
    final ok = await showMergeSheet(context, list);
    if (ok && mounted) {
      setState(() {
        _mergeMode = false;
        _sel.clear();
      });
    }
  }

  Widget _mergeBar() {
    Widget pill(String text, VoidCallback onTap, {bool primary = false}) =>
        LuxButton(label: text, black: primary, height: 36, onTap: onTap);
    return Material(
      type: MaterialType.transparency,
      child: Row(
        children: [
          Expanded(
            child: GlassBox(
              blur: 0,
              height: 36,
              padding: const EdgeInsets.symmetric(horizontal: 14),
              child: Text('Gộp nguồn · đã chọn ${_sel.length}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w800)),
            ),
          ),
          const SizedBox(width: 8),
          pill('Hủy', _toggleMerge),
          const SizedBox(width: 8),
          pill('Xong', _mergeDone, primary: true),
        ],
      ),
    );
  }

  /// Dấu chọn phủ lên bìa khi đang ở chế độ gộp nguồn.
  Widget _selMark(MovieItem it, Widget child) {
    if (!_mergeMode) return child;
    final on = _sel.contains(it.key);
    return Stack(
      fit: StackFit.passthrough,
      children: [
        child,
        Positioned.fill(
          child: IgnorePointer(
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 160),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(18),
                border: Border.all(color: on ? Lux.thread : Colors.transparent, width: 3),
                color: on ? Lux.ink.withValues(alpha: 0.22) : Colors.transparent,
              ),
            ),
          ),
        ),
        Positioned(
          top: 8,
          right: 8,
          child: IgnorePointer(
            child: on
                ? Container(
                    width: 24,
                    height: 24,
                    decoration: const LuxDecoration(black: true, depth: 0, shadow: false),
                    child: const PhosphorIcon(PhosphorIconsDuotone.check, size: 15, color: Lux.goldOnBlack),
                  )
                : const PhosphorIcon(PhosphorIconsDuotone.circle, size: 22, color: Colors.white70),
          ),
        ),
      ],
    );
  }

  void _manageSources(MovieItem item) {
    final primary = _store.shelf[item.mergedInto] ?? item;
    void open(MovieItem m, bool web) {
      if (web) {
        _openWebOf(m);
      } else {
        Navigator.of(context).push(cardsRoute<void>((_) => MovieDetailScreen(item: m)));
      }
    }

    if (primary.merged.isEmpty) {
      showSingleSourceSheet(context, primary, onOpen: open);
    } else {
      showMergeSheet(context, [primary], manage: true, onOpen: open);
    }
  }

  void _itemMenu(MovieItem item) {
    showNeoMenu(context, [
      NeoMenuItem(item.favorite ? 'Bỏ yêu thích' : 'Yêu thích', PhosphorIconsDuotone.star,
          () => _store.toggleFavorite(item), filled: item.favorite),
      // Bìa web không có bảng thông tin phim nên mở bảng phân loại từ đây.
      if (item.isWeb)
        NeoMenuItem('Phân loại', PhosphorIconsDuotone.tag, () => showFilmMarks(context, item)),
      NeoMenuItem('Sửa bìa và tên', PhosphorIconsDuotone.pencilSimple,
          () => showEditInfoSheet(context, item,
              onPickStyle: () => _pickCoverStyle(item, own: true))),
      NeoMenuItem('Sửa bìa chung', PhosphorIconsDuotone.swatches,
          () => _pickCoverStyle(item)),
      NeoMenuItem('Quản lý nguồn', PhosphorIconsDuotone.link, () => _manageSources(item)),
      if (item.merged.isNotEmpty)
        NeoMenuItem('Mở bằng Web (link chính)', PhosphorIconsDuotone.globe,
            () => _openGroup(item, web: true)),
      NeoMenuItem('Xóa khỏi tủ (mất tiến độ)', PhosphorIconsDuotone.trash,
          () => _store.removeFromShelf(item),
          color: AppColors.coralRed),
    ], origin: Alignment.center);
  }

  /// Sửa tên phim: tên mới được giữ, không bị trang ghi đè khi tải lại.
  Future<void> _renameItem(MovieItem item) async {
    final c = TextEditingController(text: item.title);
    final name = await showGeneralDialog<String>(
      context: context,
      barrierDismissible: true,
      barrierLabel: 'Đóng',
      barrierColor: Colors.black45,
      transitionDuration: const Duration(milliseconds: 220),
      transitionBuilder: (ctx, a, _, child) => FadeTransition(
        opacity: a,
        child: ScaleTransition(
          scale: Tween<double>(begin: 0.92, end: 1)
              .animate(CurvedAnimation(parent: a, curve: Curves.easeOutCubic)),
          child: child,
        ),
      ),
      pageBuilder: (ctx, _, __) => SafeArea(
        child: Align(
          alignment: Alignment.center,
          child: Padding(
            padding: EdgeInsets.only(
                bottom: MediaQuery.of(ctx).viewInsets.bottom, left: 16, right: 16),
            child: Material(
              type: MaterialType.transparency,
              child: GlassBox(
                blur: 0,
                radius: 26,
                width: 340,
                tint: Colors.black,
                padding: const EdgeInsets.fromLTRB(18, 18, 18, 14),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text('Sửa tên phim',
                        style: TextStyle(
                            color: Colors.white,
                            fontSize: 15,
                            fontWeight: FontWeight.w800)),
                    const SizedBox(height: 12),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 14),
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(18),
                      ),
                      child: TextField(
                        controller: c,
                        autofocus: true,
                        maxLines: 3,
                        minLines: 1,
                        textInputAction: TextInputAction.done,
                        style: const TextStyle(
                            color: Colors.black87, fontSize: 14),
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
                        onSubmitted: (v) => Navigator.pop(ctx, v),
                      ),
                    ),
                    const SizedBox(height: 14),
                    Row(
                      children: [
                        Expanded(
                          child: LuxButton(label: 'Hủy', height: 40, expand: true, onTap: () => Navigator.pop(ctx)),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: LuxButton(
                              label: 'Lưu', black: true, height: 40, expand: true, onTap: () => Navigator.pop(ctx, c.text)),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
    c.dispose();
    if (name == null || !mounted) return;
    await _store.renameItem(item, name);
    if (mounted) setState(() {});
  }

  /// Thư viện kiểu bìa: xem trước từng kiểu bằng chính bìa này, chọn là đổi ngay
  /// cho mọi bìa. Kiểu "Hiện tại" là kiểu cũ nên luôn quay lại được.
  /// [own]: chọn kiểu riêng cho phim này; không thì đổi kiểu chung cho mọi bìa.
  Future<void> _pickCoverStyle(MovieItem item, {bool own = false}) async {
    final st = AppSettings.instance;
    final referer = _store.refererOf(item);
    await showModalBottomSheet<void>(
      context: context,
      backgroundColor: Colors.transparent,
      builder: (ctx) => ListenableBuilder(
        listenable: Listenable.merge([st, _store]),
        builder: (ctx, _) => Padding(
          padding: const EdgeInsets.fromLTRB(12, 0, 12, 16),
          child: GlassBox(
            blur: 0,
            radius: 28,
            padding: const EdgeInsets.fromLTRB(16, 16, 0, 16),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(own ? 'Bìa riêng cho phim này' : 'Bìa chung cho mọi phim',
                    style: TextStyle(fontSize: 14, fontWeight: FontWeight.w900)),
                const SizedBox(height: 12),
                SizedBox(
                  height: 190,
                  child: ListView.separated(
                    scrollDirection: Axis.horizontal,
                    padding: const EdgeInsets.only(right: 16),
                    itemCount: CoverStyles.names.length + (own ? 1 : 0),
                    separatorBuilder: (_, __) => const SizedBox(width: 12),
                    itemBuilder: (_, k) {
                      // Kiểu riêng: ô đầu tiên là "Theo bìa chung" (-1).
                      final i = own ? k - 1 : k;
                      final shown = i < 0 ? st.coverStyle : i;
                      final on = own ? item.coverStyle == i : st.coverStyle == i;
                      return GestureDetector(
                        behavior: HitTestBehavior.opaque,
                        onTap: () => own
                            ? _store.setCoverStyle(item, i)
                            : st.update(() => st.coverStyle = i),
                        child: SizedBox(
                          width: 104,
                          child: Column(
                            children: [
                              Expanded(
                                child: CoverStyles.frame(
                                    shown,
                                    16,
                                    (rad) => CoverImage(item.cover,
                                        referer: referer, radius: rad)),
                              ),
                              const SizedBox(height: 8),
                              Text(i < 0 ? 'Theo bìa chung' : CoverStyles.names[i],
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                      fontSize: 12,
                                      fontWeight: on
                                          ? FontWeight.w900
                                          : FontWeight.w600,
                                      color: on ? Lux.accentText(Lux.isDark(context)) : null)),
                              const SizedBox(height: 2),
                              PhosphorIcon(
                                  on
                                      ? PhosphorIconsDuotone.checkCircle
                                      : PhosphorIconsDuotone.circle,
                                  size: 16,
                                  duotoneSecondaryOpacity: on ? 1 : 0.2,
                                  color: on ? Lux.accentText(Lux.isDark(context)) : null),
                            ],
                          ),
                        ),
                      );
                    },
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  // ------------------------------------------------------------------- giao diện


  String get _q => foldVietnamese(_search.text.trim());

  void _selectTab(_HubTab t) {
    if (t == _tab) return;
    setState(() {
      _tab = t;
      _sortOpen = false;
      _searching = false;
      _search.clear();
    });
    widget.nav.heavy.value = t == _HubTab.youtube;
    widget.nav.setHubTab(t.index);
    _focus.unfocus();
  }

  void _openSearch() {
    setState(() {
      _searching = true;
      _sortOpen = false;
    });
  }

  void _closeSearch() {
    _focus.unfocus();
    setState(() {
      _searching = false;
      _search.clear();
    });
  }

  /// Lùi một bước trong Macro: đóng bảng đang mở, bỏ lọc tìm kiếm, rồi lùi trong YouTube.
  bool _back() {
    if (_searching) {
      _focus.unfocus();
      return true;
    }
    if (_mergeMode) {
      _toggleMerge();
      return true;
    }
    if (_sortOpen) {
      setState(() => _sortOpen = false);
      return true;
    }
    if (_tab == _HubTab.youtube && NativeYtScreen.handleBack()) {
      return true;
    }
    if (_search.text.isNotEmpty) {
      _closeSearch();
      return true;
    }
    return false;
  }

  void _toggleSort() {
    _focus.unfocus();
    setState(() => _sortOpen = !_sortOpen);
  }

  @override
  Widget build(BuildContext context) {
    final inset = dockInset(context);
    return Stack(
      children: [
        // Mỗi lớp có khóa cố định: bật/tắt lớp phía trên không làm dựng lại lớp khác.
        // Ở mục YouTube, lớp phủ trên ảnh nền theo màu sáng / tối của mục đó.
        Positioned.fill(
          key: const ValueKey('bg'),
          child: ListenableBuilder(
            listenable: AppSettings.instance,
            builder: (context, _) {
              final yt = _tab == _HubTab.youtube;
              return Theme(
                data: yt ? PaneLook.youtube.theme() : Theme.of(context),
                child: ColoredBox(
                  color: yt ? PaneLook.youtube.solid : Colors.transparent,
                  child: const GlassBackdrop(),
                ),
              );
            },
          ),
        ),
        Positioned.fill(
          key: const ValueKey('body'),
          child: SafeArea(
            bottom: false,
            child: Column(
              children: [
                // Đang gộp nguồn thì thanh gộp đứng vào chỗ hàng này.
                if (_tab != _HubTab.youtube)
                  Visibility(
                      visible: !(_mergeMode && _tab == _HubTab.shelf),
                      maintainSize: true,
                      maintainAnimation: true,
                      maintainState: true,
                      child: _topBar()),
                if (_store.checking) _checkBanner(),
                Expanded(
                  child: KeyedSubtree(
                    key: ValueKey(_tab),
                    child: switch (_tab) {
                      _HubTab.shelf => _shelf(inset),
                      _HubTab.mine => _mine(inset),
                      _HubTab.youtube => _youtube(inset),
                    },
                  ),
                ),
              ],
            ),
          ),
        ),
        // Dải trạng thái theo giao diện của mục YouTube: nền đặc thì cùng màu nền, trong suốt thì
        // để lộ ảnh nền; biểu tượng đổi sáng / tối cho dễ nhìn.
        if (_tab == _HubTab.youtube)
          Positioned(
            key: const ValueKey('yt-status'),
            left: 0,
            right: 0,
            top: 0,
            height: MediaQuery.paddingOf(context).top,
            child: ListenableBuilder(
              listenable: AppSettings.instance,
              builder: (_, __) => AnnotatedRegion<SystemUiOverlayStyle>(
                value: PaneLook.youtube.overlay,
                child: ColoredBox(color: PaneLook.youtube.page),
              ),
            ),
          ),
        if (_sortOpen)
          Positioned.fill(
            key: const ValueKey('sort-scrim'),
            child: GestureDetector(
              behavior: HitTestBehavior.translucent,
              onTap: () => setState(() => _sortOpen = false),
            ),
          ),
        if (_mergeMode && _tab == _HubTab.shelf)
          Positioned(
            key: const ValueKey('merge-bar'),
            top: MediaQuery.paddingOf(context).top + 8,
            left: 12,
            right: 12,
            child: _mergeBar(),
          ),
        _sortSheet(inset),
        if (_searching)
          SearchPopup(
            key: const ValueKey('search'),
            controller: _search,
            focusNode: _focus,
            hint: switch (_tab) {
              _HubTab.shelf => 'Tìm trong tủ phim',
              _HubTab.mine => 'Tìm nguồn',
              _HubTab.youtube => 'Tìm trên YouTube',
            },
            onChanged: (_) => setState(() {}),
            onClose: () {
              if (mounted) setState(() => _searching = false);
            },
          ),
      ],
    );
  }

  /// Mục YouTube: tìm, xem và nghe video, trang kênh, thư viện riêng theo bộ sưu tập.
  Widget _youtube(double inset) => NativeYtScreen(bottomPad: dockStackTop(inset) + 14);

  /// Hàng trên cùng: ô tìm ngắn, rồi từng nút tròn riêng.
  Widget _topBar() {
    final shelf = _tab == _HubTab.shelf;
    final dark = Lux.isDark(context);
    final cs = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 6, 12, 8),
      child: Row(children: [
        Expanded(
          child: GestureDetector(
            onTap: _openSearch,
            child: Container(
              height: kTopButton,
              padding: const EdgeInsets.symmetric(horizontal: 12),
              decoration: luxPanel(context, radius: 99),
              child: Row(children: [
                PhosphorIcon(PhosphorIconsDuotone.magnifyingGlass, size: 15, color: Lux.icon(dark)),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(_search.text.isNotEmpty ? _search.text : (shelf ? 'Tìm phim…' : 'Tìm nguồn…'),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(fontSize: 12.5, color: cs.onSurfaceVariant)),
                ),
              ]),
            ),
          ),
        ),
        _topIcon(PhosphorIconsDuotone.gearSix, _gearMenu, false),
        _topIcon(shelf ? PhosphorIconsDuotone.sortAscending : PhosphorIconsDuotone.squaresFour, _toggleSort, _sortOpen),
        if (shelf) _topIcon(PhosphorIconsDuotone.arrowsMerge, _toggleMerge, _mergeMode),
        if (_tab == _HubTab.mine && _store.mineView == 1) _topIcon(PhosphorIconsDuotone.images, _batchSources, false),
        _topIcon(PhosphorIconsDuotone.puzzlePiece, () => _selectTab(shelf ? _HubTab.mine : _HubTab.shelf), !shelf),
      ]),
    );
  }

  Widget _topIcon(PhosphorDuotoneIconData icon, VoidCallback onTap, bool active) => Padding(
        padding: const EdgeInsets.only(left: 7),
        child: LuxRoundButton(icon, size: kTopButton, black: active, onTap: onTap),
      );

  /// Bảng lọc và sắp xếp xổ từ dưới lên, ngay trên thanh ba mục.
  Widget _sortSheet(double inset) {
    final sources = {
      for (final i in _store.shelf.values)
        if (i.inShelf) i.extId
    }.toList();
    final open = _sortOpen;
    // Đang gõ ô % thì bảng nằm ngay trên bàn phím, không bị che.
    final keyboard = MediaQuery.viewInsetsOf(context).bottom;
    final screen = MediaQuery.sizeOf(context).height;
    return Positioned(
      key: const ValueKey('sort-sheet'),
      left: 12,
      right: 12,
      bottom: keyboard > 0 ? keyboard + 8 : dockStackTop(inset) + 16,
      child: IgnorePointer(
        ignoring: !open,
        child: AnimatedSlide(
          duration: const Duration(milliseconds: 340),
          curve: Curves.easeOutCubic,
          offset: open ? Offset.zero : const Offset(0, 0.5),
          child: AnimatedOpacity(
            duration: const Duration(milliseconds: 220),
            opacity: open ? 1 : 0,
            child: GlassBox(
              radius: 22,
              blur: 18,
              padding: const EdgeInsets.fromLTRB(14, 12, 14, 14),
              child: ConstrainedBox(
                constraints: BoxConstraints(
                    maxHeight: math.max(
                        120,
                        math.min(screen * 0.5,
                            screen - keyboard - MediaQuery.paddingOf(context).top - 40))),
                child: SingleChildScrollView(
                  physics: const BouncingScrollPhysics(),
                  child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: _tab == _HubTab.mine ? _mineViewSheet(open) : [
                  _sheetGroup(0, open, 'Cách xem', [
                    for (final m in const [0, 1, 2])
                      _chip(
                        switch (m) {
                          0 => 'Danh sách',
                          1 => 'Bìa vuốt ngang',
                          _ => 'Lưới bìa',
                        },
                        _store.viewMode == m,
                        () {
                          _store.viewMode = m;
                          _store.saveShelf();
                        },
                      ),
                  ]),
                  if (_store.viewMode == 2) ...[
                    const SizedBox(height: 10),
                    _sheetGroup(0, open, 'Số cột', [
                      for (final c in const [2, 3, 4, 5])
                        _chip(
                          '$c cột',
                          _store.gridCols == c,
                          () {
                            _store.gridCols = c;
                            _store.saveShelf();
                          },
                        ),
                    ]),
                  ],
                  const SizedBox(height: 10),
                  _sheetGroup(0, open, 'Hiển thị', [
                    for (final f in _ShelfFilter.values)
                      _chip(
                        f.label,
                        _filter == f,
                        () => setState(() {
                          _filter = f;
                          // "Tất cả" là bỏ luôn bộ sưu tập đang chọn.
                          if (f == _ShelfFilter.all) _collection = '';
                        }),
                      ),
                    if (_filter == _ShelfFilter.progress) _percentBox(),
                  ]),
                  const SizedBox(height: 10),
                  _sheetGroup(1, open, 'Bộ sưu tập', [
                    for (final c in [...kFilmTags, _kFavorite])
                      _chip(
                        c,
                        _collection == c,
                        // Bấm lại mục đang chọn để bỏ chọn.
                        () => setState(() => _collection = _collection == c ? '' : c),
                      ),
                  ]),
                  const SizedBox(height: 10),
                  _sheetGroup(2, open, 'Sắp xếp', [
                    for (final o in _ShelfSort.values)
                      _chip(
                        switch (o) {
                          _ShelfSort.recent => 'Mới xem',
                          _ShelfSort.name => 'Tên A-Z',
                          _ShelfSort.added => 'Mới thêm',
                          _ShelfSort.progressUp => 'Tiến độ thấp → cao',
                          _ShelfSort.progressDown => 'Tiến độ cao → thấp',
                        },
                        _sort == o,
                        () => setState(() => _sort = o),
                      ),
                  ]),
                  const SizedBox(height: 10),
                  _sheetGroup(2, open, 'Thể loại', [
                    for (final g in ['', ...kGenres])
                      _chip(g.isEmpty ? 'Mọi thể loại' : g, _genre == g,
                          () => setState(() => _genre = g)),
                  ]),
                  if (sources.length > 1) ...[
                    const SizedBox(height: 10),
                    _sheetGroup(2, open, 'Nguồn', [
                      for (final id in ['', ...sources])
                        _chip(
                          id.isEmpty
                              ? 'Mọi nguồn'
                              : (_store.byId(id)?.name ?? kExpiredSource),
                          _source == id,
                          () => setState(() => _source = id),
                        ),
                    ]),
                  ],
                ],
              ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _sheetGroup(int i, bool open, String title, List<Widget> chips) {
    return AnimatedSlide(
      duration: Duration(milliseconds: 320 + i * 90),
      curve: Curves.easeOutCubic,
      offset: open ? Offset.zero : const Offset(0, 0.9),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(title,
              style: TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w800,
                  color: Theme.of(context).colorScheme.onSurfaceVariant)),
          const SizedBox(height: 6),
          Wrap(spacing: 6, runSpacing: 6, crossAxisAlignment: WrapCrossAlignment.center, children: chips),
        ],
      ),
    );
  }

  /// Chọn chiều lọc (≤ hoặc ≥) và ô vuông điền số phần trăm của mục "Tiến độ".
  Widget _percentBox() {
    final cs = Theme.of(context).colorScheme;
    final style = TextStyle(fontSize: 12, fontWeight: FontWeight.w800, color: cs.onSurface);
    return Wrap(
      spacing: 6,
      runSpacing: 6,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        _chip('≤ Dưới', !_percentAtLeast, () => setState(() => _percentAtLeast = false)),
        _chip('≥ Trên', _percentAtLeast, () => setState(() => _percentAtLeast = true)),
        Row(mainAxisSize: MainAxisSize.min, children: [
          Container(
            width: 46,
            height: 30,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(8),
              border: Border.all(color: cs.onSurface.withValues(alpha: 0.45), width: 1.2),
            ),
            child: TextField(
              controller: _percent,
              focusNode: _percentFocus,
              keyboardType: TextInputType.number,
              textInputAction: TextInputAction.done,
              textAlign: TextAlign.center,
              inputFormatters: [
                FilteringTextInputFormatter.digitsOnly,
                LengthLimitingTextInputFormatter(3),
              ],
              style: style,
              decoration: const InputDecoration(
                isCollapsed: true,
                filled: false,
                hintText: '0-100',
                border: InputBorder.none,
                enabledBorder: InputBorder.none,
                focusedBorder: InputBorder.none,
                contentPadding: EdgeInsets.zero,
              ),
              // Chạm vào là bôi đen số cũ, gõ số mới đè lên luôn.
              onTap: () => _percent.selection =
                  TextSelection(baseOffset: 0, extentOffset: _percent.text.length),
              onChanged: (_) => setState(() {}),
            ),
          ),
          Text(' %', style: style),
        ]),
      ],
    );
  }

  Widget _chip(String label, bool selected, VoidCallback onTap) {
    final cs = Theme.of(context).colorScheme;
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 220),
        curve: Curves.easeOut,
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        decoration: LuxDecoration(black: selected, dark: Lux.isDark(context), depth: 2, shadow: false),
        child: Text(label,
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w800,
              color: selected ? Lux.goldOnBlack : cs.onSurface,
            )),
      ),
    );
  }

  Widget _checkBanner() {
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 0, 12, 6),
      child: GlassBox(
        blur: 0,
        radius: 16,
        padding: const EdgeInsets.fromLTRB(12, 6, 4, 6),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                      'Đang kiểm tra ${_store.checkDone}/${_store.checkTotal}'
                      '${_store.checkName.isEmpty ? '' : ': ${_store.checkName}'}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700)),
                  const SizedBox(height: 5),
                  LinearProgressIndicator(
                      minHeight: 3,
                      value: _store.checkTotal > 0
                          ? _store.checkDone / _store.checkTotal
                          : null),
                ],
              ),
            ),
            IconButton(
              iconSize: 20,
              icon: const PhosphorIcon(PhosphorIconsDuotone.stopCircle),
              onPressed: _store.checkStopping ? null : _store.stopCheck,
            ),
          ],
        ),
      ),
    );
  }

  // Khoảng trống dưới cùng để danh sách không bị nút nổi che.
  double _bottomPad(double inset) => dockStackTop(inset) + 16;

  // -------------------------------------------------------------------- Tủ phim

  List<MovieItem> _shelfItems() {
    final q = _q;
    final list = _store.shelf.values.where((i) {
      if (!i.inShelf) return false;
      if (i.mergedInto.isNotEmpty) return false;
      if (_genre.isNotEmpty && i.genre != _genre) return false;
      // Bìa gộp: xem hay tích ở nguồn nào cũng tính.
      final group = _group(i);
      switch (_filter) {
        case _ShelfFilter.all:
          break;
        case _ShelfFilter.watching:
          if (!group.any((m) => m.watching) || group.any(_completed)) return false;
        case _ShelfFilter.finished:
          if (!group.any(_completed)) return false;
        case _ShelfFilter.progress:
          // Ô trống thì chưa lọc.
          final limit = int.tryParse(_percent.text);
          if (limit != null) {
            final reached = _reached(i);
            if (_percentAtLeast ? reached < limit : reached > limit) return false;
          }
      }
      if (_collection == _kFavorite) {
        if (!group.any((m) => m.favorite)) return false;
      } else if (_collection.isNotEmpty && !group.any((m) => m.hasTag(_collection))) {
        return false;
      }
      if (_source.isNotEmpty && i.extId != _source) return false;
      if (q.isNotEmpty && !foldVietnamese(i.title).contains(q)) return false;
      return true;
    }).toList();
    switch (_sort) {
      case _ShelfSort.recent:
        list.sort((a, b) => b.openedAt.compareTo(a.openedAt));
      case _ShelfSort.name:
        list.sort((a, b) =>
            foldVietnamese(a.title).compareTo(foldVietnamese(b.title)));
      case _ShelfSort.added:
        list.sort((a, b) => b.addedAt.compareTo(a.addedAt));
      case _ShelfSort.progressUp:
      case _ShelfSort.progressDown:
        // Cùng phần trăm thì phim mới xem đứng trước.
        final reached = {for (final i in list) i.key: _reached(i)};
        final dir = _sort == _ShelfSort.progressUp ? 1 : -1;
        list.sort((a, b) {
          final c = reached[a.key]!.compareTo(reached[b.key]!) * dir;
          return c != 0 ? c : b.openedAt.compareTo(a.openedAt);
        });
    }
    return list;
  }

  /// Đã xem xong: movie chỉ cần xong một lần, phim bộ phải xong hết các tập. Bìa web không có
  /// danh sách tập nên chỉ phim lẻ xem tới gần hết mới tính là xong.
  bool _completed(MovieItem m) {
    if (m.isWeb) return m.info.isEmpty && m.progress >= 0.92;
    return MacroStore.isMovieTitle(m.title) ? m.done.isNotEmpty : m.finished;
  }

  /// Bìa đang xét cùng các bìa đã gộp vào nó.
  List<MovieItem> _group(MovieItem i) =>
      [i, for (final k in i.merged) if (_store.shelf[k] != null) _store.shelf[k]!];

  /// Đã xem tới bao nhiêu phần trăm (bìa gộp lấy nguồn xem được xa nhất).
  int _reached(MovieItem i) =>
      _group(i).map((m) => m.reachedPercent(completed: _completed(m))).reduce(math.max);

  List<Widget> _mineViewSheet(bool open) => [
        _sheetGroup(0, open, 'Cách xem', [
          for (final m in const [0, 1])
            _chip(m == 0 ? 'Danh sách' : 'Lưới bìa', _store.mineView == m, () {
              setState(() => _store.mineView = m);
              _store.saveShelf();
            }),
        ]),
        if (_store.mineView == 1) ...[
          const SizedBox(height: 10),
          _sheetGroup(0, open, 'Số cột', [
            for (final c in const [2, 3, 4, 5])
              _chip('$c cột', _store.mineCols == c, () {
                setState(() => _store.mineCols = c);
                _store.saveShelf();
              }),
          ]),
        ],
      ];

  Widget _shelf(double inset) {
    final items = _shelfItems();
    if (items.isEmpty) {
      // Tủ có phim mà bị lọc hết thì nói đúng là do bộ lọc.
      return EmptyHint(_store.shelf.values.any((i) => i.inShelf)
          ? 'Không có phim nào khớp bộ lọc.'
          : 'Tủ phim trống.\nVào "Nguồn trang", mở một nguồn rồi bấm vào phim để xem.');
    }
    switch (_store.viewMode) {
      case 1:
        return _ShelfCarousel(
          key: ValueKey('car${items.length}'),
          items: items,
          bottomPad: _bottomPad(inset),
          store: _store,
          onOpen: _openItem,
          onMenu: _itemMenu,
          wrap: _selMark,
        );
      case 2:
        final cols = _store.gridCols.clamp(2, 5);
        return GridView.builder(
          key: ValueKey('grid$cols'),
          padding: EdgeInsets.fromLTRB(12, 6, 12, _bottomPad(inset)),
          gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: cols,
            mainAxisSpacing: 14,
            crossAxisSpacing: 12,
            childAspectRatio: cols >= 4 ? 0.50 : 0.56,
          ),
          itemCount: items.length,
          itemBuilder: (_, i) {
            final it = items[i];
            return _RiseIn(
              index: i ~/ cols,
              child: _selMark(
                it,
                ShelfPoster(
                  item: it,
                  referer: _store.refererOf(it),
                  dense: cols >= 4,
                  raised: true,
                  onTap: () => _openItem(it),
                  onMenu: () => _itemMenu(it),
                ),
              ),
            );
          },
        );
      default:
        // reverse: mục đầu nằm sát đáy, danh sách mọc dần từ dưới lên.
        return ListView.builder(
          reverse: true,
          padding: EdgeInsets.fromLTRB(12, 6, 12, _bottomPad(inset)),
          itemCount: items.length,
          itemBuilder: (_, i) {
            final it = items[i];
            return _RiseIn(
              index: i,
              child: _selMark(
                it,
                MovieCard(
                  item: it,
                  sourceName:
                      '${_store.extOf(it)?.name ?? kExpiredSource}${it.genre.isEmpty ? '' : ' · ${it.genre}'}${it.merged.isEmpty ? '' : ' · gộp ${it.merged.length + 1} nguồn'}',
                  expired: _store.isExpired(it),
                  onTap: () => _openItem(it),
                  onMenu: () => _itemMenu(it),
                ),
              ),
            );
          },
        );
    }
  }

  Widget _tile(Widget child, {VoidCallback? onTap}) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 7),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: GlassBox(
          blur: 0,
          radius: 18,
          padding: const EdgeInsets.all(8),
          child: child,
        ),
      ),
    );
  }

  // ---------------------------------------------------------- Nguồn của tôi

  Widget _mine(double inset) {
    final q = _q;
    final list = _store.ordered
        .where((e) => _store.showAdult || !e.nsfw)
        .where((e) => q.isEmpty || foldVietnamese(e.name).contains(q))
        .toList();
    final webs = _store.webSources
        .where((w) => q.isEmpty || foldVietnamese('${w['name']} ${w['url']}').contains(q))
        .toList();
    final bad = list.where((e) => _store.broken.containsKey(e.id)).toList();
    final good = list.where((e) => !_store.broken.containsKey(e.id)).toList();
    if (q.isEmpty && list.isEmpty && webs.isEmpty) {
      return const Center(
        child: Padding(
          padding: EdgeInsets.all(32),
          child: Text('Chưa có nguồn nào. Bấm nút cài đặt phía trên để thêm.',
              textAlign: TextAlign.center, style: TextStyle(fontWeight: FontWeight.w800)),
        ),
      );
    }
    if (_store.mineView == 1) {
      final cols = _store.mineCols.clamp(2, 5);
      final all = <Widget Function(bool)>[
        for (final w in webs) (dense) => _webTile(w, dense),
        for (final e in [...good, ...bad]) (dense) => _mineTile(e, dense),
      ];
      return GridView.builder(
        key: ValueKey('mine-grid$cols'),
        reverse: true,
        padding: EdgeInsets.fromLTRB(12, 6, 12, _bottomPad(inset)),
        gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
          crossAxisCount: cols,
          mainAxisSpacing: 12,
          crossAxisSpacing: 10,
          childAspectRatio: cols >= 4 ? 0.56 : 0.64,
        ),
        itemCount: all.length,
        itemBuilder: (_, i) => _RiseIn(index: i ~/ cols, child: all[i](cols >= 4)),
      );
    }
    // Danh sách mọc từ dưới lên: nguồn tốt trước, rồi nguồn hết hạn, tiêu đề
    // của nhóm hết hạn nằm sau cùng (tức là ở phía trên các dòng của nó).
    final rows = <Widget>[
      for (final w in webs) _webRow(w),
      for (final e in good) _mineRow(e),
      for (final e in bad) _mineRow(e),
      if (bad.isNotEmpty)
        const Padding(
          padding: EdgeInsets.fromLTRB(4, 10, 4, 6),
          child: Text(kExpiredSource,
              style: TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w900,
                  color: AppColors.coralRedText)),
        ),
    ];
    return ListView.builder(
      reverse: true,
      padding: EdgeInsets.fromLTRB(12, 6, 12, _bottomPad(inset)),
      itemCount: rows.length,
      itemBuilder: (_, i) => _RiseIn(index: i, child: rows[i]),
    );
  }

  // ------------------------------------------- trang web tự thêm làm nguồn

  void _openWebSource(String url) {
    WebState.instance.openSource?.call(url);
    widget.nav.select(AppTab.web);
  }

  Widget _webBadge(String name, double size) => Container(
        width: size,
        height: size,
        alignment: Alignment.center,
        decoration: LuxDecoration(
            black: true, dark: Lux.isDark(context), radius: size * 0.28, depth: 2),
        child: Text(name.isEmpty ? '?' : String.fromCharCode(name.runes.first).toUpperCase(),
            style: TextStyle(
                fontSize: size * 0.42, fontWeight: FontWeight.w900, color: Lux.goldOnBlack)),
      );

  Widget _webRow(Map<String, String> w) => _tile(
        onTap: () => _openWebSource(w['url']!),
        Row(children: [
          GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: () => _webCoverPicker(w),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(10),
              child: SizedBox(width: 40, height: 40, child: _webCover(w)),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(w['name']!,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w800)),
              Text(w['url']!,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontSize: 11)),
            ]),
          ),
          GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: () => _webMenu(w),
            child: const Padding(
              padding: EdgeInsets.all(6),
              child: PhosphorIcon(PhosphorIconsDuotone.dotsThreeVertical, size: 18),
            ),
          ),
        ]),
      );

  /// Mặc định: chữ cái đầu trên nền nhạt, giống nguồn chưa đổi bìa.
  Widget _webPlain(Map<String, String> w) => ColoredBox(
        color: Theme.of(context).colorScheme.primary.withValues(alpha: 0.14),
        child: Center(
          child: FractionallySizedBox(
            widthFactor: 0.62,
            child: AspectRatio(
              aspectRatio: 1,
              child: LayoutBuilder(builder: (_, box) => _webBadge(w['name']!, box.maxWidth)),
            ),
          ),
        ),
      );

  Widget _webCover(Map<String, String> w) => _coverArt(w['cover'] ?? '', () => _webPlain(w), _webPlain(w));

  Widget _webTile(Map<String, String> w, bool dense) => _sourceTile(
      dense: dense,
      art: _webCover(w),
      name: w['name']!,
      onTap: () => _openWebSource(w['url']!),
      onMenu: () => _webMenu(w));

  Future<void> _webCoverPicker(Map<String, String> w) => _pickSourceCover(
      original: _webPlain(w),
      current: w['cover'] ?? '',
      apply: (cover) => _store.setWebCover(w['url']!, cover));

  void _webMenu(Map<String, String> w) {
    showNeoMenu(context, [
      NeoMenuItem('Đổi ảnh bìa', PhosphorIconsDuotone.image, () => _webCoverPicker(w)),
      NeoMenuItem('Đổi tên', PhosphorIconsDuotone.pencilSimple, () => _renameWebSource(w)),
      NeoMenuItem('Xóa khỏi nguồn', PhosphorIconsDuotone.trash,
          () => _store.removeWebSource(w['url']!)),
    ]);
  }

  Future<void> _addWebSource() async {
    final link = TextEditingController();
    final name = TextEditingController();
    var error = '';
    await showNeoFloatingDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setD) => Padding(
          padding: const EdgeInsets.all(18),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text('Thêm trang web làm nguồn',
                  style: TextStyle(fontSize: 17, fontWeight: FontWeight.w900)),
              const SizedBox(height: 10),
              TextField(
                controller: link,
                autofocus: true,
                keyboardType: TextInputType.url,
                decoration: const InputDecoration(hintText: 'Địa chỉ trang web'),
              ),
              const SizedBox(height: 8),
              TextField(
                controller: name,
                decoration: const InputDecoration(hintText: 'Tên gợi nhớ (không bắt buộc)'),
              ),
              if (error.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: Text(error, style: const TextStyle(color: AppColors.coralRedText)),
                ),
              const SizedBox(height: 14),
              Row(mainAxisAlignment: MainAxisAlignment.end, children: [
                Expanded(child: NeoSurfacePillButton(
                    text: 'Hủy', height: 38, onTap: () => Navigator.of(ctx).pop())),
                const SizedBox(width: 10),
                Expanded(child: NeoPrimaryButton(
                  text: 'Thêm',
                  height: 38,
                  onTap: () async {
                    final input = link.text.trim();
                    if (!input.contains('.') || input.contains(' ')) {
                      setD(() => error = 'Nhập địa chỉ trang web, ví dụ: tenmien.com');
                      return;
                    }
                    final nav = Navigator.of(ctx);
                    final added = await _store.addWebSource(
                        name.text, WebState.instance.resolve(input));
                    nav.pop();
                    if (mounted && !added) showToast(context, 'Trang này đã có rồi.');
                  },
                )),
              ]),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _renameWebSource(Map<String, String> w) async {
    final name = TextEditingController(text: w['name']);
    await showNeoFloatingDialog<void>(
      context: context,
      builder: (ctx) => Padding(
        padding: const EdgeInsets.all(18),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text('Đổi tên nguồn',
                style: TextStyle(fontSize: 17, fontWeight: FontWeight.w900)),
            const SizedBox(height: 10),
            TextField(controller: name, autofocus: true),
            const SizedBox(height: 14),
            Row(mainAxisAlignment: MainAxisAlignment.end, children: [
              Expanded(child: NeoSurfacePillButton(text: 'Hủy', height: 38, onTap: () => Navigator.of(ctx).pop())),
              const SizedBox(width: 10),
              Expanded(child: NeoPrimaryButton(
                text: 'Lưu',
                height: 38,
                onTap: () {
                  _store.renameWebSource(w['url']!, name.text);
                  Navigator.of(ctx).pop();
                },
              )),
            ]),
          ],
        ),
      ),
    );
  }

  /// Bìa một nguồn: ảnh đã đổi (mẫu / ảnh từ máy), mặc định là biểu tượng của nguồn trên nền nhạt.
  Widget _sourceCover(MacroInfo e) {
    final cover = e.userConfig['_cover'] ?? '';
    final plain = ColoredBox(
      color: Theme.of(context).colorScheme.primary.withValues(alpha: 0.14),
      child: Center(
        child: FractionallySizedBox(
          widthFactor: 0.62,
          child: AspectRatio(
            aspectRatio: 1,
            child: LayoutBuilder(
                builder: (_, box) => CoverImage(e.icon,
                    width: box.maxWidth, height: box.maxWidth, radius: box.maxWidth * 0.24)),
          ),
        ),
      ),
    );
    return _coverArt(cover, () => plain, _iconFill(e));
  }

  Widget _coverArt(String cover, Widget Function() plain, Widget original) {
    if (CoverTemplate.isTemplate(cover)) {
      return CoverTemplate(cover, original: original);
    }
    if (cover.startsWith('f:')) {
      return Image.file(File(cover.substring(2)),
          fit: BoxFit.cover, cacheWidth: 720, errorBuilder: (_, __, ___) => plain());
    }
    return plain();
  }

  Widget _iconFill(MacroInfo e) => LayoutBuilder(
      builder: (_, box) => CoverImage(e.icon, width: box.maxWidth, height: box.maxHeight, radius: 0));

  Widget _mineTile(MacroInfo e, bool dense) => _sourceTile(
      dense: dense,
      art: _sourceCover(e),
      name: e.name,
      pinned: _store.pinned.contains(e.id),
      broken: _store.broken[e.id] != null,
      onTap: () => Navigator.of(context).push(curtainRoute<void>((_) => MacroBrowseScreen(ext: e))),
      onMenu: () => _mineMenu(e));

  Widget _sourceTile({
    required bool dense,
    required Widget art,
    required String name,
    required VoidCallback onTap,
    required VoidCallback onMenu,
    bool pinned = false,
    bool broken = false,
  }) {
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      onLongPress: onMenu,
      child: GridCard(
        child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Expanded(
            child: Stack(
              fit: StackFit.expand,
              children: [
                ClipRRect(borderRadius: BorderRadius.circular(10), child: art),
                if (pinned)
                  const Positioned(
                      left: 4, top: 4, child: PhosphorIcon(PhosphorIconsDuotone.pushPin, size: 16, color: Colors.white)),
                Positioned(
                  right: 2,
                  top: 2,
                  child: GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTap: onMenu,
                    child: Container(
                      padding: const EdgeInsets.all(3),
                      decoration: const BoxDecoration(color: Colors.black45, shape: BoxShape.circle),
                      child: const PhosphorIcon(PhosphorIconsDuotone.dotsThreeVertical, size: 16, color: Colors.white),
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 4),
          // Chừa đúng hai dòng để mọi ảnh cao bằng nhau.
          SizedBox(
            height: MediaQuery.textScalerOf(context).scale(dense ? 10.5 : 12.5) * 1.2 * 2 + 2,
            child: Center(
              child: Text(name,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  textAlign: TextAlign.center,
                  style: TextStyle(
                      fontSize: dense ? 10.5 : 12.5,
                      height: 1.2,
                      fontWeight: FontWeight.w800,
                      color: broken ? AppColors.coralRedText : null)),
            ),
          ),
        ],
      )),
    );
  }

  void _mineMenu(MacroInfo e) {
    final pinned = _store.pinned.contains(e.id);
    showNeoMenu(context, [
      NeoMenuItem('Đổi ảnh bìa', PhosphorIconsDuotone.image, () => _sourceCoverPicker(e)),
      NeoMenuItem(pinned ? 'Bỏ ghim' : 'Ghim', PhosphorIconsDuotone.pushPin, () => _store.togglePin(e.id),
          filled: pinned),
      NeoMenuItem('Tùy chỉnh / gỡ nguồn', PhosphorIconsDuotone.slidersHorizontal, () => _manage(e)),
    ]);
  }

  Future<void> _sourceCoverPicker(MacroInfo e) => _pickSourceCover(
      original: _iconFill(e),
      current: e.userConfig['_cover'] ?? '',
      apply: (cover) => _store.setCover(e, cover));

  Future<void> _pickSourceCover(
      {required Widget original, required String current, required Future<void> Function(String) apply}) async {
    final r = await showCoverPicker(context, original: original, current: current, aspect: 3 / 4);
    if (r == null || !mounted) return;
    if (r != 'import') {
      await apply(r);
      return;
    }
    try {
      final f = await importCoverImage('src_cov');
      if (f != null) await apply(f);
    } catch (_) {
      if (mounted) showToast(context, 'Không đặt được ảnh bìa này.');
    }
  }

  Future<void> _batchSources() => showBatchCover(context, folder: 'src_cov', aspect: 3 / 4, targets: [
        for (final w in _store.webSources)
          CoverTarget(
            name: w['name']!,
            preview: () => _webCover(w),
            original: () => _webPlain(w),
            apply: (cover) => _store.setWebCover(w['url']!, cover),
          ),
        for (final e in _store.ordered.where((e) => _store.showAdult || !e.nsfw))
          CoverTarget(
            name: e.name,
            preview: () => _sourceCover(e),
            original: () => _iconFill(e),
            apply: (cover) => _store.setCover(e, cover),
          ),
      ]);

  Widget _mineRow(MacroInfo e) {
    final broken = _store.broken[e.id];
    final pinned = _store.pinned.contains(e.id);
    return _tile(
      onTap: () => Navigator.of(context)
          .push(curtainRoute<void>((_) => MacroBrowseScreen(ext: e))),
      Row(
        children: [
          GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: () => _sourceCoverPicker(e),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(10),
              child: SizedBox(width: 40, height: 40, child: _sourceCover(e)),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(e.name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w800,
                        color: broken != null ? AppColors.coralRedText : null)),
                Text(broken ?? (e.site.isEmpty ? e.author : e.site),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontSize: 11)),
              ],
            ),
          ),
          GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: () => _store.togglePin(e.id),
            child: Padding(
              padding: const EdgeInsets.all(6),
              child: PhosphorIcon(PhosphorIconsDuotone.pushPin,
                  size: 18,
                  color: pinned ? Lux.thread : null,
                  duotoneSecondaryOpacity: pinned ? 1 : 0.2),
            ),
          ),
          GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: () => _manage(e),
            child: const Padding(
              padding: EdgeInsets.all(6),
              child: PhosphorIcon(PhosphorIconsDuotone.slidersHorizontal, size: 18),
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _manage(MacroInfo e) async {
    var threads = e.threads;
    var delay = e.delayMs;
    final domain = TextEditingController(text: e.userConfig['DOMAIN'] ?? '');
    await showNeoFloatingDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setD) => ConstrainedBox(
          constraints:
              BoxConstraints(maxHeight: MediaQuery.of(ctx).size.height * 0.8),
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(18),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(e.name,
                    style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w900)),
                const SizedBox(height: 8),
                _infoRow('Tác giả', e.author),
                _infoRow('Phiên bản', 'v${e.version}'),
                _infoRow('Trang chính', e.source),
                _infoRow('Loại', e.type),
                if (e.locale.isNotEmpty) _infoRow('Ngôn ngữ', e.locale),
                const SizedBox(height: 8),
                NeoStepper(
                  label: 'Số luồng tải',
                  value: threads.toDouble(),
                  min: 1,
                  max: 10,
                  step: 1,
                  format: (v) => '${v.round()}',
                  onChanged: (v) => setD(() => threads = v.round()),
                ),
                NeoStepper(
                  label: 'Giãn cách (ms)',
                  value: delay.toDouble(),
                  min: 0,
                  max: 5000,
                  step: 100,
                  format: (v) => '${v.round()}',
                  onChanged: (v) => setD(() => delay = v.round()),
                ),
                const SizedBox(height: 6),
                TextField(
                  controller: domain,
                  keyboardType: TextInputType.url,
                  decoration: const InputDecoration(
                      labelText: 'DOMAIN (đổi khi trang chuyển tên miền)'),
                ),
                const SizedBox(height: 14),
                Row(
                  children: [
                    TwoTapDeletePillButton(
                      label: 'Gỡ nguồn',
                      onConfirmedDelete: () async {
                        Navigator.of(ctx).pop();
                        await _store.uninstall(e);
                      },
                    ),
                    const SizedBox(width: 10),
                    Expanded(child: NeoPrimaryButton(
                      text: 'Lưu',
                      height: 38,
                      onTap: () async {
                        e.userConfig['_threads'] = '$threads';
                        e.userConfig['_delay'] = '$delay';
                        final d = domain.text.trim();
                        if (d.isEmpty) {
                          e.userConfig.remove('DOMAIN');
                        } else if (isSafePublicUrl(d)) {
                          e.userConfig['DOMAIN'] = d;
                        } else {
                          showToast(ctx, 'DOMAIN phải là địa chỉ http/https công khai.');
                          return;
                        }
                        Navigator.of(ctx).pop();
                        await _store.saveConfig(e);
                      },
                    )),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
    domain.dispose();
  }

  Widget _infoRow(String k, String v) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 2),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SizedBox(
                width: 92,
                child: Text(k,
                    style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700))),
            Expanded(child: Text(v.isEmpty ? '—' : v, style: const TextStyle(fontSize: 12.5))),
          ],
        ),
      );
}

/// Mục danh sách trồi lên từ dưới (mục đầu tiên trước, các mục sau nối tiếp).
class _RiseIn extends StatelessWidget {
  const _RiseIn({required this.index, required this.child});

  final int index;
  final Widget child;

  @override
  Widget build(BuildContext context) => index > 9 ? child : RiseIn(index: index, child: child);
}

/// Thanh ba mục "nhảy lên" mỗi lần chuyển sang Macro.
class _JumpIn extends StatefulWidget {
  const _JumpIn({required this.active, required this.child});

  final bool active;
  final Widget child;

  @override
  State<_JumpIn> createState() => _JumpInState();
}

class _JumpInState extends State<_JumpIn> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 560),
      value: widget.active ? 1 : 0);
  late final Animation<double> _t =
      CurvedAnimation(parent: _c, curve: Curves.easeOutCubic);

  @override
  void didUpdateWidget(_JumpIn old) {
    super.didUpdateWidget(old);
    if (widget.active && !old.active) _c.forward(from: 0);
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _t,
      builder: (_, c) {
        final v = _t.value;
        return Opacity(
          opacity: (v * 2).clamp(0.0, 1.0),
          child: Transform.translate(
            offset: Offset(0, (1 - v) * 46),
            child: Transform.scale(scale: 0.85 + 0.15 * v, child: c),
          ),
        );
      },
      child: widget.child,
    );
  }
}

/// Kiểu bìa phim vuốt ngang: bìa lớn ở giữa, vuốt từ phải sang trái để xem tiếp.
class _ShelfCarousel extends StatefulWidget {
  const _ShelfCarousel({
    super.key,
    required this.items,
    required this.bottomPad,
    required this.store,
    required this.onOpen,
    required this.onMenu,
    this.wrap,
  });

  final Widget Function(MovieItem, Widget)? wrap;
  final List<MovieItem> items;
  final double bottomPad;
  final MacroStore store;
  final void Function(MovieItem) onOpen;
  final void Function(MovieItem) onMenu;

  @override
  State<_ShelfCarousel> createState() => _ShelfCarouselState();
}

class _ShelfCarouselState extends State<_ShelfCarousel> {
  final _page = PageController(viewportFraction: 0.62);

  @override
  void dispose() {
    _page.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    // Chừa trọn chỗ cho thanh Tủ phim phía dưới, bìa thấp hơn để thấy đủ tên
    // phim và thanh tiến độ.
    return Padding(
      padding: EdgeInsets.only(bottom: widget.bottomPad - 6, top: 8),
      child: LayoutBuilder(
        builder: (context, box) {
          final cardH = (box.maxHeight * 0.9).clamp(220.0, 430.0).toDouble();
          return PageView.builder(
            controller: _page,
            itemCount: widget.items.length,
            itemBuilder: (_, i) {
              final it = widget.items[i];
              return AnimatedBuilder(
                animation: _page,
                builder: (_, child) {
                  var d = 1.0;
                  if (_page.hasClients && _page.position.haveDimensions) {
                    d = ((_page.page ?? _page.initialPage.toDouble()) - i).abs();
                  } else {
                    d = i.toDouble();
                  }
                  final t = (1 - (d * 0.22)).clamp(0.72, 1.0).toDouble();
                  return Center(
                    child: Transform.scale(
                      scale: t,
                      child: Opacity(
                          opacity: (1 - d * 0.35).clamp(0.45, 1.0).toDouble(),
                          child: child),
                    ),
                  );
                },
                child: SizedBox(
                  height: cardH,
                  child: (widget.wrap ?? (_, c) => c)(
                    it,
                    ShelfPoster(
                      item: it,
                      referer: widget.store.refererOf(it),
                      big: true,
                      onTap: () => widget.onOpen(it),
                      onMenu: () => widget.onMenu(it),
                    ),
                  ),
                ),
              );
            },
          );
        },
      ),
    );
  }
}
