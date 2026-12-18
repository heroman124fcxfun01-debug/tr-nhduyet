import 'dart:async';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';

import '../../core/text_utils.dart';
import '../../core/theme/app_colors.dart';
import '../../core/toast.dart';
import '../../core/widgets/floating_nav.dart';
import '../../core/widgets/glass.dart';
import '../../core/widgets/neo_components.dart';
import '../../core/widgets/neo_controls.dart';
import '../../core/widgets/neo_liquid_droplet.dart';
import 'macro_browse_screen.dart';
import 'macro_info_dialog.dart';
import 'macro_models.dart';
import 'macro_store.dart';
import 'macro_widgets.dart';
import 'movie_detail_screen.dart';

enum _HubTab { shelf, store, mine }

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
  _HubTab _tab = _HubTab.shelf;
  _ShelfFilter _filter = _ShelfFilter.all;
  _ShelfSort _sort = _ShelfSort.recent;
  String _source = '';
  String _repoKey = '';
  String _repoError = '';
  bool _repoLoading = false;
  final Set<String> _busy = {};

  @override
  void initState() {
    super.initState();
    widget.nav.addListener(_navChanged);
    _store.addListener(_changed);
    _store.load().then((_) {
      if (!mounted) return;
      if (_store.repos.isNotEmpty && _repoKey.isEmpty) {
        _repoKey = _store.repos.first.key;
      }
      setState(() {});
    });
  }

  @override
  void dispose() {
    widget.nav.removeListener(_navChanged);
    _store.removeListener(_changed);
    _focus.dispose();
    _search.dispose();
    super.dispose();
  }

  void _changed() {
    if (mounted) setState(() {});
  }

  void _navChanged() {
    if (!mounted) return;
    // Xổ ba mục hoặc chuyển sang mục khác thì đóng bảng sắp xếp.
    if (_sortOpen && (widget.nav.expanded || widget.nav.tab != AppTab.macro)) {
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
                        setState(() {
                          _tab = _HubTab.store;
                          _repoKey = repo.key;
                        });
                        unawaited(_loadRepo(force: true));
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
                            if (_repoKey == r.key) {
                              _repoKey = _store.repos.isEmpty
                                  ? ''
                                  : _store.repos.first.key;
                            }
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

  Future<void> _loadRepo({bool force = false}) async {
    if (_repoKey.isEmpty) return;
    setState(() {
      _repoLoading = true;
      _repoError = '';
    });
    try {
      await _store.loadRepo(_repoKey, force: force);
    } catch (e) {
      _repoError = '$e';
    }
    if (mounted) setState(() => _repoLoading = false);
  }

  Future<void> _install(MacroInfo info) async {
    setState(() => _busy.add(info.id));
    try {
      await _store.install(info);
      if (mounted) showToast(context, 'Đã cài "${info.name}".');
    } catch (e) {
      if (mounted) showToast(context, '$e');
    }
    if (mounted) setState(() => _busy.remove(info.id));
  }

  void _gearMenu() {
    showNeoMenu(context, [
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
    Navigator.of(context).push(MaterialPageRoute<void>(
        builder: (_) => MovieDetailScreen(item: item)));
  }

  void _itemMenu(MovieItem item) {
    showNeoMenu(context, [
      NeoMenuItem(item.favorite ? 'Bỏ yêu thích' : 'Yêu thích',
          item.favorite ? Icons.star_outline_rounded : Icons.star_rounded,
          () => _store.toggleFavorite(item)),
      NeoMenuItem('Xóa khỏi tủ (mất tiến độ)', Icons.delete_outline_rounded,
          () => _store.removeFromShelf(item),
          color: AppColors.coralRed),
    ]);
  }

  // ------------------------------------------------------------------- giao diện

  static const double _barH = 42;
  static const List<double> _tabW = [64, 84, 96];

  String get _q => foldVietnamese(_search.text.trim());

  String _tabLabel(_HubTab t) => switch (t) {
        _HubTab.shelf => 'Tủ phim',
        _HubTab.store => 'Kho tiện ích',
        _HubTab.mine => 'Nguồn của tôi',
      };

  void _selectTab(_HubTab t) {
    if (t == _tab) return;
    setState(() {
      _tab = t;
      _sortOpen = false;
      _searching = false;
      _search.clear();
    });
    _focus.unfocus();
    if (t == _HubTab.store) _loadRepo();
  }

  void _openSearch() {
    setState(() {
      _searching = true;
      _sortOpen = false;
    });
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _focus.requestFocus();
    });
  }

  void _closeSearch() {
    _focus.unfocus();
    setState(() {
      _searching = false;
      _search.clear();
    });
  }

  void _toggleSort() {
    _focus.unfocus();
    setState(() => _sortOpen = !_sortOpen);
  }

  @override
  Widget build(BuildContext context) {
    final inset = MediaQuery.paddingOf(context).bottom;
    if (_store.repos.isNotEmpty &&
        !_store.repos.any((r) => r.key == _repoKey)) {
      _repoKey = _store.repos.first.key;
    }
    return Stack(
      children: [
        const Positioned.fill(child: _GlassBackdrop()),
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
                      _HubTab.store => _storeTab(inset),
                      _HubTab.mine => _mine(inset),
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
        FloatingNav(nav: widget.nav, address: _bar()),
      ],
    );
  }

  /// Hàng trên cùng: chấm than (mô tả) bên trái, cài đặt bên phải, không tiêu đề.
  Widget _topRow() {
    final showRepo = _tab == _HubTab.store && _store.repos.isNotEmpty;
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 8, 12, 6),
      child: Row(
        children: [
          _glassIcon(Icons.info_outline_rounded,
              () => showMacroInfoDialog(context)),
          const SizedBox(width: 8),
          Expanded(
            child: AnimatedSwitcher(
              duration: const Duration(milliseconds: 220),
              child: showRepo
                  ? Row(
                      key: const ValueKey('repo'),
                      children: [
                        Expanded(
                          child: NeoDropdown<String>(
                            compact: true,
                            expand: true,
                            title: 'Chọn kho',
                            values: [for (final r in _store.repos) r.key],
                            selected: _repoKey,
                            labelOf: (k) =>
                                _store.repos.firstWhere((r) => r.key == k).name,
                            onChanged: (k) {
                              setState(() => _repoKey = k);
                              _loadRepo();
                            },
                          ),
                        ),
                        const SizedBox(width: 8),
                        _glassIcon(Icons.refresh_rounded,
                            () => _loadRepo(force: true)),
                      ],
                    )
                  : const SizedBox.shrink(key: ValueKey('none')),
            ),
          ),
          const SizedBox(width: 8),
          _glassIcon(Icons.settings_rounded, _gearMenu),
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
    final w = 244.0 + 34 + (shelf ? 34 : 0) + 6;
    return _JumpIn(
      active: widget.nav.tab == AppTab.macro,
      child: GlassBox(
        height: _barH,
        padding: const EdgeInsets.symmetric(horizontal: 4),
        child: FittedBox(
          fit: BoxFit.scaleDown,
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 260),
            curve: Curves.easeOutCubic,
            width: w,
            height: 34,
            child: AnimatedSwitcher(
              duration: const Duration(milliseconds: 220),
              child: _searching ? _searchRow() : _tabsRow(shelf),
            ),
          ),
        ),
      ),
    );
  }

  Widget _tabsRow(bool shelf) {
    final cs = Theme.of(context).colorScheme;
    final i = _tab.index;
    var left = 0.0;
    for (var k = 0; k < i; k++) {
      left += _tabW[k];
    }
    return Row(
      key: const ValueKey('tabs'),
      children: [
        SizedBox(
          width: 244,
          height: 34,
          child: Stack(
            children: [
              AnimatedPositioned(
                duration: const Duration(milliseconds: 380),
                curve: Curves.easeOutBack,
                left: left,
                width: _tabW[i],
                top: 0,
                bottom: 0,
                child: const NeoLiquidGlassDropletPill(
                  child: SizedBox.expand(),
                ),
              ),
              Row(
                children: [
                  for (final t in _HubTab.values)
                    SizedBox(
                      width: _tabW[t.index],
                      child: GestureDetector(
                        behavior: HitTestBehavior.opaque,
                        onTap: () => _selectTab(t),
                        child: Center(
                          child: Text(
                            _tabLabel(t),
                            maxLines: 1,
                            style: TextStyle(
                              fontSize: 11.5,
                              fontWeight:
                                  t == _tab ? FontWeight.w800 : FontWeight.w500,
                              color: cs.onSurface,
                            ),
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ],
          ),
        ),
        _barIcon(Icons.search_rounded, _openSearch, false),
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
                _HubTab.store => 'Tìm trong kho',
                _HubTab.mine => 'Tìm nguồn',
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
      bottom: inset + 68,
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
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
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
  double _bottomPad(double inset) => inset + 84;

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
          'Tủ phim trống.\nVào "Nguồn của tôi", mở một nguồn rồi bấm vào phim để xem.');
    }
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

  // ------------------------------------------------------------- Kho tiện ích

  Widget _storeTab(double inset) {
    if (_store.repos.isEmpty) {
      return const EmptyHint(
          'Chưa có kho nào.\nBấm bánh răng > "Thêm nguồn từ link" và dán link GitHub của kho.',
          icon: Icons.inventory_2_outlined);
    }
    final q = _q;
    final items = (_store.repoItems[_repoKey] ?? const <MacroInfo>[])
        .where((e) => _store.showAdult || !e.nsfw)
        .where((e) => q.isEmpty || foldVietnamese(e.name).contains(q))
        .toList();
    if (_repoLoading) return const Center(child: CircularProgressIndicator());
    if (_repoError.isNotEmpty) {
      return EmptyHint(_repoError, icon: Icons.cloud_off_rounded);
    }
    if (items.isEmpty) {
      return const EmptyHint('Kho này chưa có nguồn phim nào.');
    }
    return ListView.builder(
      reverse: true,
      padding: EdgeInsets.fromLTRB(12, 6, 12, _bottomPad(inset)),
      itemCount: items.length,
      itemBuilder: (_, i) => _RiseIn(index: i, child: _storeRow(items[i])),
    );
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

  Widget _storeRow(MacroInfo info) {
    final have = _store.byId(info.id);
    final update = have != null && info.version > have.version;
    final busy = _busy.contains(info.id);
    return _tile(
      Row(
        children: [
          CoverImage(info.icon, width: 36, height: 36, radius: 10),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(info.name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                        fontSize: 13, fontWeight: FontWeight.w800)),
                Text(
                    '${info.author.isEmpty ? 'Không rõ tác giả' : info.author} · v${info.version}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontSize: 11)),
              ],
            ),
          ),
          const SizedBox(width: 8),
          if (have != null && !update)
            const Text('Đã cài', style: TextStyle(fontSize: 11.5))
          else
            NeoPrimaryButton(
              text: busy ? '...' : (update ? 'Cập nhật' : 'Cài'),
              height: 30,
              enabled: !busy,
              onTap: () => _install(info),
            ),
        ],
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

/// Nền có vài đốm màu mờ để lớp kính trong suốt nhìn ra là kính.
class _GlassBackdrop extends StatelessWidget {
  const _GlassBackdrop();

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    Widget blob(Color c, Alignment a, double size) => Align(
          alignment: a,
          child: Container(
            width: size,
            height: size,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              gradient: RadialGradient(colors: [
                c.withValues(alpha: dark ? 0.22 : 0.32),
                c.withValues(alpha: 0),
              ]),
            ),
          ),
        );
    return IgnorePointer(
      child: Stack(
        children: [
          blob(const Color(0xFF7FB5FF), const Alignment(-1.1, -0.7), 380),
          blob(const Color(0xFFFFB3D9), const Alignment(1.1, 0.5), 360),
        ],
      ),
    );
  }
}
