/// Các trang của mục Nhạc: trang chủ, tìm kiếm, thư viện của tài khoản, album / playlist, nghệ sĩ,
/// "Xem thêm" và chồng trang con.
library;

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:phosphor_flutter/phosphor_flutter.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../../core/theme/lux.dart';
import '../../../core/toast.dart';
import '../../../core/widgets/floating_nav.dart' show kTopButton;
import '../../../core/widgets/batch_cover.dart';
import '../../../core/widgets/book_swiper.dart';
import '../../../core/widgets/glass.dart';
import '../../../core/widgets/lux_widgets.dart';
import '../../../core/widgets/pane_look.dart';
import '../../../core/widgets/rise_in.dart';
import '../../macro/youtube/yt_channel_api.dart';
import '../../macro/youtube/yt_filter_sheet.dart';
import '../../macro/youtube/yt_search_filter.dart';
import 'osu_style.dart';
import 'ytm_now_playing.dart';
import 'ytm_client.dart';
import 'ytm_look.dart';
import 'ytm_models.dart';
import 'ytm_nav.dart';
import 'ytm_player.dart';
import 'ytm_store.dart';
import 'ytm_sync.dart';
import 'ytm_widgets.dart';

/// Chừa đầu trang cho thanh phát và cuối trang cho dock.
typedef YtmPad = ({double top, double bottom});

Widget _rise(int i, Widget child) => i < 7 ? RiseIn(index: i, child: child) : child;

/// Cuộn gần cuối thì gọi [onEnd].
class _NearEnd extends StatelessWidget {
  const _NearEnd({required this.onEnd, required this.child});
  final VoidCallback onEnd;
  final Widget child;

  @override
  Widget build(BuildContext context) => NotificationListener<ScrollUpdateNotification>(
        onNotification: (n) {
          if (n.depth == 0 && n.metrics.extentAfter < 600) onEnd();
          return false;
        },
        child: child,
      );
}

const _moreSpinner = Padding(
  padding: EdgeInsets.all(16),
  child: Center(child: SizedBox(width: 24, height: 24, child: CircularProgressIndicator(strokeWidth: 2.5))),
);

// ---------------------------------------------------------------- Trang chủ

class YtmHomeView extends StatefulWidget {
  const YtmHomeView({super.key, required this.pad});
  final YtmPad pad;

  @override
  State<YtmHomeView> createState() => _YtmHomeViewState();
}

class _YtmHomeViewState extends State<YtmHomeView> {
  bool _busy = false;
  bool _more = false;
  String _error = '';
  int _seq = 0;

  @override
  void initState() {
    super.initState();
    YtmStore.i.addListener(_changed);
    unawaited(YtmStore.i.refreshSession().then((_) {
      if (mounted && YtmStore.i.home == null) _load();
    }));
  }

  @override
  void dispose() {
    YtmStore.i.removeListener(_changed);
    super.dispose();
  }

  /// Đăng nhập / đăng xuất xong thì trang chủ bị xoá: tải lại.
  void _changed() {
    if (mounted && YtmStore.i.home == null && !_busy) _load();
  }

  bool _hot = false; // đang tải bài thịnh hành
  bool _tried = false;

  Future<void> _loadTrending() async {
    if (YtmStore.i.trending != null || _hot) return;
    _hot = true;
    try {
      final songs = await YtmStore.i.client.trending();
      if (!mounted) return;
      YtmStore.i.trending = songs;
      setState(() {});
    } catch (_) {
      // Không lấy được thì bỏ mục này, kéo xuống tải lại sẽ thử tiếp.
    } finally {
      _hot = false;
      if (mounted) WidgetsBinding.instance.addPostFrameCallback((_) => mounted ? setState(() {}) : null);
    }
  }

  Future<void> _load() async {
    unawaited(_loadTrending());
    final seq = ++_seq;
    setState(() {
      _busy = true;
      _error = '';
    });
    try {
      final home = await YtmStore.i.client.home();
      if (!mounted || seq != _seq) return;
      YtmStore.i.home = home;
      if (home.sections.isEmpty) _error = 'Chưa có gợi ý nào.';
    } catch (e) {
      if (mounted && seq == _seq) _error = YtmStore.message(e);
    } finally {
      if (mounted && seq == _seq) setState(() => _busy = false);
    }
    // Trang đầu của YouTube Music thường chỉ 1-3 hàng: lấy thêm một đoạn cho đủ một màn.
    if (mounted && seq == _seq && (YtmStore.i.home?.sections.length ?? 0) < 4) unawaited(_loadMore());
  }

  Future<void> _loadMore() async {
    final home = YtmStore.i.home;
    final next = home?.next;
    if (next == null || _more || _busy) return;
    final seq = _seq;
    setState(() => _more = true);
    try {
      final r = await YtmStore.i.client.homeMore(next);
      if (!mounted || seq != _seq || !identical(YtmStore.i.home, home)) return;
      YtmStore.i.home = YtmHome([...home!.sections, ...r.sections], r.next);
    } catch (_) {
      if (identical(YtmStore.i.home, home) && home != null) YtmStore.i.home = YtmHome(home.sections);
    } finally {
      if (mounted) setState(() => _more = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final sections = YtmStore.i.home?.sections ?? const <YtmSection>[];
    final trending = YtmStore.i.trending ?? const <SongItem>[];
    // Đã có trang chủ (chuyển qua lại) mà chưa có bài thịnh hành thì tải.
    // Chỉ tự thử một lần mỗi lần dựng mục, không lặp mãi khi mạng lỗi.
    if (YtmStore.i.home != null && YtmStore.i.trending == null && !_busy && !_tried) {
      _tried = true;
      unawaited(_loadTrending());
    }
    // "Nhạc để nghe lâu" (mục YouTube Music tự đưa vào) để dưới cùng: chỉ hiện khi đã tải hết
    // các mục, kẻo mục tải thêm chen lên trên nó làm trang bị giật.
    final long = RegExp('nghe lâu|long listen', caseSensitive: false);
    final shelves = [
      ...sections.where((s) => !long.hasMatch(s.title)),
      if (YtmStore.i.home?.next == null) ...sections.where((s) => long.hasMatch(s.title)),
    ];
    return RefreshIndicator(
      edgeOffset: widget.pad.top,
      onRefresh: () async {
        YtmStore.i.home = null;
        YtmStore.i.trending = null;
        await _load();
      },
      child: _NearEnd(
        onEnd: _loadMore,
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: EdgeInsets.only(top: widget.pad.top, bottom: widget.pad.bottom),
          children: [
            if (Osu.on) const RiseIn(key: ValueKey('ytm-resume'), index: 0, child: _Resume()),
            if (trending.isNotEmpty)
              RiseIn(
                  key: const ValueKey('ytm-trending'),
                  index: 1,
                  child: YtmShelf(YtmSection('Bài hát thịnh hành', trending)))
            else if (_hot && sections.isNotEmpty)
              // Giữ chỗ trong lúc tải để các mục dưới không bị đẩy giật xuống.
              const Framed(padding: EdgeInsets.only(bottom: 10), child: YtmSkeleton(rows: 4)),
            if (sections.isEmpty && _busy) const Framed(padding: EdgeInsets.only(bottom: 8), child: YtmSkeleton()),
            if (sections.isEmpty && !_busy && _error.isNotEmpty) Framed(child: YtmError(_error, onRetry: _load)),
            for (var i = 0; i < shelves.length; i++)
              _rise(i + 2, YtmShelf(shelves[i], key: ValueKey('${shelves[i].title}-$i'))),
            if (_more) _moreSpinner,
          ],
        ),
      ),
    );
  }
}

// ---------------------------------------------------------------- Tìm kiếm

const _filters = ['Tất cả', 'Bài hát', 'Album', 'Nghệ sĩ', 'Playlist'];

class YtmSearchView extends StatefulWidget {
  const YtmSearchView({super.key, required this.pad, this.onBack, this.onMenu});
  final YtmPad pad;

  /// Mũi tên về trang chủ và nút lọc / cài đặt ở đầu trang.
  final VoidCallback? onBack;
  final VoidCallback? onMenu;

  /// Nút Back: đang có kết quả thì bỏ kết quả trước.
  static bool Function()? back;

  /// Mở bàn phím ở ô tìm.
  static VoidCallback? focusField;

  @override
  State<YtmSearchView> createState() => _YtmSearchViewState();
}

class _YtmSearchViewState extends State<YtmSearchView> {
  final TextEditingController _q = TextEditingController();
  final FocusNode _focus = FocusNode();
  Timer? _debounce;
  List<String> _suggest = const [];
  List<String> _recent = const [];

  String _query = '';
  int _filter = 0;

  /// Lọc theo ngày, độ dài...: YouTube Music không có nên lấy kết quả từ YouTube.
  YtSearchFilter _sift = const YtSearchFilter();
  final YtChannelApi _siftApi = YtChannelApi();
  YtmSearch? _all;
  YtmPage<YtmItem>? _one;
  bool _busy = false;
  bool _more = false;
  String _error = '';
  int _seq = 0;

  @override
  void initState() {
    super.initState();
    SharedPreferences.getInstance().then((p) {
      if (mounted) setState(() => _recent = p.getStringList('ytm_recent') ?? const []);
    });
    _focus.addListener(() => setState(() {}));
    YtmSearchView.focusField = () {
      if (mounted) _focus.requestFocus();
    };
    YtmSearchView.back = () {
      if (_focus.hasFocus && _query.isNotEmpty) {
        _focus.unfocus();
        return true;
      }
      if (_query.isEmpty) return false;
      setState(() {
        _query = '';
        _q.clear();
        _all = null;
        _one = null;
        _error = '';
        _seq++;
        _busy = false;
      });
      return true;
    };
  }

  @override
  void dispose() {
    YtmSearchView.back = null;
    YtmSearchView.focusField = null;
    _debounce?.cancel();
    _q.dispose();
    _focus.dispose();
    super.dispose();
  }

  void _typed(String text) {
    _debounce?.cancel();
    final t = text.trim();
    if (t.isEmpty) {
      setState(() => _suggest = const []);
      return;
    }
    _debounce = Timer(const Duration(milliseconds: 220), () async {
      try {
        final r = await YtmStore.i.client.suggestions(t);
        if (mounted && _q.text.trim() == t) setState(() => _suggest = r);
      } catch (_) {}
    });
  }

  Future<void> _search(String text, {int? filter}) async {
    final q = text.trim();
    if (q.isEmpty) return;
    _debounce?.cancel();
    _q.text = q;
    _focus.unfocus();
    final seq = ++_seq;
    final f = filter ?? _filter;
    setState(() {
      _query = q;
      _filter = f;
      _busy = true;
      _error = '';
      _all = null;
      _one = null;
      _suggest = const [];
    });
    final recent = [q, ..._recent.where((e) => e != q)].take(12).toList();
    _recent = recent;
    unawaited(SharedPreferences.getInstance().then((p) => p.setStringList('ytm_recent', recent)));
    try {
      if (_sift.active) {
        final r = await _siftSearch(q: q);
        if (!mounted || seq != _seq) return;
        setState(() {
          _one = r;
          if (r.items.isEmpty) _error = 'Không thấy kết quả.';
        });
      } else if (f == 0) {
        final r = await YtmStore.i.client.searchAll(q);
        if (!mounted || seq != _seq) return;
        setState(() {
          _all = r;
          if (r.isEmpty) _error = 'Không thấy kết quả.';
        });
      } else {
        final r = await YtmStore.i.client.search(q, YtmFilter.values[f - 1]);
        if (!mounted || seq != _seq) return;
        setState(() {
          _one = r;
          if (r.items.isEmpty) _error = 'Không thấy kết quả.';
        });
      }
    } catch (e) {
      if (mounted && seq == _seq) setState(() => _error = YtmStore.message(e));
    } finally {
      if (mounted && seq == _seq) setState(() => _busy = false);
    }
  }

  Future<void> _loadMore() async {
    final page = _one;
    final next = page?.next;
    if (page == null || next == null || _more) return;
    final seq = _seq;
    setState(() => _more = true);
    try {
      final r = _sift.active ? await _siftSearch(next: next) : await YtmStore.i.client.searchMore<YtmItem>(next);
      if (!mounted || seq != _seq) return;
      final seen = {for (final x in page.items) x.id};
      setState(() => _one = YtmPage([...page.items, ...r.items.where((x) => !seen.contains(x.id))], r.next));
    } catch (_) {
      if (mounted && seq == _seq) setState(() => _one = YtmPage(page.items));
    } finally {
      if (mounted) setState(() => _more = false);
    }
  }

  /// Tìm trên YouTube với bộ lọc đang chọn, đổi ra bài / danh sách phát của trình nghe nhạc.
  Future<YtmPage<YtmItem>> _siftSearch({String? q, YtmNext? next}) async {
    final lists = _sift.type == YtSearchFilter.playlist;
    final page = next != null
        ? await _siftApi.searchMore(next.token)
        : await _siftApi.search(q!, _sift.copyWith(type: lists ? _sift.type : YtSearchFilter.videos).params);
    final token = page.next;
    return YtmPage<YtmItem>([
      for (final e in page.items)
        if (lists && e.playlist)
          PlaylistItem(
              playlistId: e.id,
              title: e.title,
              thumbnail: e.thumb,
              subtitle: [e.uploader, e.count.replaceAll('bài học', 'video')].where((s) => s.isNotEmpty).join(' · '))
        else if (!lists && !e.playlist && !e.channel)
          SongItem(
              videoId: e.id,
              title: e.title,
              thumbnail: e.thumb,
              artists: [if (e.uploader.isNotEmpty) YtmRef(e.uploader)],
              duration: e.duration > 0 ? Duration(seconds: e.duration) : null)
    ], token == null ? null : YtmNext(token));
  }

  Future<void> _pickSift() async {
    final next = await showYtFilterSheet(context, _sift, music: true);
    if (next == null || !mounted) return;
    setState(() => _sift = next);
    final text = _q.text.trim().isNotEmpty ? _q.text : _query;
    if (text.isNotEmpty) await _search(text);
  }

  void _setFilter(int f) {
    // Bấm một loại của YouTube Music thì bỏ bộ lọc.
    if (_sift.active) {
      setState(() => _sift = const YtSearchFilter());
    } else if (f == _filter) {
      return;
    }
    if (_query.isEmpty) {
      setState(() => _filter = f);
    } else {
      _search(_query, filter: f);
    }
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final showHints = _focus.hasFocus || _query.isEmpty;
    return Padding(
      padding: EdgeInsets.only(top: widget.pad.top),
      child: Column(children: [
        YtmTopBar(
          onBack: widget.onBack,
          onMenu: widget.onMenu ?? () {},
          onFilter: _pickSift,
          filtering: _sift.active,
          field: Row(children: [
            PhosphorIcon(PhosphorIconsDuotone.magnifyingGlass, size: 17, color: cs.onSurface.withValues(alpha: 0.6)),
            const SizedBox(width: 8),
            Expanded(
              child: TextField(
                controller: _q,
                focusNode: _focus,
                textInputAction: TextInputAction.search,
                onChanged: _typed,
                onSubmitted: _search,
                style: const TextStyle(fontSize: 13.5),
                decoration: InputDecoration(
                  isCollapsed: true,
                  hintText: 'Tìm bài hát, nghệ sĩ…',
                  hintStyle: TextStyle(fontSize: 13.5, color: cs.onSurface.withValues(alpha: 0.6)),
                  border: InputBorder.none,
                  enabledBorder: InputBorder.none,
                  focusedBorder: InputBorder.none,
                  filled: false,
                  contentPadding: EdgeInsets.zero,
                ),
              ),
            ),
            if (_q.text.isNotEmpty)
              GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: () {
                  _q.clear();
                  setState(() => _suggest = const []);
                  _focus.requestFocus();
                },
                child: const SizedBox(
                    width: 26, height: 30, child: Center(child: PhosphorIcon(PhosphorIconsDuotone.x, size: 15))),
              ),
          ]),
        ),
        SizedBox(
          height: 36,
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 14),
            itemCount: _filters.length,
            separatorBuilder: (_, __) => const SizedBox(width: 7),
            itemBuilder: (_, i) =>
                LuxButton(
                label: _filters[i], height: 30, black: !_sift.active && i == _filter, onTap: () => _setFilter(i)),
          ),
        ),
        const SizedBox(height: 4),
        if (_sift.active)
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 2, 14, 4),
            child: Row(children: [
              Flexible(
                child: LuxButton(
                  label: _sift.summary,
                  trailing: PhosphorIcon(PhosphorIconsDuotone.x, size: 14, color: cs.onSurface),
                  height: 28,
                  fontSize: 11.5,
                  onTap: () => _setFilter(_filter),
                ),
              ),
              const SizedBox(width: 8),
              Text('Lọc từ YouTube',
                  style: TextStyle(fontSize: 11, color: cs.onSurface.withValues(alpha: 0.6))),
            ]),
          ),
        Expanded(child: showHints ? _hints(cs) : _results()),
      ]),
    );
  }

  Widget _hints(ColorScheme cs) {
    final typing = _q.text.trim().isNotEmpty;
    final list = typing ? _suggest : _recent;
    return FramedPage(
      top: 4,
      bottom: widget.pad.bottom,
      builder: (top, bottom) => ListView(
      padding: EdgeInsets.only(top: top, bottom: bottom),
      keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
      children: [
        for (final s in list)
          ListTile(
            dense: true,
            leading: PhosphorIcon(
                typing ? PhosphorIconsDuotone.magnifyingGlass : PhosphorIconsDuotone.clockCounterClockwise,
                size: 20),
            title: Text(s, style: const TextStyle(fontSize: 14.5)),
            trailing: IconButton(
              onPressed: () {
                _q.text = s;
                _q.selection = TextSelection.collapsed(offset: s.length);
                _focus.requestFocus();
                _typed(s);
              },
              icon: const PhosphorIcon(PhosphorIconsDuotone.arrowUpLeft, size: 18),
            ),
            onTap: () => _search(s),
          ),
        if (!typing && list.isEmpty)
          const YtmError('Gõ tên bài hát, album, nghệ sĩ hay playlist để tìm trong YouTube Music.'),
        if (!typing && list.isNotEmpty)
          TextButton(
            onPressed: () async {
              setState(() => _recent = const []);
              (await SharedPreferences.getInstance()).remove('ytm_recent');
            },
            child: const Text('Xoá lịch sử tìm'),
          ),
      ],
    ));
  }

  Widget _results() => FramedPage(
      top: 4, bottom: widget.pad.bottom, builder: (top, bottom) => _resultList(EdgeInsets.only(top: top, bottom: bottom)));

  Widget _resultList(EdgeInsets bottom) {
    if (_busy) return const Align(alignment: Alignment.topCenter, child: YtmSkeleton());
    if (_error.isNotEmpty) return YtmError(_error, onRetry: () => _search(_query));
    final all = _all;
    if (_filter == 0 && !_sift.active) {
      if (all == null) return const SizedBox.shrink();
      return ListView(padding: bottom, keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag, children: [
        if (all.songs.items.isNotEmpty) ...[
          YtmSectionTitle('Bài hát', onMore: () => _setFilter(1)),
          for (final (i, s) in all.songs.items.take(5).indexed)
            _rise(i, YtmSongTile(s, onTap: () => YtmPlayer.i.playSong(s))),
        ],
        if (all.artists.items.isNotEmpty)
          YtmShelf(YtmSection('Nghệ sĩ', all.artists.items)),
        if (all.albums.items.isNotEmpty) YtmShelf(YtmSection('Album', all.albums.items)),
        if (all.playlists.items.isNotEmpty) YtmShelf(YtmSection('Playlist', all.playlists.items)),
      ]);
    }
    final page = _one;
    if (page == null) return const SizedBox.shrink();
    final items = page.items;
    return _NearEnd(
      onEnd: _loadMore,
      child: ListView.builder(
        padding: bottom,
        keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
        itemCount: items.length + (_more ? 1 : 0),
        itemBuilder: (context, i) {
          if (i == items.length) return _moreSpinner;
          return _rise(i, YtmItemRow(items[i]));
        },
      ),
    );
  }
}

/// Một mục dạng dòng (bài hát, album, nghệ sĩ, playlist).
class YtmItemRow extends StatelessWidget {
  const YtmItemRow(this.item, {super.key, this.art = 42});
  final YtmItem item;

  /// Cạnh ảnh đại diện.
  final double art;

  @override
  Widget build(BuildContext context) {
    final it = item;
    if (it is SongItem) return YtmSongTile(it, onTap: () => YtmPlayer.i.playSong(it));
    final soft = Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.62);
    final sub = switch (it) {
      AlbumItem a => [if (a.type != null) a.type!, a.artistText, if (a.year != null) '${a.year}']
          .where((e) => e.isNotEmpty)
          .join(' • '),
      ArtistItem r => r.subtitle ?? 'Nghệ sĩ',
      PlaylistItem p => p.subtitle ?? 'Danh sách phát',
      SongItem s => s.artistText,
    };
    return InkWell(
      onTap: () => openYtmItem(context, it),
      borderRadius: BorderRadius.circular(12),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(14, 6, 14, 6),
        child: Row(children: [
          ytmCover(it, size: art),
          const SizedBox(width: 12),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(it.title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontSize: 14.5, fontWeight: FontWeight.w700)),
              const SizedBox(height: 2),
              Text(sub, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 12.5, color: soft)),
            ]),
          ),
          PhosphorIcon(PhosphorIconsDuotone.caretRight, size: 18, color: soft),
        ]),
      ),
    );
  }
}

/// Dòng chọn cách xem: danh sách hay thẻ 2 / 3 cột; đang xem thẻ thì có nút đổi bìa hàng loạt.
Widget _viewBar(BuildContext context, {required bool inside, required int cols, required List<YtmItem> items}) {
  final cs = Theme.of(context).colorScheme;
  Widget pick(PhosphorDuotoneIconData icon, String tip, bool on, VoidCallback f) => Tooltip(
        message: tip,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: f,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 8),
            child: PhosphorIcon(icon,
                size: 17, color: on ? Lux.accentText(Lux.isDark(context)) : cs.onSurface.withValues(alpha: 0.45)),
          ),
        ),
      );
  void set(int n) => YtmLook.i.setCols(inside: inside, cols: n);
  return Padding(
    padding: const EdgeInsets.fromLTRB(8, 0, 8, 0),
    child: Row(mainAxisAlignment: MainAxisAlignment.end, children: [
      if (cols != 0 && items.isNotEmpty)
        pick(PhosphorIconsDuotone.images, 'Đổi ảnh bìa hàng loạt', true,
            () => showBatchCover(context,
                folder: 'ytm_cov', aspect: 1, targets: [for (final it in items) YtmLook.i.target(it)])),
      const Spacer(),
      pick(PhosphorIconsDuotone.listBullets, 'Danh sách', cols == 0, () => set(0)),
      pick(PhosphorIconsDuotone.slideshow, 'Lướt ngang', cols < 0, () => set(-1)),
      pick(PhosphorIconsDuotone.squaresFour, 'Thẻ 2 cột', cols == 2, () => set(2)),
      pick(PhosphorIconsDuotone.gridNine, 'Thẻ 3 cột', cols == 3, () => set(3)),
    ]),
  );
}

/// Xem lướt ngang: mỗi lần một bìa lớn ở giữa, hai bên ló ra bìa kế.
class _SwipeCards extends StatefulWidget {
  const _SwipeCards(this.items, this.onTap, {super.key});
  final List<YtmItem> items;
  final void Function(int) onTap;

  @override
  State<_SwipeCards> createState() => _SwipeCardsState();
}

/// Dòng phụ dưới tên trên bìa sách.
String _bookCaption(YtmItem item) => switch (item) {
      SongItem s => s.artistText,
      AlbumItem a => [if (a.type != null) a.type!, if (a.year != null) '${a.year}', a.artistText]
          .where((e) => e.isNotEmpty)
          .join(' • '),
      ArtistItem r => r.subtitle ?? 'Nghệ sĩ',
      PlaylistItem p => p.subtitle ?? 'Danh sách phát',
    };

class _SwipeCardsState extends State<_SwipeCards> {
  int _at = 0;

  Widget _face(BuildContext context, YtmItem item, double coverW, double coverH) {
    final soft = Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.62);
    final scaler = MediaQuery.textScalerOf(context);
    return BookFace(
      dark: Lux.isDark(context),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Expanded(
          child: ClipRRect(
            borderRadius: BorderRadius.circular(8),
            // Ảnh nghệ sĩ là hình tròn: giữ nguyên; còn lại cắt cho đầy bìa dọc.
            child: item is ArtistItem
                ? Center(child: ytmCover(item, size: coverW, radius: 8))
                : SizedBox.expand(
                    child: FittedBox(
                      fit: BoxFit.cover,
                      clipBehavior: Clip.hardEdge,
                      child: ytmCover(item, size: coverH, radius: 0),
                    ),
                  ),
          ),
        ),
        const SizedBox(height: 6),
        SizedBox(
          height: scaler.scale(32),
          child: Text(item.title,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, height: 1.25)),
        ),
        SizedBox(
          height: scaler.scale(16),
          child: Text(_bookCaption(item),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(fontSize: 11, height: 1.3, color: soft)),
        ),
      ]),
    );
  }

  @override
  Widget build(BuildContext context) {
    final n = widget.items.length;
    if (n == 0) return const SizedBox.shrink();
    return LayoutBuilder(builder: (context, box) {
      final w = (box.maxWidth * 0.62).clamp(150.0, 320.0);
      // Bìa dọc (dài hơn hình vuông).
      final coverW = w - 26;
      final coverH = coverW * 1.34;
      final h = coverH + MediaQuery.textScalerOf(context).scale(48) + 26;
      return RiseIn(index: 0, child: Column(mainAxisSize: MainAxisSize.min, children: [
        const SizedBox(height: 8),
        SizedBox(
          height: h + 44,
          child: BookSwiper(
            count: n,
            size: Size(w, h),
            dark: Lux.isDark(context),
            onChanged: (i) => setState(() => _at = i),
            onTap: widget.onTap,
            onLongPress: (i) {
              final it = widget.items[i];
              if (it is SongItem) ytmSongMenu(context, it);
            },
            book: (context, i) => _face(context, widget.items[i], coverW, coverH),
          ),
        ),
        Text('${(_at < n ? _at : n - 1) + 1} / $n', style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700)),
        const SizedBox(height: 6),
      ]));
    });
  }
}

/// Các mục xếp thành hàng thẻ [cols] cột.
List<Widget> _cardRows(BuildContext context, List<YtmItem> items, int cols, void Function(int) onTap) => [
      for (var r = 0; r < items.length; r += cols)
        _rise(
          r ~/ cols,
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
            child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              for (var i = r; i < r + cols; i++) ...[
                if (i > r) const SizedBox(width: 10),
                Expanded(
                  child: i < items.length
                      ? LayoutBuilder(
                          builder: (_, box) =>
                              YtmCard(items[i], size: box.maxWidth - 12, raised: true, onTap: () => onTap(i)))
                      : const SizedBox.shrink(),
                ),
              ],
            ]),
          ),
        ),
    ];

// ---------------------------------------------------------------- Thư viện của tài khoản

class YtmLibraryView extends StatefulWidget {
  const YtmLibraryView({super.key, required this.pad});
  final YtmPad pad;

  @override
  State<YtmLibraryView> createState() => _YtmLibraryViewState();
}

class _YtmLibraryViewState extends State<YtmLibraryView> {
  int _tab = 0; // 0 playlist, 1 đã thích, 2 album, 3 nghệ sĩ
  bool _more = false;

  @override
  void initState() {
    super.initState();
    if (YtmSync.auto) unawaited(YtmStore.i.loadLibrary());
  }

  Future<void> _moreLiked() async {
    final page = YtmStore.i.likedSongs;
    final next = page?.next;
    if (page == null || next == null || _more) return;
    setState(() => _more = true);
    try {
      final r = await YtmStore.i.client.libraryMore<SongItem>(next);
      if (!identical(YtmStore.i.likedSongs, page)) return;
      final seen = {for (final s in page.items) s.videoId};
      YtmStore.i.likedSongs = YtmPage([...page.items, ...r.items.where((s) => !seen.contains(s.videoId))], r.next);
      YtmStore.i.liked.addAll([for (final s in r.items) s.videoId]);
    } catch (_) {
      if (identical(YtmStore.i.likedSongs, page)) YtmStore.i.likedSongs = YtmPage(page.items);
    } finally {
      if (mounted) setState(() => _more = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return ListenableBuilder(
      listenable: Listenable.merge([YtmStore.i, YtmLook.i, YtmSync.tick]),
      builder: (context, _) {
        final st = YtmStore.i;
        if (st.signedIn != true) return _signedOut(cs, st.signedIn == null);
        final liked = st.likedSongs;
        final loading = st.loadingLibrary && liked == null;
        const tabs = ['Danh sách phát', 'Đã thích', 'Album', 'Nghệ sĩ'];
        final items = <YtmItem>[
          if (_tab == 0) ...st.playlists,
          if (_tab == 1) ...?liked?.items,
          if (_tab == 2) ...st.albums,
          if (_tab == 3) ...st.artists,
        ];
        // Tab "Đã thích" là bên trong một bộ, các tab còn lại là danh sách bộ: cách xem riêng.
        final inside = _tab == 1;
        final cols = inside ? YtmLook.i.inCols : YtmLook.i.libCols;
        return FramedPage(
          top: widget.pad.top,
          bottom: widget.pad.bottom,
          builder: (top, bottom) => RefreshIndicator(
          edgeOffset: top,
          onRefresh: () => st.loadLibrary(force: true),
          child: _NearEnd(
            onEnd: () {
              if (_tab == 1) _moreLiked();
            },
            child: ListView(
              physics: const AlwaysScrollableScrollPhysics(),
              padding: EdgeInsets.only(top: top, bottom: bottom),
              children: [
                SizedBox(
                  height: 36,
                  child: ListView.separated(
                    scrollDirection: Axis.horizontal,
                    padding: const EdgeInsets.symmetric(horizontal: 14),
                    itemCount: tabs.length,
                    separatorBuilder: (_, __) => const SizedBox(width: 7),
                    itemBuilder: (_, i) =>
                        Center(
                      child: LuxButton(
                          label: tabs[i],
                          height: 27,
                          fontSize: 12,
                          black: i == _tab,
                          onTap: () => setState(() => _tab = i)),
                    ),
                  ),
                ),
                _viewBar(context, inside: inside, cols: cols, items: items),
                if (st.libraryError.isNotEmpty)
                  YtmError(st.libraryError, onRetry: () => st.loadLibrary(force: true)),
                if (loading) const YtmSkeleton(),
                // Tắt tự đồng bộ và chưa tải lần nào: chỉ tải khi bạn bấm.
                if (!YtmSync.auto && liked == null && !loading)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 14, 16, 4),
                    child: Column(children: [
                      Text('Đã tắt tự đồng bộ YouTube Music.', style: TextStyle(fontSize: 13, color: cs.onSurface)),
                      const SizedBox(height: 8),
                      LuxButton(
                          icon: PhosphorIconsDuotone.arrowsClockwise,
                          label: 'Đồng bộ ngay',
                          black: true,
                          onTap: () => st.loadLibrary(force: true)),
                    ]),
                  ),
                if (_tab == 0 && !loading) _likedTile(context, liked),
                if (_tab == 1 && items.isNotEmpty) _playButtons(liked!.items),
                if (cols < 0)
                  _SwipeCards(items, key: ValueKey('swipe-$_tab'), (i) {
                    final it = items[i];
                    if (it is SongItem) {
                      YtmPlayer.i.playAll(liked!.items, start: i, from: 'Nhạc đã thích');
                    } else {
                      openYtmItem(context, it);
                    }
                  })
                else if (cols > 0)
                  ..._cardRows(context, items, cols, (i) {
                    final it = items[i];
                    if (it is SongItem) {
                      YtmPlayer.i.playAll(liked!.items, start: i, from: 'Nhạc đã thích');
                    } else {
                      openYtmItem(context, it);
                    }
                  })
                else
                  for (final (i, it) in items.indexed)
                    _rise(
                      i,
                      it is SongItem
                          ? YtmSongTile(it,
                              onTap: () => YtmPlayer.i.playAll(liked!.items, start: i, from: 'Nhạc đã thích'))
                          : YtmItemRow(it, art: 40),
                    ),
                if (!loading && st.libraryError.isEmpty && items.isEmpty && _tab != 0 && (YtmSync.auto || liked != null))
                  YtmError(switch (_tab) {
                    1 => 'Chưa thích bài nào.',
                    2 => 'Chưa lưu album nào.',
                    _ => 'Chưa đăng ký nghệ sĩ nào.',
                  }),
                if (_more) _moreSpinner,
              ],
            ),
          ),
        ));
      },
    );
  }

  Widget _likedTile(BuildContext context, YtmPage<SongItem>? liked) {
    final soft = Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.62);
    final n = liked?.items.length ?? 0;
    return InkWell(
      onTap: () => setState(() => _tab = 1),
      borderRadius: BorderRadius.circular(12),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(14, 6, 14, 6),
        child: Row(children: [
          const LuxIconTile(PhosphorIconsDuotone.heart, size: 40),
          const SizedBox(width: 12),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              const Text('Nhạc đã thích', style: TextStyle(fontSize: 14.5, fontWeight: FontWeight.w800)),
              Text(liked == null ? 'Danh sách tự động' : '$n${liked.next == null ? '' : '+'} bài',
                  style: TextStyle(fontSize: 12.5, color: soft)),
            ]),
          ),
          PhosphorIcon(PhosphorIconsDuotone.caretRight, size: 18, color: soft),
        ]),
      ),
    );
  }

  Widget _playButtons(List<SongItem> songs) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(14, 0, 14, 6),
      child: Row(children: [
        LuxButton(
            label: 'Phát tất cả',
            icon: PhosphorIconsDuotone.play,
            black: true,
            onTap: () => YtmPlayer.i.playAll(songs, from: 'Nhạc đã thích')),
        const SizedBox(width: 9),
        LuxButton(
            label: 'Trộn bài',
            icon: PhosphorIconsDuotone.shuffle,
            onTap: () => YtmPlayer.i.playAll(songs, from: 'Nhạc đã thích', shuffled: true)),
      ]),
    );
  }

  Widget _signedOut(ColorScheme cs, bool checking) {
    return Padding(
      padding: EdgeInsets.only(top: widget.pad.top, bottom: widget.pad.bottom),
      child: Center(
        child: checking
            ? const YtmSkeleton(rows: 4)
            : Padding(
                padding: const EdgeInsets.all(20),
                child: GlassBox(
                  radius: 24,
                  blur: 0,
                  padding: const EdgeInsets.all(18),
                  child: Column(mainAxisSize: MainAxisSize.min, children: [
                    const LuxIconTile(PhosphorIconsDuotone.books, size: 56, radius: 18),
                    const SizedBox(height: 12),
                    const Text('Thư viện YouTube Music',
                        style: TextStyle(fontSize: 17, fontWeight: FontWeight.w900)),
                    const SizedBox(height: 6),
                    Text(
                        'Đăng nhập Google để thấy playlist, bài đã thích, album và nghệ sĩ của bạn. Thích hay thêm vào playlist ở đây là tài khoản đổi theo.',
                        textAlign: TextAlign.center,
                        style: TextStyle(fontSize: 13, height: 1.4, color: cs.onSurface.withValues(alpha: 0.65))),
                    const SizedBox(height: 14),
                    LuxButton(
                        label: 'Đăng nhập Google',
                        icon: PhosphorIconsDuotone.signIn,
                        black: true,
                        height: 44,
                        onTap: () => ytmSignIn(context)),
                  ]),
                ),
              ),
      ),
    );
  }
}

// ---------------------------------------------------------------- Album / playlist

class YtmCollectionView extends StatefulWidget {
  const YtmCollectionView({super.key, required this.route, required this.pad});
  final YtmCollectionRoute route;
  final YtmPad pad;

  @override
  State<YtmCollectionView> createState() => _YtmCollectionViewState();
}

class _YtmCollectionViewState extends State<YtmCollectionView> {
  YtmCollection? _data;
  List<SongItem> _songs = const [];
  YtmNext? _next;
  bool _more = false;
  String _error = '';
  bool? _saved;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _error = '');
    try {
      final c = await YtmStore.i.client.collection(widget.route.browseId);
      if (!mounted) return;
      if (c.title.isEmpty && c.songs.isEmpty) throw const YtmException('Không mở được danh sách này.');
      setState(() {
        _data = c;
        _songs = c.songs;
        _next = c.next;
        _saved = c.saved ??
            (c.playlistId == null
                ? null
                : YtmStore.i.albums.any((a) => a.playlistId == c.playlistId) ||
                    YtmStore.i.playlists.any((p) => p.playlistId == c.playlistId));
      });
    } catch (e) {
      if (mounted) setState(() => _error = YtmStore.message(e));
    }
  }

  Future<void> _loadMore() async {
    final next = _next;
    if (next == null || _more) return;
    setState(() => _more = true);
    try {
      final r = await YtmStore.i.client.listMore(next);
      if (!mounted) return;
      final seen = {for (final s in _songs) s.videoId};
      setState(() {
        _songs = [..._songs, ...r.songs.where((s) => !seen.contains(s.videoId))];
        _next = r.songs.isEmpty ? null : r.next;
      });
    } catch (_) {
      if (mounted) setState(() => _next = null);
    } finally {
      if (mounted) setState(() => _more = false);
    }
  }

  Future<void> _toggleSaved() async {
    final id = _data?.playlistId;
    if (id == null) return;
    if (YtmStore.i.signedIn != true) {
      showToast(context, 'Đăng nhập YouTube Music (mục Thư viện) để lưu.');
      return;
    }
    final on = _saved != true;
    setState(() => _saved = on);
    try {
      await YtmStore.i.client.savePlaylist(id, on);
      if (mounted) showToast(context, on ? 'Đã lưu vào thư viện.' : 'Đã bỏ khỏi thư viện.');
      unawaited(YtmStore.i.loadLibrary(force: true));
    } catch (e) {
      if (mounted) {
        setState(() => _saved = !on);
        showToast(context, YtmStore.message(e));
      }
    }
  }

  void _play({int start = 0, bool shuffled = false}) =>
      YtmPlayer.i.playAll(_songs, start: start, from: _data?.title ?? widget.route.title, shuffled: shuffled);

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final soft = cs.onSurface.withValues(alpha: 0.65);
    final c = _data;
    final album = widget.route.browseId.startsWith('MPRE');
    return FramedPage(
      top: widget.pad.top,
      bottom: widget.pad.bottom,
      builder: (top, bottom) => _NearEnd(
      onEnd: _loadMore,
      child: ListView(
        padding: EdgeInsets.only(top: top, bottom: bottom),
        children: [
          Align(
            alignment: Alignment.centerLeft,
            child: IconButton(
              onPressed: YtmNav.i.pop,
              icon: const PhosphorIcon(PhosphorIconsDuotone.arrowLeft, size: 21),
            ),
          ),
          Center(child: YtmArt(c?.thumbnail ?? widget.route.thumbnail, size: 150, radius: 12)),
          const SizedBox(height: 12),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 22),
            child: Column(children: [
              Text(c?.title ?? widget.route.title,
                  textAlign: TextAlign.center,
                  maxLines: 3,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w900, height: 1.2)),
              if (c != null) ...[
                const SizedBox(height: 4),
                for (final a in c.artists)
                  GestureDetector(
                    onTap: a.id == null ? null : () => YtmNav.i.push(YtmArtistRoute(a.id!, a.name)),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(vertical: 2),
                      child: Text(a.name,
                          style: TextStyle(
                              fontSize: 14,
                              fontWeight: FontWeight.w800,
                              color: Lux.accentText(Lux.isDark(context)))),
                    ),
                  ),
                Text([c.subtitle, c.info].where((e) => e.isNotEmpty).join(' • '),
                    textAlign: TextAlign.center, style: TextStyle(fontSize: 12.5, color: soft)),
              ],
            ]),
          ),
          const SizedBox(height: 12),
          if (c != null && _songs.isNotEmpty)
            Wrap(
              alignment: WrapAlignment.center,
              spacing: 9,
              runSpacing: 9,
              children: [
                LuxButton(label: 'Phát', icon: PhosphorIconsDuotone.play, black: true, height: 34, onTap: _play),
                LuxButton(
                    label: 'Trộn bài',
                    icon: PhosphorIconsDuotone.shuffle,
                    height: 34,
                    onTap: () => _play(shuffled: true)),
                if (c.playlistId != null)
                  LuxButton(
                      label: _saved == true ? 'Đã lưu' : 'Lưu',
                      icon: _saved == true ? PhosphorIconsDuotone.check : PhosphorIconsDuotone.bookmarkSimple,
                      height: 34,
                      onTap: _toggleSaved),
              ],
            ),
          if (c != null && c.description.isNotEmpty)
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 12, 20, 0),
              child: Text(c.description,
                  maxLines: 3, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 12.5, color: soft)),
            ),
          const SizedBox(height: 8),
          if (c == null && _error.isEmpty) const YtmSkeleton(),
          if (_error.isNotEmpty) YtmError(_error, onRetry: _load),
          if (_songs.isNotEmpty)
            ListenableBuilder(
              listenable: YtmLook.i,
              builder: (context, _) {
                final cols = YtmLook.i.inCols;
                return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                  _viewBar(context, inside: true, cols: cols, items: _songs),
                  if (cols < 0)
                    _SwipeCards(_songs, (i) => _play(start: i))
                  else if (cols > 0)
                    ..._cardRows(context, _songs, cols, (i) => _play(start: i))
                  else
                    for (final (i, s) in _songs.indexed)
                      _rise(i, YtmSongTile(s, number: album ? i + 1 : null, onTap: () => _play(start: i))),
                ]);
              },
            ),
          if (_more) _moreSpinner,
          if (c != null)
            for (final section in c.sections) YtmShelf(section),
        ],
      ),
    ));
  }
}

// ---------------------------------------------------------------- Nghệ sĩ

class YtmArtistView extends StatefulWidget {
  const YtmArtistView({super.key, required this.route, required this.pad});
  final YtmArtistRoute route;
  final YtmPad pad;

  @override
  State<YtmArtistView> createState() => _YtmArtistViewState();
}

class _YtmArtistViewState extends State<YtmArtistView> {
  YtmArtistPage? _data;
  String _error = '';
  bool _aboutOpen = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _error = '');
    try {
      final a = await YtmStore.i.client.artist(widget.route.browseId);
      if (!mounted) return;
      if (a.name.isEmpty && a.sections.isEmpty) throw const YtmException('Không mở được trang này.');
      setState(() => _data = a);
    } catch (e) {
      if (mounted) setState(() => _error = YtmStore.message(e));
    }
  }

  /// "Trộn bài" và "Đài" của nghệ sĩ đều là hàng đợi tự động do YouTube Music soạn.
  void _radio() {
    final a = _data;
    final id = a?.radioPlaylistId;
    if (a == null) return;
    if (id != null) {
      unawaited(YtmPlayer.i.playRadio(playlistId: id, videoId: a.radioVideoId, from: 'Đài ${a.name}'));
      return;
    }
    final songs = a.sections.expand((s) => s.items).whereType<SongItem>().toList();
    if (songs.isNotEmpty) unawaited(YtmPlayer.i.playAll(songs, from: a.name, shuffled: true));
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final soft = cs.onSurface.withValues(alpha: 0.65);
    final a = _data;
    final width = MediaQuery.sizeOf(context).width;
    return FramedPage(
      top: widget.pad.top,
      bottom: widget.pad.bottom,
      builder: (top, bottom) => ListView(
      padding: EdgeInsets.only(top: top, bottom: bottom),
      children: [
        Align(
          alignment: Alignment.centerLeft,
          child: IconButton(
            onPressed: YtmNav.i.pop,
            icon: const PhosphorIcon(PhosphorIconsDuotone.arrowLeft, size: 21),
          ),
        ),
        Center(child: YtmArt(a?.thumbnail ?? '', size: (width * 0.5).clamp(140.0, 210.0), circle: true)),
        const SizedBox(height: 10),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 20),
          child: Column(children: [
            Text(a?.name ?? widget.route.title,
                textAlign: TextAlign.center,
                style: const TextStyle(fontSize: 23, fontWeight: FontWeight.w900)),
            if (a != null)
              Text(
                  [
                    if (a.listeners.isNotEmpty) a.listeners,
                    if (a.subscribers.isNotEmpty) '${a.subscribers} người đăng ký',
                  ].join(' • '),
                  textAlign: TextAlign.center,
                  style: TextStyle(fontSize: 12.5, color: soft)),
          ]),
        ),
        const SizedBox(height: 10),
        if (a != null)
          Center(
            child: LuxButton(
                label: 'Phát đài của nghệ sĩ',
                icon: PhosphorIconsDuotone.broadcast,
                black: true,
                height: 34,
                onTap: _radio),
          ),
        if (a == null && _error.isEmpty) const YtmSkeleton(),
        if (_error.isNotEmpty) YtmError(_error, onRetry: _load),
        if (a != null)
          for (final (i, section) in a.sections.indexed)
            _rise(
              i,
              section.items.every((e) => e is SongItem) && i == 0
                  ? Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      YtmSectionTitle(section.title,
                          onMore: section.more == null
                              ? null
                              : () => YtmNav.i.push(YtmMoreRoute(section.title, section.more!))),
                      for (final s in section.items.whereType<SongItem>())
                        YtmSongTile(s, onTap: () => YtmPlayer.i.playSong(s)),
                    ])
                  : YtmShelf(section),
            ),
        if (a != null && a.description.isNotEmpty) ...[
          const YtmSectionTitle('Giới thiệu'),
          GestureDetector(
            onTap: () => setState(() => _aboutOpen = !_aboutOpen),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: Text(a.description,
                  maxLines: _aboutOpen ? null : 4,
                  overflow: _aboutOpen ? null : TextOverflow.ellipsis,
                  style: TextStyle(fontSize: 13, height: 1.45, color: soft)),
            ),
          ),
        ],
      ],
    ));
  }
}

// ---------------------------------------------------------------- Xem thêm

class YtmMoreView extends StatefulWidget {
  const YtmMoreView({super.key, required this.route, required this.pad});
  final YtmMoreRoute route;
  final YtmPad pad;

  @override
  State<YtmMoreView> createState() => _YtmMoreViewState();
}

class _YtmMoreViewState extends State<YtmMoreView> {
  List<YtmItem>? _items;
  YtmNext? _next;
  bool _more = false;
  String _error = '';

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _error = '');
    try {
      var r = await YtmStore.i.client.more(widget.route.more);
      // Danh sách bài (VL...) đọc theo kiểu trang playlist mới đủ.
      if (r.items.isEmpty && widget.route.more.browseId.startsWith('VL')) {
        final c = await YtmStore.i.client.collection(widget.route.more.browseId);
        r = (items: c.songs, next: c.next);
      }
      if (!mounted) return;
      setState(() {
        _items = r.items;
        _next = r.next;
      });
    } catch (e) {
      if (mounted) setState(() => _error = YtmStore.message(e));
    }
  }

  Future<void> _loadMore() async {
    final next = _next;
    final items = _items;
    if (next == null || items == null || _more) return;
    setState(() => _more = true);
    try {
      final r = await YtmStore.i.client.moreNext(next);
      if (!mounted) return;
      final seen = {for (final x in items) x.id};
      setState(() {
        _items = [...items, ...r.items.where((x) => !seen.contains(x.id))];
        _next = r.items.isEmpty ? null : r.next;
      });
    } catch (_) {
      if (mounted) setState(() => _next = null);
    } finally {
      if (mounted) setState(() => _more = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final items = _items ?? const <YtmItem>[];
    final songs = items.whereType<SongItem>().toList();
    return FramedPage(
      top: widget.pad.top,
      bottom: widget.pad.bottom,
      builder: (top, bottom) => _NearEnd(
      onEnd: _loadMore,
      child: ListView.builder(
        padding: EdgeInsets.only(top: top, bottom: bottom),
        itemCount: items.length + 2,
        itemBuilder: (context, index) {
          if (index == 0) {
            return Row(children: [
              IconButton(
                  onPressed: YtmNav.i.pop, icon: const PhosphorIcon(PhosphorIconsDuotone.arrowLeft, size: 26)),
              Expanded(
                child: Text(widget.route.title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w900)),
              ),
              const SizedBox(width: 12),
            ]);
          }
          if (index == items.length + 1) {
            if (_error.isNotEmpty) return YtmError(_error, onRetry: _load);
            if (_items == null) return const YtmSkeleton();
            return _more ? _moreSpinner : const SizedBox.shrink();
          }
          final item = items[index - 1];
          return _rise(
            index - 1,
            item is SongItem
                ? YtmSongTile(item,
                    onTap: () => YtmPlayer.i
                        .playAll(songs, start: songs.indexOf(item), from: widget.route.title))
                : YtmItemRow(item),
          );
        },
      ),
    ));
  }
}

// ---------------------------------------------------------------- Chồng trang con

/// Trang gốc của mục đang chọn, các trang con trượt từ dưới lên đè lên nó (và trượt xuống khi đóng).
class YtmPageStack extends StatefulWidget {
  const YtmPageStack({super.key, required this.root, required this.pad});
  final Widget root;
  final YtmPad pad;

  @override
  State<YtmPageStack> createState() => _YtmPageStackState();
}

class _Layer {
  _Layer(this.route, this.ctl);
  final YtmRoute route;
  final AnimationController ctl;
  bool closing = false;
}

class _YtmPageStackState extends State<YtmPageStack> with TickerProviderStateMixin {
  final List<_Layer> _layers = [];

  @override
  void initState() {
    super.initState();
    for (final r in YtmNav.i.routes) {
      _layers.add(_Layer(r, _controller()..value = 1));
    }
    YtmNav.i.addListener(_sync);
  }

  AnimationController _controller() => AnimationController(
      vsync: this, duration: const Duration(milliseconds: 300), reverseDuration: const Duration(milliseconds: 230));

  void _sync() {
    final want = YtmNav.i.routes;
    // Trang không còn trong danh sách: trượt xuống rồi bỏ.
    for (final l in _layers.where((l) => !l.closing && !want.contains(l.route)).toList()) {
      l.closing = true;
      l.ctl.reverse().whenComplete(() {
        if (!mounted) return;
        setState(() => _layers.remove(l));
        l.ctl.dispose();
      });
    }
    for (final r in want) {
      if (_layers.any((l) => identical(l.route, r))) continue;
      final l = _Layer(r, _controller());
      _layers.add(l);
      // Đợi trang dựng xong khung đầu rồi mới chạy, đỡ giật đoạn đầu.
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && !l.closing) l.ctl.forward();
      });
    }
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    YtmNav.i.removeListener(_sync);
    for (final l in _layers) {
      l.ctl.dispose();
    }
    super.dispose();
  }

  Widget _page(YtmRoute r) => switch (r) {
        YtmCollectionRoute c => YtmCollectionView(route: c, pad: widget.pad),
        YtmArtistRoute a => YtmArtistView(route: a, pad: widget.pad),
        YtmMoreRoute m => YtmMoreView(route: m, pad: widget.pad),
      };

  @override
  Widget build(BuildContext context) {
    final children = <Widget>[
      widget.root,
      for (final l in _layers) KeyedSubtree(key: ObjectKey(l.route), child: _page(l.route)),
    ];
    return AnimatedBuilder(
      animation: Listenable.merge([for (final l in _layers) l.ctl]),
      builder: (context, _) {
        return Stack(fit: StackFit.expand, children: [
          for (var i = 0; i < children.length; i++) _layer(i, children[i]),
        ]);
      },
    );
  }

  /// Trang [i] (0 = trang gốc): mờ đi dần khi trang phía trên trượt lên; bị che hẳn thì không vẽ.
  Widget _layer(int i, Widget child) {
    final enter = i == 0 ? 1.0 : Curves.easeOutCubic.transform(_layers[i - 1].ctl.value);
    final covered = i < _layers.length ? Curves.easeOutCubic.transform(_layers[i].ctl.value) : 0.0;
    final opacity = (enter * (1 - covered)).clamp(0.0, 1.0);
    final top = i == _layers.length;
    return Positioned.fill(
      key: i == 0 ? const ValueKey('ytm-root') : ObjectKey(_layers[i - 1]),
      child: Offstage(
        offstage: opacity == 0 && !top,
        child: TickerMode(
          enabled: opacity > 0 || top,
          child: IgnorePointer(
            ignoring: !top,
            child: Opacity(
              opacity: opacity,
              child: Transform.translate(offset: Offset(0, (1 - enter) * 60), child: child),
            ),
          ),
        ),
      ),
    );
  }
}

// ---------------------------------------------------------------- Ô "Nghe tiếp"

/// Bài đang phát hoặc nghe gần nhất; chưa nghe bài nào thì không hiện.
class _Resume extends StatelessWidget {
  const _Resume();

  @override
  Widget build(BuildContext context) {
    final p = YtmPlayer.i;
    return ListenableBuilder(
      listenable: p,
      builder: (context, _) {
        final s = p.current ?? p.last;
        if (s == null) return const SizedBox.shrink();
        final here = p.current != null;
        final soft = Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.65);
        return Padding(
          padding: const EdgeInsets.fromLTRB(10, 2, 10, 8),
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: () => here ? showYtmNowPlaying(context) : p.playSong(s),
            child: Container(
              padding: const EdgeInsets.all(9),
              decoration: osuCard(14),
              child: Row(children: [
                YtmArt(s.thumbnail, size: 64, radius: 9),
                const SizedBox(width: 11),
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
                    Text('Nghe tiếp', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: soft)),
                    Text(s.title,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontSize: 14.5, height: 1.2, fontWeight: FontWeight.w800)),
                    Text(s.artistText,
                        maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 13, color: soft)),
                    const SizedBox(height: 6),
                    ValueListenableBuilder<Duration>(
                      valueListenable: p.position,
                      builder: (_, pos, __) {
                        final total = p.duration.inMilliseconds;
                        final at = here && total > 0 ? (pos.inMilliseconds / total).clamp(0.0, 1.0) : 0.0;
                        return ClipRRect(
                          borderRadius: BorderRadius.circular(4),
                          child: SizedBox(
                            height: 6,
                            child: Stack(fit: StackFit.expand, children: [
                              ColoredBox(color: soft.withValues(alpha: 0.18)),
                              FractionallySizedBox(
                                  alignment: Alignment.centerLeft,
                                  widthFactor: at,
                                  child: const DecoratedBox(decoration: BoxDecoration(gradient: Osu.strip))),
                            ]),
                          ),
                        );
                      },
                    ),
                  ]),
                ),
                const SizedBox(width: 10),
                OsuRound(here && p.playing ? PhosphorIconsDuotone.pause : PhosphorIconsDuotone.play,
                    solid: true,
                    lit: true,
                    size: kTopButton,
                    label: here && p.playing ? 'Tạm dừng' : 'Phát',
                    onTap: () => here ? p.toggle() : p.playSong(s)),
              ]),
            ),
          ),
        );
      },
    );
  }
}
