import 'package:flutter/material.dart';
import 'package:phosphor_flutter/phosphor_flutter.dart';

import '../../../core/widgets/cat_route.dart';

import '../../../core/toast.dart';
import '../../../core/theme/lux.dart';
import '../../../core/widgets/floating_nav.dart';
import '../../../core/widgets/glass.dart';
import '../../../core/widgets/lumia_dots.dart';
import '../../../core/widgets/rise_in.dart';
import 'macro_models.dart';
import 'macro_store.dart';
import 'macro_widgets.dart';
import 'movie_detail_screen.dart';

/// Thanh đáy riêng của trang duyệt (thấp hơn dock chính).
const double _kBarH = kTopButton + 2;

/// Duyệt một nguồn: các danh mục (home/genre), lưới áp phích, tìm kiếm.
class MacroBrowseScreen extends StatefulWidget {
  const MacroBrowseScreen({super.key, required this.ext});

  final MacroInfo ext;

  @override
  State<MacroBrowseScreen> createState() => _MacroBrowseScreenState();
}

class _MacroBrowseScreenState extends State<MacroBrowseScreen> {
  final _store = MacroStore.instance;
  final _search = TextEditingController();
  final _scroll = ScrollController();

  List<MacroTab> _tabs = [];
  int _tabIndex = 0;
  final List<MovieItem> _items = [];
  String _next = '';
  String _query = '';
  bool _loading = true;
  bool _more = false;
  String _error = '';

  /// Mỗi lần đổi danh mục hay tìm kiếm là một "đợt" mới; kết quả đợt cũ bị bỏ.
  int _round = 0;

  @override
  void initState() {
    super.initState();
    _scroll.addListener(() {
      if (_scroll.position.pixels > _scroll.position.maxScrollExtent - 400) {
        _loadMore();
      }
    });
    _start();
  }

  @override
  void dispose() {
    _scroll.dispose();
    _searchFocus.dispose();
    _search.dispose();
    super.dispose();
  }

  Future<void> _start() async {
    setState(() {
      _loading = true;
      _error = '';
    });
    try {
      final tabs = <MacroTab>[];
      for (final key in const ['home', 'genre']) {
        if (widget.ext.scripts[key] == null) continue;
        try {
          tabs.addAll(await _store.tabs(widget.ext, key));
        } catch (e) {
          if (tabs.isEmpty && key == 'genre') rethrow;
        }
      }
      _tabs = tabs;
      if (_tabs.isEmpty) {
        throw const MacroError('Nguồn này không có danh mục nào để duyệt.');
      }
      await _loadFirst();
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = '$e';
      });
    }
  }

  Future<void> _loadFirst() async {
    final round = ++_round;
    setState(() {
      _items.clear();
      _next = '';
      _loading = true;
      _error = '';
    });
    try {
      final page = _query.isNotEmpty
          ? await _store.search(widget.ext, _query, '', stale: () => round != _round)
          : await _store.list(widget.ext, _tabs[_tabIndex], '',
              stale: () => round != _round);
      if (!mounted || round != _round) return;
      setState(() {
        _items.addAll(page.items);
        _next = page.next;
        _loading = false;
      });
      if (_items.isEmpty) setState(() => _error = 'Không có phim nào.');
    } catch (e) {
      if (!mounted || round != _round) return;
      setState(() {
        _loading = false;
        _error = '$e';
      });
    }
  }

  Future<void> _loadMore() async {
    if (_loading || _more || _next.isEmpty) return;
    final round = _round;
    setState(() => _more = true);
    try {
      final page = _query.isNotEmpty
          ? await _store.search(widget.ext, _query, _next, stale: () => round != _round)
          : await _store.list(widget.ext, _tabs[_tabIndex], _next,
              stale: () => round != _round);
      if (!mounted || round != _round) return;
      final seen = {for (final i in _items) i.url};
      setState(() {
        _items.addAll(page.items.where((i) => seen.add(i.url)));
        _next = page.items.isEmpty ? '' : page.next;
        _more = false;
      });
    } catch (e) {
      if (!mounted || round != _round) return;
      setState(() {
        _more = false;
        _next = '';
      });
      showToast(context, '$e');
    }
  }

  void _doSearch(String q) {
    _query = q.trim();
    _loadFirst();
  }

  bool _searchMode = false;
  final _searchFocus = FocusNode();

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final canSearch = widget.ext.scripts['search'] != null;
    final inset = MediaQuery.paddingOf(context).bottom;
    final showTabs = _tabs.length > 1 && _query.isEmpty && !_searchMode;
    // Chừa chỗ cho thanh viên thuốc ở đáy (và hàng mục phía trên nó).
    final bottomPad = inset + kDockBottom + _kBarH + 14 + (showTabs ? 40 : 0);
    return Scaffold(
      body: Stack(
        children: [
          const Positioned.fill(child: GlassBackdrop()),
          Positioned.fill(
            child: SafeArea(
              bottom: false,
              child: _body(bottomPad),
            ),
          ),
          Positioned(
            left: 12,
            right: 12,
            bottom: inset + kDockBottom,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                // Các mục: mới cập nhật, xem nhiều... nằm ngay trên thanh viên thuốc.
                if (showTabs)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: _tabBar(cs),
                  ),
                SizedBox(
                  height: _kBarH,
                  child: _searchMode
                      ? Container(
                          padding: const EdgeInsets.symmetric(horizontal: 6),
                          decoration: raisedPill(cs),
                          child: _searchRow(cs),
                        )
                      : _nameRow(cs, canSearch),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  /// Một viên thuốc dài có viền, nằm trên thanh dưới: các mục, giọt nước nhảy qua mục đang chọn.
  Widget _tabBar(ColorScheme cs) {
    final n = _tabs.length;
    return Container(
      height: _kBarH,
      padding: const EdgeInsets.all(3),
      decoration: raisedPill(cs),
      child: LayoutBuilder(builder: (context, box) {
        // Ít mục thì chia đều; nhiều mục thì mỗi mục rộng tối thiểu 82 và vuốt ngang trong viên thuốc.
        final each = box.maxWidth / n < 82 ? 82.0 : box.maxWidth / n;
        return ClipRRect(
          borderRadius: BorderRadius.circular(99),
          child: SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: SizedBox(
              width: each * n,
              height: _kBarH - 6,
              child: Stack(
                children: [
                  AnimatedPositioned(
                    duration: const Duration(milliseconds: 380),
                    curve: Curves.easeOutCubic,
                    left: each * _tabIndex,
                    top: 0,
                    bottom: 0,
                    width: each,
                    child: DecoratedBox(decoration: LuxDecoration(black: true, dark: Lux.isDark(context), depth: 0)),
                  ),
                  Row(
                    children: [
                      for (var i = 0; i < n; i++)
                        SizedBox(
                          width: each,
                          child: GestureDetector(
                            behavior: HitTestBehavior.opaque,
                            onTap: () {
                              if (i == _tabIndex) return;
                              setState(() => _tabIndex = i);
                              _loadFirst();
                            },
                            child: Center(
                              child: Padding(
                                padding: const EdgeInsets.symmetric(horizontal: 6),
                                child: Text(
                                  _tabs[i].title,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    fontSize: 11,
                                    fontWeight:
                                        i == _tabIndex ? FontWeight.w800 : FontWeight.w500,
                                    color: i == _tabIndex ? Lux.goldOnBlack : cs.onSurface,
                                  ),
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
          ),
        );
      }),
    );
  }

  /// Ba viên thuốc riêng: tên nguồn, ô tìm kiếm dài ở giữa, nút lùi tròn bên phải.
  Widget _nameRow(ColorScheme cs, bool canSearch) {
    final maxName = MediaQuery.sizeOf(context).width * 0.34;
    return Row(
      children: [
        Container(
          height: _kBarH,
          constraints: BoxConstraints(maxWidth: maxName),
          padding: const EdgeInsets.symmetric(horizontal: 12),
          alignment: Alignment.center,
          decoration: raisedPill(cs),
          child: Text(
            widget.ext.name,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
                fontSize: 12, fontWeight: FontWeight.w800, color: cs.onSurface),
          ),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: canSearch
              ? GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: () {
                    setState(() => _searchMode = true);
                    WidgetsBinding.instance
                        .addPostFrameCallback((_) => _searchFocus.requestFocus());
                  },
                  child: Container(
                    height: _kBarH,
                    padding: const EdgeInsets.symmetric(horizontal: 11),
                    decoration: raisedPill(cs),
                    child: Row(
                      children: [
                        PhosphorIcon(PhosphorIconsDuotone.magnifyingGlass,
                            size: 15,
                            color: _query.isNotEmpty ? Lux.thread : cs.onSurface),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            _query.isEmpty ? 'Tìm kiếm' : _query,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                                fontSize: 12,
                                fontWeight:
                                    _query.isEmpty ? FontWeight.w500 : FontWeight.w800,
                                color: _query.isEmpty
                                    ? cs.onSurfaceVariant
                                    : cs.onSurface),
                          ),
                        ),
                      ],
                    ),
                  ),
                )
              : const SizedBox.shrink(),
        ),
        const SizedBox(width: 8),
        GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: () => Navigator.of(context).maybePop(),
          child: Container(
            width: _kBarH,
            height: _kBarH,
            alignment: Alignment.center,
            decoration: raisedPill(cs),
            child: PhosphorIcon(PhosphorIconsDuotone.arrowLeft, size: 15, color: cs.onSurface),
          ),
        ),
      ],
    );
  }

  /// Bấm tìm kiếm: viên thuốc đổi thành ô nhập ngay tại chỗ.
  Widget _searchRow(ColorScheme cs) {
    return Row(
      children: [
        GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: () {
            _searchFocus.unfocus();
            setState(() => _searchMode = false);
          },
          child: SizedBox(
            width: 32,
            height: _kBarH,
            child: PhosphorIcon(PhosphorIconsDuotone.arrowLeft, size: 15, color: cs.onSurface),
          ),
        ),
        Expanded(
          child: TextField(
            controller: _search,
            focusNode: _searchFocus,
            textInputAction: TextInputAction.search,
            style: const TextStyle(fontSize: 12.5),
            decoration: InputDecoration(
              isDense: true,
              filled: false,
              border: InputBorder.none,
              enabledBorder: InputBorder.none,
              focusedBorder: InputBorder.none,
              hintText: 'Tìm phim trong ${widget.ext.name}',
            ),
            onSubmitted: (v) {
              setState(() => _searchMode = false);
              _doSearch(v);
            },
          ),
        ),
        GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: () {
            _search.clear();
            if (_query.isNotEmpty) _doSearch('');
          },
          child: SizedBox(
            width: 32,
            height: _kBarH,
            child: PhosphorIcon(PhosphorIconsDuotone.x, size: 14, color: cs.onSurface),
          ),
        ),
      ],
    );
  }

  Widget _body(double bottomPad) {
    if (_loading && _items.isEmpty) {
      return Center(
        child: LumiaDots(color: Theme.of(context).colorScheme.onSurface),
      );
    }
    if (_items.isEmpty) {
      return Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          EmptyHint(_error.isEmpty ? 'Không có phim nào.' : _error,
              icon: PhosphorIconsDuotone.cloudSlash),
          const SizedBox(height: 4),
          GestureDetector(
            onTap: _tabs.isEmpty ? _start : _loadFirst,
            child: GlassBox(
              blur: 0,
              height: kTopButton,
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: const Text('Thử lại',
                  style: TextStyle(fontSize: 12, fontWeight: FontWeight.w800)),
            ),
          ),
        ],
      );
    }
    return GridView.builder(
      controller: _scroll,
      padding: EdgeInsets.fromLTRB(14, 4, 14, bottomPad),
      gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: 3,
        childAspectRatio: 0.5,
        crossAxisSpacing: 10,
        mainAxisSpacing: 12,
      ),
      itemCount: _items.length + (_more ? 1 : 0),
      itemBuilder: (_, i) {
        if (i >= _items.length) {
          return const Center(child: CircularProgressIndicator(strokeWidth: 2));
        }
        final it = _items[i];
        final tile = PosterTile(
          item: it,
          referer: widget.ext.site,
          onTap: () async {
            await Navigator.of(context).push(cardsRoute<void>(
                (_) => MovieDetailScreen(item: it, ext: widget.ext)));
            if (mounted) setState(() {});
          },
        );
        // Chỉ vài hàng đầu nhảy dần lên từ dưới; các hàng tải thêm hiện luôn.
        return i < 12 ? RiseIn(index: i ~/ 3, child: tile) : tile;
      },
    );
  }
}
