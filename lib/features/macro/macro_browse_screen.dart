import 'package:flutter/material.dart';

import '../../core/widgets/cat_route.dart';

import '../../core/toast.dart';
import '../../core/widgets/glass.dart';
import '../../core/widgets/lumia_dots.dart';
import '../../core/widgets/rise_in.dart';
import 'macro_models.dart';
import 'macro_store.dart';
import 'macro_widgets.dart';
import 'movie_detail_screen.dart';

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

  @override
  Widget build(BuildContext context) {
    final canSearch = widget.ext.scripts['search'] != null;
    return Scaffold(
      body: Stack(
        children: [
          const Positioned.fill(child: GlassBackdrop()),
          SafeArea(
        child: Column(
          children: [
            MacroHeader(title: widget.ext.name),
            if (canSearch)
              Padding(
                padding: const EdgeInsets.fromLTRB(14, 0, 14, 8),
                child: MacroSearchPill(
                  controller: _search,
                  hint: 'Tìm phim trong ${widget.ext.name}',
                  onSubmitted: _doSearch,
                  onChanged: (v) {
                    if (v.isEmpty && _query.isNotEmpty) _doSearch('');
                  },
                ),
              ),
            if (_tabs.length > 1 && _query.isEmpty)
              SizedBox(
                height: 50,
                child: ListView.separated(
                  scrollDirection: Axis.horizontal,
                  padding: const EdgeInsets.fromLTRB(14, 0, 14, 8),
                  itemCount: _tabs.length,
                  separatorBuilder: (_, __) => const SizedBox(width: 8),
                  itemBuilder: (_, i) => MacroPill(
                    label: _tabs[i].title,
                    selected: i == _tabIndex,
                    onTap: () {
                      if (i == _tabIndex) return;
                      _tabIndex = i;
                      _loadFirst();
                    },
                  ),
                ),
              ),
            Expanded(child: _body()),
          ],
        ),
          ),
        ],
      ),
    );
  }

  Widget _body() {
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
              icon: Icons.cloud_off_rounded),
          const SizedBox(height: 4),
          GestureDetector(
            onTap: _tabs.isEmpty ? _start : _loadFirst,
            child: GlassBox(
              blur: 0,
              height: 40,
              padding: const EdgeInsets.symmetric(horizontal: 20),
              child: const Text('Thử lại',
                  style: TextStyle(fontSize: 13, fontWeight: FontWeight.w800)),
            ),
          ),
        ],
      );
    }
    return GridView.builder(
      controller: _scroll,
      padding: const EdgeInsets.fromLTRB(14, 4, 14, 24),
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
            await Navigator.of(context).push(catRoute<void>(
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
