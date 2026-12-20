import 'dart:async';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';

import '../../core/app_settings.dart';
import '../../core/text_utils.dart';
import '../../core/theme/app_colors.dart';
import '../../core/toast.dart';
import '../../core/widgets/floating_nav.dart';
import '../../core/widgets/glass.dart';
import '../../core/widgets/neo_components.dart';
import '../../core/widgets/neo_controls.dart';
import '../../core/widgets/neo_liquid_droplet.dart';
import '../settings/app_settings_screen.dart';
import '../web/web_state.dart';
import 'macro_browse_screen.dart';
import 'macro_info_dialog.dart';
import 'macro_models.dart';
import 'macro_store.dart';
import 'macro_store_screen.dart';
import 'macro_widgets.dart';
import '../../core/widgets/cat_route.dart';
import '../../core/widgets/search_popup.dart';
import 'movie_detail_screen.dart';
import 'youtube_view.dart';

enum _HubTab { shelf, mine, youtube }

enum _ShelfFilter { all, watching, favorite }

enum _ShelfSort { recent, name, added }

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
  bool _ytOpen = false;
  _HubTab _tab = _HubTab.shelf;
  _ShelfFilter _filter = _ShelfFilter.all;
  _ShelfSort _sort = _ShelfSort.recent;
  String _source = '';

  @override
  void initState() {
    super.initState();
    widget.nav.addListener(_navChanged);
    widget.nav.macroBar = (ctx) => _bar();
    widget.nav.onMacroMenu = _gearMenu;
    widget.nav.macroBack = _back;
    _store.addListener(_changed);
    _store.load().then((_) {
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    widget.nav.macroBar = null;
    widget.nav.onMacroMenu = null;
    widget.nav.macroBack = null;
    widget.nav.typing = false;
    widget.nav.removeListener(_navChanged);
    _store.removeListener(_changed);
    _focus.dispose();
    _search.dispose();
    super.dispose();
  }

  void _changed() {
    if (mounted) setState(() {});
  }

  /// Thanh tủ phim nằm trong dock: vẽ lại là báo dock vẽ lại theo.
  @override
  void setState(VoidCallback fn) {
    super.setState(fn);
    widget.nav.bump();
  }

  void _navChanged() {
    if (!mounted) return;
    // Xổ ba mục hoặc chuyển sang mục khác thì đóng bảng sắp xếp.
    if (_sortOpen && widget.nav.tab != AppTab.macro) {
      _sortOpen = false;
    }
    setState(() {});
  }

  // ---------------------------------------------------------------- hành động

  Future<void> _importZip() async {
    final res = await FilePicker.platform
        .pickFiles(type: FileType.custom, allowedExtensions: ['zip'], withData: true);
    final bytes = res?.files.single.bytes;
    if (bytes == null) return;
    try {
      final info = await _store.importLocal(bytes);
      if (mounted) showToast(context, 'Đã nhập nguồn "${info.name}".');
    } catch (e) {
      if (mounted) showToast(context, '$e');
    }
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
                  NeoSurfacePillButton(
                      text: 'Hủy', height: 38, onTap: () => Navigator.of(ctx).pop()),
                  const SizedBox(width: 10),
                  NeoPrimaryButton(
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
                  ),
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
    Navigator.of(context).push(MaterialPageRoute<void>(
        builder: (_) =>
            MacroStoreScreen(initialRepoKey: repoKey, refresh: refresh)));
  }

  void _gearMenu() {
    showNeoMenu(context, [
      NeoMenuItem('Kho tiện ích', Icons.inventory_2_outlined, _openStore),
      NeoMenuItem('Cài đặt giao diện chung', Icons.tune_rounded, () {
        Navigator.of(context).push(MaterialPageRoute<void>(
            builder: (_) => const AppSettingsScreen()));
      }),
      NeoMenuItem('Kiểm tra nguồn', Icons.health_and_safety_outlined, _checkSources),
      NeoMenuItem('Nhập macro (.zip)', Icons.file_open_outlined, _importZip),
      NeoMenuItem('Thêm nguồn từ link', Icons.add_link_rounded, _addRepoDialog),
      NeoMenuItem('Quản lý nguồn của tôi', Icons.folder_open_rounded, _manageRepos),
      NeoMenuItem(
          _store.showAdult ? 'Ẩn nguồn 18+' : 'Hiện nguồn 18+',
          Icons.visibility_outlined, () {
        _store.showAdult = !_store.showAdult;
        _store.saveShelf();
      }),
    ]);
  }

  void _openItem(MovieItem item) {
    // Bìa lưu từ tab Web: mở thẳng link tập đã lưu trong trình duyệt.
    if (item.isWeb) {
      item.openedAt = DateTime.now().millisecondsSinceEpoch;
      _store.saveShelf();
      WebState.instance.openFromShelf
          ?.call(item.resumeUrl.isNotEmpty ? item.resumeUrl : item.url, item.key);
      widget.nav.select(AppTab.web);
      return;
    }
    Navigator.of(context)
        .push(catRoute<void>((_) => MovieDetailScreen(item: item)));
  }

  void _itemMenu(MovieItem item) {
    showNeoMenu(context, [
      NeoMenuItem(item.favorite ? 'Bỏ yêu thích' : 'Yêu thích',
          item.favorite ? Icons.star_outline_rounded : Icons.star_rounded,
          () => _store.toggleFavorite(item)),
      NeoMenuItem('Sửa tên', Icons.edit_rounded, () => _renameItem(item)),
      NeoMenuItem('Sửa bìa chung', Icons.style_rounded,
          () => _pickCoverStyle(item)),
      NeoMenuItem('Sửa bìa riêng', Icons.auto_awesome_rounded,
          () => _pickCoverStyle(item, own: true)),
      NeoMenuItem('Xóa khỏi tủ (mất tiến độ)', Icons.delete_outline_rounded,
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
                          child: GestureDetector(
                            onTap: () => Navigator.pop(ctx),
                            child: const GlassBox(
                              blur: 0,
                              height: 40,
                              child: Text('Hủy',
                                  style: TextStyle(
                                      fontSize: 13,
                                      fontWeight: FontWeight.w800)),
                            ),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: GestureDetector(
                            onTap: () => Navigator.pop(ctx, c.text),
                            child: GlassBox(
                              blur: 0,
                              height: 40,
                              tint: const Color(0xFFFFB400),
                              child: const Text('Lưu',
                                  style: TextStyle(
                                      color: Colors.black87,
                                      fontSize: 13,
                                      fontWeight: FontWeight.w900)),
                            ),
                          ),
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
                                      color: on
                                          ? const Color(0xFFE08A00)
                                          : null)),
                              const SizedBox(height: 2),
                              Icon(
                                  on
                                      ? Icons.check_circle_rounded
                                      : Icons.circle_outlined,
                                  size: 16,
                                  color: on ? const Color(0xFFE08A00) : null),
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

  static const double _barH = 42;
  static const double _tabsTotal = 116;

  String get _q => foldVietnamese(_search.text.trim());

  String _tabLabel(_HubTab t) => switch (t) {
        _HubTab.shelf => 'Tủ phim',
        _HubTab.mine => 'Nguồn trang',
        _HubTab.youtube => 'YouTube',
      };

  void _selectTab(_HubTab t) {
    if (t == _tab) return;
    setState(() {
      _tab = t;
      _sortOpen = false;
      _ytOpen = false;
      _searching = false;
      _search.clear();
    });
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
    if (_sortOpen) {
      setState(() => _sortOpen = false);
      return true;
    }
    if (_ytOpen) {
      setState(() => _ytOpen = false);
      return true;
    }
    if (_tab == _HubTab.youtube && YouTubeView.handleBack()) return true;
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
    final inset = MediaQuery.paddingOf(context).bottom;
    return Stack(
      children: [
        const Positioned.fill(child: GlassBackdrop()),
        Positioned.fill(
          child: SafeArea(
            bottom: false,
            child: Column(
              children: [
                _topRow(),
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
        if (_sortOpen)
          Positioned.fill(
            child: GestureDetector(
              behavior: HitTestBehavior.translucent,
              onTap: () => setState(() => _sortOpen = false),
            ),
          ),
        _sortSheet(inset),
        Positioned(
          left: 0,
          right: 0,
          bottom: dockStackTop(inset) + 8,
          child: IgnorePointer(
            ignoring: !(_ytOpen && _tab == _HubTab.youtube),
            child: AnimatedSlide(
              duration: const Duration(milliseconds: 240),
              curve: Curves.easeOutCubic,
              offset: (_ytOpen && _tab == _HubTab.youtube)
                  ? Offset.zero
                  : const Offset(0, 0.6),
              child: AnimatedOpacity(
                duration: const Duration(milliseconds: 200),
                opacity: (_ytOpen && _tab == _HubTab.youtube) ? 1 : 0,
                child: const YouTubeBar(),
              ),
            ),
          ),
        ),
        if (_searching)
          SearchPopup(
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

  /// Mục YouTube: xem như trình duyệt, thư viện riêng theo bộ sưu tập, cửa sổ phát nhỏ.
  Widget _youtube(double inset) => YouTubeView(bottomPad: _bottomPad(inset));

  /// Hàng trên cùng: chấm than (mô tả) bên trái, cài đặt bên phải, không tiêu đề.
  Widget _topRow() {
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 8, 12, 6),
      child: Row(
        children: [
          _glassIcon(Icons.info_outline_rounded,
              () => showMacroInfoDialog(context)),
          const Spacer(),
        ],
      ),
    );
  }

  Widget _glassIcon(IconData icon, VoidCallback onTap) {
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: GlassBox(
        width: 32,
        height: 32,
        blur: 0,
        child: Icon(icon,
            size: 16, color: Theme.of(context).colorScheme.onSurface),
      ),
    );
  }

  /// Thanh kính nằm đúng chỗ thanh địa chỉ web: ba mục + tìm kiếm + sắp xếp.
  Widget _bar() {
    final shelf = _tab == _HubTab.shelf;
    final w = _tabsTotal + 34 + (shelf ? 34 : 0) + 6 + (_search.text.isNotEmpty ? 100 : 0);
    return FittedBox(
      fit: BoxFit.scaleDown,
      alignment: Alignment.centerLeft,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 260),
        curve: Curves.easeOutCubic,
        width: w,
        height: 34,
        child: AnimatedSwitcher(
          duration: const Duration(milliseconds: 220),
          child: _tabsRow(shelf),
        ),
      ),
    );
  }

  /// Ba mục (Tủ phim, Nguồn trang, YouTube) gom vào một nút; bấm thì xổ lên chọn.
  void _pickTab() {
    const icons = {
      _HubTab.shelf: Icons.video_library_outlined,
      _HubTab.mine: Icons.extension_outlined,
      _HubTab.youtube: Icons.smart_display_outlined,
    };
    showNeoMenu(
      context,
      [
        for (final t in _HubTab.values)
          NeoMenuItem(
            _tabLabel(t),
            t == _tab ? Icons.check_rounded : icons[t]!,
            () => _selectTab(t),
            color: t == _tab ? const Color(0xFF1D5CD6) : null,
            tintText: t == _tab,
          ),
      ],
      origin: Alignment.bottomLeft,
    );
  }

  Widget _tabsRow(bool shelf) {
    final cs = Theme.of(context).colorScheme;
    return Row(
      key: const ValueKey('tabs'),
      children: [
        GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: _pickTab,
          child: Container(
            width: _tabsTotal,
            height: 30,
            padding: const EdgeInsets.symmetric(horizontal: 12),
            decoration: BoxDecoration(
              color: cs.onSurface.withValues(alpha: 0.08),
              borderRadius: BorderRadius.circular(15),
            ),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    _tabLabel(_tab),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                        fontSize: 12.5, fontWeight: FontWeight.w800, color: cs.onSurface),
                  ),
                ),
                Icon(Icons.keyboard_arrow_up_rounded, size: 20, color: cs.onSurface),
              ],
            ),
          ),
        ),
        if (_tab == _HubTab.youtube)
          GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: () => setState(() => _ytOpen = !_ytOpen),
            child: SizedBox(
              width: 34,
              height: 34,
              child: AnimatedRotation(
                turns: _ytOpen ? 0.5 : 0,
                duration: const Duration(milliseconds: 220),
                child: Icon(Icons.keyboard_arrow_up_rounded,
                    size: 24, color: cs.onSurface),
              ),
            ),
          ),
        if (_search.text.isEmpty)
          _barIcon(Icons.search_rounded, _openSearch, false)
        else
          // Đang lọc: chữ tìm hiện ở thanh dưới; bấm để sửa, bấm × để xóa.
          GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: _openSearch,
            child: Container(
              width: 96,
              height: 28,
              margin: const EdgeInsets.only(left: 4),
              padding: const EdgeInsets.only(left: 8),
              decoration: BoxDecoration(
                color: cs.onSurface.withValues(alpha: 0.08),
                borderRadius: BorderRadius.circular(14),
              ),
              child: Row(
                children: [
                  Expanded(
                    child: Text(_search.text,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700)),
                  ),
                  GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTap: _closeSearch,
                    child: const Padding(
                      padding: EdgeInsets.all(5),
                      child: Icon(Icons.close_rounded, size: 15),
                    ),
                  ),
                ],
              ),
            ),
          ),
        if (shelf) _barIcon(Icons.sort_rounded, _toggleSort, _sortOpen),
      ],
    );
  }

  Widget _barIcon(IconData icon, VoidCallback onTap, bool active) {
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: SizedBox(
        width: 34,
        height: 34,
        child: Icon(icon,
            size: 19,
            color: active
                ? const Color(0xFF1D5CD6)
                : Theme.of(context).colorScheme.onSurface),
      ),
    );
  }

  Widget _searchRow() {
    final cs = Theme.of(context).colorScheme;
    return Row(
      key: const ValueKey('search'),
      children: [
        const SizedBox(width: 10),
        Icon(Icons.search_rounded, size: 17, color: cs.onSurfaceVariant),
        const SizedBox(width: 6),
        Expanded(
          child: TextField(
            controller: _search,
            focusNode: _focus,
            textInputAction: TextInputAction.search,
            style: const TextStyle(fontSize: 13),
            decoration: InputDecoration(
              isDense: true,
              filled: false,
              border: InputBorder.none,
              enabledBorder: InputBorder.none,
              focusedBorder: InputBorder.none,
              contentPadding: EdgeInsets.zero,
              hintText: switch (_tab) {
                _HubTab.shelf => 'Tìm trong tủ phim',
                _HubTab.mine => 'Tìm nguồn',
                _HubTab.youtube => 'Tìm trên YouTube',
              },
            ),
            onChanged: (_) => setState(() {}),
          ),
        ),
        GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: _closeSearch,
          child: const SizedBox(
            width: 34,
            height: 34,
            child: Icon(Icons.close_rounded, size: 18),
          ),
        ),
      ],
    );
  }

  /// Bảng lọc và sắp xếp xổ từ dưới lên, ngay trên thanh ba mục.
  Widget _sortSheet(double inset) {
    final sources = {
      for (final i in _store.shelf.values)
        if (i.inShelf) i.extId
    }.toList();
    final open = _sortOpen;
    return Positioned(
      left: 12,
      right: 12,
      bottom: dockStackTop(inset) + 8,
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
                    maxHeight: MediaQuery.sizeOf(context).height * 0.5),
                child: SingleChildScrollView(
                  physics: const BouncingScrollPhysics(),
                  child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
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
                        switch (f) {
                          _ShelfFilter.all => 'Tất cả',
                          _ShelfFilter.watching => 'Đang xem',
                          _ShelfFilter.favorite => 'Yêu thích',
                        },
                        _filter == f,
                        () => setState(() => _filter = f),
                      ),
                  ]),
                  const SizedBox(height: 10),
                  _sheetGroup(1, open, 'Sắp xếp', [
                    for (final o in _ShelfSort.values)
                      _chip(
                        switch (o) {
                          _ShelfSort.recent => 'Mới xem',
                          _ShelfSort.name => 'Tên A-Z',
                          _ShelfSort.added => 'Mới thêm',
                        },
                        _sort == o,
                        () => setState(() => _sort = o),
                      ),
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
      curve: Curves.easeOutBack,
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
          Wrap(spacing: 6, runSpacing: 6, children: chips),
        ],
      ),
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
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(99),
          color: selected
              ? const Color(0xFFFFD66B).withValues(alpha: 0.85)
              : Colors.white.withValues(alpha: 0.28),
          border: Border.all(
              color: Colors.white.withValues(alpha: selected ? 0.9 : 0.55)),
        ),
        child: Text(label,
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w800,
              color: selected ? const Color(0xFF17130F) : cs.onSurface,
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
              icon: const Icon(Icons.stop_circle_rounded),
              onPressed: _store.checkStopping ? null : _store.stopCheck,
            ),
          ],
        ),
      ),
    );
  }

  // Khoảng trống dưới cùng để danh sách không bị nút nổi che.
  double _bottomPad(double inset) => dockStackTop(inset) + 14;

  // -------------------------------------------------------------------- Tủ phim

  List<MovieItem> _shelfItems() {
    final q = _q;
    final list = _store.shelf.values.where((i) {
      if (!i.inShelf) return false;
      if (_filter == _ShelfFilter.watching && !(i.watching && !i.finished)) {
        return false;
      }
      if (_filter == _ShelfFilter.favorite && !i.favorite) return false;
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
    }
    return list;
  }

  Widget _shelf(double inset) {
    final items = _shelfItems();
    if (items.isEmpty) {
      return const EmptyHint(
          'Tủ phim trống.\nVào "Nguồn trang", mở một nguồn rồi bấm vào phim để xem.');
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
        );
      case 2:
        final cols = _store.gridCols.clamp(2, 5);
        return GridView.builder(
          key: ValueKey('grid$cols'),
          reverse: true,
          padding: EdgeInsets.fromLTRB(12, 6, 12, _bottomPad(inset)),
          gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: cols,
            mainAxisSpacing: 10,
            crossAxisSpacing: 10,
            childAspectRatio: cols >= 4 ? 0.52 : 0.58,
          ),
          itemCount: items.length,
          itemBuilder: (_, i) {
            final it = items[i];
            return _RiseIn(
              index: i ~/ cols,
              child: ShelfPoster(
                item: it,
                referer: _store.refererOf(it),
                dense: cols >= 4,
                onTap: () => _openItem(it),
                onMenu: () => _itemMenu(it),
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
              child: MovieCard(
                item: it,
                sourceName: _store.extOf(it)?.name ?? kExpiredSource,
                expired: _store.isExpired(it),
                onTap: () => _openItem(it),
                onMenu: () => _itemMenu(it),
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
    if (list.isEmpty) {
      return const EmptyHint(
          'Chưa cài nguồn nào.\nVào "Kho tiện ích" để cài, hoặc bánh răng > "Nhập macro".',
          icon: Icons.extension_outlined);
    }
    final bad = list.where((e) => _store.broken.containsKey(e.id)).toList();
    final good = list.where((e) => !_store.broken.containsKey(e.id)).toList();
    // Danh sách mọc từ dưới lên: nguồn tốt trước, rồi nguồn hết hạn, tiêu đề
    // của nhóm hết hạn nằm sau cùng (tức là ở phía trên các dòng của nó).
    final rows = <Widget>[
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

  Widget _mineRow(MacroInfo e) {
    final broken = _store.broken[e.id];
    final pinned = _store.pinned.contains(e.id);
    return _tile(
      onTap: () => Navigator.of(context).push(
          MaterialPageRoute<void>(builder: (_) => MacroBrowseScreen(ext: e))),
      Row(
        children: [
          CoverImage(e.icon, width: 36, height: 36, radius: 10),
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
              child: Icon(
                  pinned ? Icons.push_pin_rounded : Icons.push_pin_outlined,
                  size: 18),
            ),
          ),
          GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: () => _manage(e),
            child: const Padding(
              padding: EdgeInsets.all(6),
              child: Icon(Icons.tune_rounded, size: 18),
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
                    const Spacer(),
                    NeoPrimaryButton(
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
                    ),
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
  Widget build(BuildContext context) {
    if (index > 9) return child;
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: 1),
      duration: Duration(milliseconds: 380 + index * 60),
      curve: Curves.easeOutCubic,
      builder: (_, v, c) => Opacity(
        opacity: v.clamp(0.0, 1.0),
        child: Transform.translate(offset: Offset(0, (1 - v) * 42), child: c),
      ),
      child: child,
    );
  }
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
      CurvedAnimation(parent: _c, curve: Curves.easeOutBack);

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
  });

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
                  child: ShelfPoster(
                    item: it,
                    referer: widget.store.refererOf(it),
                    big: true,
                    onTap: () => widget.onOpen(it),
                    onMenu: () => widget.onMenu(it),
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
