// Trang kênh và trang danh sách phát của mục YouTube. Là một phần của yt_native.dart nên dùng chung
// các ô video, màu nền đen và khung phát nhỏ.
part of 'yt_native.dart';

/// Mã video trong một địa chỉ YouTube (watch, youtu.be, shorts).
String videoIdOf(String url) {
  final u = Uri.tryParse(url);
  if (u == null) return '';
  final v = u.queryParameters['v'];
  if (v != null && v.isNotEmpty) return v;
  final s = u.pathSegments;
  if (u.host.endsWith('youtu.be') && s.isNotEmpty) return s.first;
  if (s.length >= 2 && (s[0] == 'shorts' || s[0] == 'live' || s[0] == 'embed')) return s[1];
  return '';
}

/// Mở trang kênh của người đăng. Chưa biết mã kênh thì đưa [url] một video của kênh đó.
void openYtChannel(BuildContext context, {String url = '', String id = '', String name = '', String avatar = ''}) {
  if (id.isEmpty && videoIdOf(url).isEmpty) {
    showToast(context, 'Không tìm được kênh của video này.');
    return;
  }
  final nav = Navigator.of(context, rootNavigator: true);
  // Đang ở trang xem: thu video xuống khung nhỏ rồi mới mở kênh (như YouTube).
  if (_playerRoute?.isCurrent ?? false) nav.pop();
  nav.push(lumiaRoute<void>(
      (_) => YtChannelPage(videoId: videoIdOf(url), channelId: id, name: name, avatar: avatar)));
}

final YtChannelApi _chApi = YtChannelApi();

YtVideo _chVideo(YtChEntry e, {String avatar = ''}) => YtVideo(
      url: e.url,
      title: e.title,
      thumb: e.thumb,
      uploader: e.uploader,
      avatar: avatar,
      duration: e.duration,
      live: e.live,
      date: e.meta,
    );

/// Một danh sách tải dần (một thẻ của kênh).
class _ChFeed {
  List<YtChEntry> items = [];
  String? next;
  bool loading = false;
  bool loaded = false;
  String error = '';
}

/// Khung phát nhỏ nằm sát đáy trang kênh / danh sách phát.
class _MiniDock extends StatelessWidget {
  const _MiniDock();

  @override
  Widget build(BuildContext context) {
    final bottom = MediaQuery.paddingOf(context).bottom + 8;
    return ListenableBuilder(
      listenable: NativeYt.i,
      builder: (_, __) {
        final yt = NativeYt.i;
        if (yt.current == null || yt.shorts) return const SizedBox.shrink();
        final side = yt.miniHidden;
        return Stack(
          children: [
            if (side == 0)
              Positioned(left: 8, right: 8, bottom: bottom, child: const _MiniSlide())
            else
              Positioned(
                left: side < 0 ? 0 : null,
                right: side > 0 ? 0 : null,
                bottom: bottom,
                child: _MiniTab(side: side),
              ),
          ],
        );
      },
    );
  }
}

/// Chỗ chừa dưới đáy danh sách để khung nhỏ không che mất dòng cuối.
double _miniSpace(BuildContext context) =>
    MediaQuery.paddingOf(context).bottom + (NativeYt.i.current != null ? 84 : 16);

Widget _spinner() => Padding(
      padding: EdgeInsets.all(32),
      child: Center(child: CircularProgressIndicator(strokeWidth: 2.5, color: _gold)),
    );

Widget _retry(String message, VoidCallback onRetry) => Framed(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(message, textAlign: TextAlign.center, style: TextStyle(color: _dim, fontSize: 15)),
            const SizedBox(height: 12),
            LuxButton(label: 'Thử lại', icon: PhosphorIconsDuotone.arrowClockwise, black: true, onTap: onRetry),
          ],
        ),
      ),
    );

/// Ảnh 16:9 của danh sách phát, có nhãn số video.
Widget _listThumb(YtChEntry e, {required double width, required double height}) => ClipRRect(
      borderRadius: BorderRadius.circular(8),
      child: SizedBox(
        width: width,
        height: height,
        child: Stack(
          fit: StackFit.expand,
          children: [
            _picture(e.thumb),
            Positioned(
              right: 4,
              bottom: 4,
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                decoration: BoxDecoration(color: Colors.black87, borderRadius: BorderRadius.circular(6)),
                child: Row(mainAxisSize: MainAxisSize.min, children: [
                  const PhosphorIcon(PhosphorIconsDuotone.playlist, size: 13, color: Colors.white),
                  if (e.count.isNotEmpty) ...[
                    const SizedBox(width: 3),
                    Text(e.count,
                        style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: Colors.white)),
                  ],
                ]),
              ),
            ),
          ],
        ),
      ),
    );

class YtChannelPage extends StatefulWidget {
  const YtChannelPage({super.key, this.videoId = '', this.channelId = '', this.name = '', this.avatar = ''});
  final String videoId;
  final String channelId;
  final String name;
  final String avatar;

  @override
  State<YtChannelPage> createState() => _YtChannelPageState();
}

class _YtChannelPageState extends State<YtChannelPage> {
  YtChannel? _ch;
  // Video nhiều kênh cùng đăng: danh sách để chọn.
  List<YtChOwner> _choices = const [];
  String _error = '';
  int _tab = 0;
  bool _more = false;
  final Map<YtChKind, _ChFeed> _feeds = {for (final k in YtChKind.values) k: _ChFeed()};
  final ScrollController _sc = ScrollController();

  static const _tabs = [(null, 'Trang chủ'), (YtChKind.videos, 'Video'), (YtChKind.shorts, 'Shorts'), (YtChKind.playlists, 'Danh sách phát')];

  @override
  void initState() {
    super.initState();
    _sc.addListener(() {
      if (_sc.position.pixels > _sc.position.maxScrollExtent - 900) _loadMore();
    });
    unawaited(_load());
  }

  @override
  void dispose() {
    _sc.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() => _error = '');
    try {
      var id = widget.channelId;
      if (id.isEmpty) {
        final owners = await _chApi.ownersOf(widget.videoId);
        if (owners.length > 1) {
          if (mounted) setState(() => _choices = owners);
          return;
        }
        id = owners.first.id;
      }
      final ch = await _chApi.channel(id);
      if (!mounted) return;
      setState(() => _ch = ch);
      final first = _shown.first.$1;
      if (first != null) unawaited(_loadTab(first));
    } catch (e) {
      if (mounted) setState(() => _error = '$e');
    }
  }

  /// Các thẻ đang hiện. Kênh không có gì ở Trang chủ thì bỏ thẻ đó, mở thẳng Video.
  List<(YtChKind?, String)> get _shown {
    final list = <(YtChKind?, String)>[
      for (final (k, label) in _tabs)
        if (k != null && _ch?.paramsOf(k) != null) (k, label)
    ];
    final ch = _ch;
    final homeEmpty = ch != null && ch.featured == null && ch.sections.isEmpty;
    if (!homeEmpty || list.isEmpty) list.insert(0, _tabs.first);
    return list;
  }

  void _pick(int i) {
    if (_tab == i) return;
    setState(() => _tab = i);
    final kind = _shown[i].$1;
    if (kind != null && !_feeds[kind]!.loaded) unawaited(_loadTab(kind));
  }

  Future<void> _loadTab(YtChKind kind) async {
    final ch = _ch;
    final params = ch?.paramsOf(kind);
    final f = _feeds[kind]!;
    if (ch == null || params == null || f.loading) return;
    setState(() {
      f.loading = true;
      f.error = '';
    });
    try {
      final page = await _chApi.tab(ch.id, params);
      f.items = page.items;
      f.next = page.next;
      f.loaded = true;
    } catch (e) {
      f.error = '$e';
    }
    f.loading = false;
    if (mounted) setState(() {});
  }

  Future<void> _loadMore() async {
    if (_tab >= _shown.length) return;
    final kind = _shown[_tab].$1;
    if (kind == null) return;
    final f = _feeds[kind]!;
    final token = f.next;
    if (token == null || f.loading) return;
    setState(() => f.loading = true);
    try {
      final page = await _chApi.more(token);
      final seen = {for (final e in f.items) e.id};
      f.items = [...f.items, ...page.items.where((e) => seen.add(e.id))];
      f.next = page.items.isEmpty ? null : page.next;
    } catch (_) {
      // Cuộn lại là thử lần nữa.
    }
    f.loading = false;
    if (mounted) setState(() {});
  }

  void _openEntry(YtChEntry e, [List<YtChEntry>? around]) {
    if (e.playlist) {
      Navigator.of(context, rootNavigator: true)
          .push(lumiaRoute<void>((_) => YtPlaylistPage(playlistId: e.id, title: e.title)));
    } else if (e.short) {
      final list = [for (final x in (around ?? [e])) if (x.short) _chVideo(x)];
      openShorts(context, list, start: list.indexWhere((v) => v.url == e.url).clamp(0, list.length - 1));
    } else {
      openYtVideo(context, _chVideo(e, avatar: _ch?.avatar ?? ''));
    }
  }

  @override
  Widget build(BuildContext context) {
    return _YtPageShell(
      children: [
        Column(
          children: [
            Framed(
              margin: const EdgeInsets.fromLTRB(8, 4, 8, 8),
              radius: 26,
              child: Row(children: [
                IconButton(
                  onPressed: () => Navigator.of(context).maybePop(),
                  icon: const PhosphorIcon(PhosphorIconsDuotone.arrowLeft),
                ),
                Expanded(
                  child: Text(_ch?.name ?? (_choices.isEmpty ? widget.name : 'Chọn kênh'),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w800)),
                ),
              ]),
            ),
            Expanded(child: _body()),
          ],
        ),
        const Positioned.fill(child: _MiniDock()),
      ],
    );
  }

  Widget _body() {
    final ch = _ch;
    if (ch == null) {
      if (_choices.isNotEmpty) return _chooser();
      if (_error.isNotEmpty) return Center(child: _retry(_error, _load));
      // Trong lúc đợi: đã biết tên và ảnh thì hiện luôn, không để trang trống.
      return Column(
        children: [
          const SizedBox(height: 24),
          if (widget.avatar.isNotEmpty) ClipOval(child: _picture(widget.avatar, width: 72, height: 72)),
          _spinner(),
        ],
      );
    }
    final shown = _shown;
    final tab = _tab.clamp(0, shown.length - 1);
    final kind = shown[tab].$1;
    final slivers = <Widget>[
      SliverToBoxAdapter(child: _Appear(order: 0, child: _header(ch))),
      SliverToBoxAdapter(child: _tabRow(shown, tab)),
      ...(kind == null ? _home(ch) : _feed(kind)),
      SliverToBoxAdapter(child: SizedBox(height: _miniSpace(context))),
    ];
    return CustomScrollView(controller: _sc, slivers: slivers);
  }

  /// Video do nhiều kênh cùng đăng: chọn kênh muốn xem.
  Widget _chooser() => ListView(
        padding: EdgeInsets.fromLTRB(0, 4, 0, _miniSpace(context)),
        children: [
          Framed(
              child: Column(children: [
          Padding(
            padding: EdgeInsets.fromLTRB(12, 4, 12, 8),
            child: Text('Video này do nhiều kênh cùng đăng', style: TextStyle(fontSize: 13.5, color: _dim)),
          ),
          for (final (i, o) in _choices.indexed)
            _Appear(
              order: i,
              child: ListTile(
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                leading: ClipOval(child: _picture(o.avatar, width: 48, height: 48)),
                title: Text(o.name, style: const TextStyle(fontWeight: FontWeight.w800)),
                subtitle: o.subtitle.isEmpty
                    ? null
                    : Text(o.subtitle, style: TextStyle(fontSize: 12.5, color: _dim)),
                trailing: PhosphorIcon(PhosphorIconsDuotone.caretRight, size: 18, color: _dim),
                onTap: () => openYtChannel(context, id: o.id, name: o.name, avatar: o.avatar),
              ),
            ),
          ])),
        ],
      );

  Widget _header(YtChannel ch) => Framed(
          child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (ch.banner.isNotEmpty)
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 0, 12, 4),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(14),
                child: AspectRatio(aspectRatio: 6.2, child: _picture(ch.banner)),
              ),
            ),
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 10, 14, 0),
            child: Row(
              children: [
                ClipOval(child: _picture(ch.avatar.isEmpty ? widget.avatar : ch.avatar, width: 68, height: 68)),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(ch.name,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(fontSize: 20, height: 1.2, fontWeight: FontWeight.w900)),
                      const SizedBox(height: 4),
                      Text(
                          [ch.handle, ch.subscribers, ch.videos].where((s) => s.isNotEmpty).join(' · '),
                          style: TextStyle(fontSize: 12.5, height: 1.35, color: _dim)),
                    ],
                  ),
                ),
              ],
            ),
          ),
          if (ch.description.isNotEmpty)
            GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: () => setState(() => _more = !_more),
              child: Padding(
                padding: const EdgeInsets.fromLTRB(14, 10, 14, 0),
                child: Text(ch.description,
                    maxLines: _more ? 40 : 2,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontSize: 13, height: 1.4, color: _dim)),
              ),
            ),
          const SizedBox(height: 12),
        ],
      ));

  Widget _tabRow(List<(YtChKind?, String)> shown, int tab) => Padding(
        padding: const EdgeInsets.only(bottom: 12),
        child: SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          padding: const EdgeInsets.symmetric(horizontal: 12),
          child: Row(
            children: [
              for (var i = 0; i < shown.length; i++)
                Padding(
                  padding: const EdgeInsets.only(right: 8, bottom: 3),
                  child: GestureDetector(
                    onTap: () => _pick(i),
                    child: Container(
                      height: 34,
                      padding: const EdgeInsets.symmetric(horizontal: 14),
                      alignment: Alignment.center,
                      decoration: _chipFace(i == tab),
                      child: Text(shown[i].$2,
                          style: TextStyle(
                              fontSize: 13.5,
                              fontWeight: FontWeight.w700,
                              color: i == tab ? Lux.goldOnBlack : _text)),
                    ),
                  ),
                ),
            ],
          ),
        ),
      );

  /// Thẻ Trang chủ: video nổi bật rồi các hàng do chủ kênh sắp.
  List<Widget> _home(YtChannel ch) {
    final featured = ch.featured;
    if (featured == null && ch.sections.isEmpty) {
      return [
        SliverToBoxAdapter(
          child: Framed(
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Center(child: Text('Mở thẻ Video để xem.', style: TextStyle(color: _dim))),
            ),
          ),
        ),
      ];
    }
    return [
      if (featured != null)
        SliverToBoxAdapter(
          child: _Appear(
            order: 1,
            child: _BigTile(
                v: _chVideo(featured, avatar: ch.avatar), onTap: () => _openEntry(featured)),
          ),
        ),
      SliverList.builder(
        itemCount: ch.sections.length,
        itemBuilder: (_, i) => _Appear(order: i + 2, child: _section(ch.sections[i])),
      ),
    ];
  }

  Widget _section(YtChSection s) {
    final shorts = s.items.every((e) => e.short);
    return Framed(
      padding: const EdgeInsets.only(top: 6),
      child: Padding(
      padding: const EdgeInsets.only(bottom: 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 0, 8, 8),
            child: Row(
              children: [
                Expanded(
                  child: Text(s.title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800)),
                ),
                if (s.playlistId != null)
                  TextButton(
                    onPressed: () => Navigator.of(context, rootNavigator: true).push(lumiaRoute<void>(
                        (_) => YtPlaylistPage(playlistId: s.playlistId!, title: s.title))),
                    child: Text('Xem tất cả', style: TextStyle(color: _gold)),
                  ),
              ],
            ),
          ),
          SizedBox(
            height: shorts ? 236 : 164,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 12),
              itemCount: s.items.length,
              separatorBuilder: (_, __) => const SizedBox(width: 10),
              itemBuilder: (_, i) {
                final e = s.items[i];
                return GestureDetector(
                  onTap: () => _openEntry(e, s.items),
                  child: SizedBox(
                    width: shorts ? 133 : 176,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        if (e.short)
                          ClipRRect(
                              borderRadius: BorderRadius.circular(10),
                              child: _picture(e.thumb, width: 133, height: 236 - 40))
                        else if (e.playlist)
                          _listThumb(e, width: 176, height: 99)
                        else
                          _Thumb(v: _chVideo(e), width: 176, height: 99),
                        const SizedBox(height: 6),
                        Text(e.title,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(fontSize: 13, height: 1.25, fontWeight: FontWeight.w600)),
                        if (!e.short && !e.playlist && e.meta.isNotEmpty)
                          Text(e.meta,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(fontSize: 11.5, color: _dim)),
                      ],
                    ),
                  ),
                );
              },
            ),
          ),
        ],
      ),
    ));
  }

  List<Widget> _feed(YtChKind kind) {
    final f = _feeds[kind]!;
    final items = f.items;
    final tail = SliverToBoxAdapter(
      child: f.loading
          ? _spinner()
          : f.error.isNotEmpty
              ? _retry(f.error, () => _loadTab(kind))
              : items.isEmpty && f.loaded
                  ? Framed(
                      child: Padding(
                        padding: const EdgeInsets.all(24),
                        child: Center(child: Text('Chưa có gì ở đây.', style: TextStyle(color: _dim))),
                      ),
                    )
                  : const SizedBox.shrink(),
    );
    final Widget list;
    if (kind == YtChKind.shorts) {
      list = SliverPadding(
        padding: const EdgeInsets.symmetric(horizontal: 10),
        sliver: SliverGrid.builder(
          gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: 3, mainAxisSpacing: 6, crossAxisSpacing: 6, childAspectRatio: 9 / 16),
          itemCount: items.length,
          itemBuilder: (_, i) => GestureDetector(
            onTap: () => _openEntry(items[i], items),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(10),
              child: Stack(fit: StackFit.expand, children: [
                _picture(items[i].thumb),
                const DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                        begin: Alignment.center,
                        end: Alignment.bottomCenter,
                        colors: [Colors.transparent, Color(0xCC000000)]),
                  ),
                ),
                Positioned(
                  left: 6,
                  right: 6,
                  bottom: 6,
                  child: Text(items[i].meta.isEmpty ? items[i].title : items[i].meta,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                          fontSize: 11.5, height: 1.2, fontWeight: FontWeight.w700, color: Colors.white)),
                ),
              ]),
            ),
          ),
        ),
      );
    } else {
      list = SliverList.builder(
        itemCount: items.length,
        itemBuilder: (_, i) {
          final e = items[i];
          final Widget row = e.playlist
              ? _PlaylistRow(e: e, onTap: () => _openEntry(e))
              : _SmallTile(v: _chVideo(e, avatar: _ch?.avatar ?? ''), onTap: () => _openEntry(e, items));
          return _Appear(order: i, child: row);
        },
      );
    }
    return [list, tail];
  }
}

class _PlaylistRow extends StatelessWidget {
  const _PlaylistRow({required this.e, required this.onTap});
  final YtChEntry e;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Framed(
        margin: const EdgeInsets.fromLTRB(8, 0, 8, 6),
        child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: _look.clear ? const EdgeInsets.all(8) : const EdgeInsets.fromLTRB(12, 6, 12, 6),
          child: Row(
            children: [
              _listThumb(e, width: 150, height: 84),
              const SizedBox(width: 10),
              Expanded(
                child: Text(e.title,
                    maxLines: 3,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontSize: 14, height: 1.3)),
              ),
            ],
          ),
        ),
      ));
}

class YtPlaylistPage extends StatefulWidget {
  const YtPlaylistPage({super.key, required this.playlistId, this.title = ''});
  final String playlistId;
  final String title;

  @override
  State<YtPlaylistPage> createState() => _YtPlaylistPageState();
}

class _YtPlaylistPageState extends State<YtPlaylistPage> {
  String _title = '';
  String _sub = '';
  final _ChFeed _f = _ChFeed();
  final ScrollController _sc = ScrollController();

  @override
  void initState() {
    super.initState();
    _title = widget.title;
    _sc.addListener(() {
      if (_sc.position.pixels > _sc.position.maxScrollExtent - 900) unawaited(_loadMore());
    });
    unawaited(_load());
  }

  @override
  void dispose() {
    _sc.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() {
      _f.loading = true;
      _f.error = '';
    });
    try {
      final p = await _chApi.playlist(widget.playlistId);
      if (p.title.isNotEmpty) _title = p.title;
      _sub = p.subtitle;
      _f.items = p.page.items;
      _f.next = p.page.next;
      _f.loaded = true;
    } catch (e) {
      _f.error = '$e';
    }
    _f.loading = false;
    if (mounted) setState(() {});
  }

  Future<void> _loadMore() async {
    final token = _f.next;
    if (token == null || _f.loading) return;
    setState(() => _f.loading = true);
    try {
      final page = await _chApi.more(token);
      final seen = {for (final e in _f.items) e.id};
      _f.items = [..._f.items, ...page.items.where((e) => seen.add(e.id))];
      _f.next = page.items.isEmpty ? null : page.next;
    } catch (_) {}
    _f.loading = false;
    if (mounted) setState(() {});
  }

  List<YtVideo> get _videos => [for (final e in _f.items) if (!e.playlist) _chVideo(e)];

  @override
  Widget build(BuildContext context) {
    final items = _f.items;
    return _YtPageShell(
      children: [
                CustomScrollView(
                  controller: _sc,
                  slivers: [
                    SliverToBoxAdapter(
                      child: Framed(
                        child: SizedBox(
                        width: double.infinity,
                        child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          IconButton(
                            onPressed: () => Navigator.of(context).maybePop(),
                            icon: const PhosphorIcon(PhosphorIconsDuotone.arrowLeft),
                          ),
                          Padding(
                            padding: const EdgeInsets.fromLTRB(16, 0, 16, 4),
                            child: Text(_title,
                                style: const TextStyle(fontSize: 21, height: 1.25, fontWeight: FontWeight.w900)),
                          ),
                          if (_sub.isNotEmpty)
                            Padding(
                              padding: const EdgeInsets.fromLTRB(16, 0, 16, 0),
                              child: Text(_sub, style: TextStyle(fontSize: 12.5, color: _dim)),
                            ),
                          if (items.isNotEmpty)
                            Padding(
                              padding: const EdgeInsets.fromLTRB(16, 12, 16, 10),
                              child: Row(children: [
                                LuxButton(
                                  label: 'Phát tất cả',
                                  icon: PhosphorIconsDuotone.play,
                                  black: true,
                                  onTap: () => openYtList(context, _videos, 0),
                                ),
                                const SizedBox(width: 10),
                                LuxButton(
                                  label: 'Trộn bài',
                                  icon: PhosphorIconsDuotone.shuffle,
                                  black: true,
                                  onTap: () => openYtList(context, _videos..shuffle(), 0),
                                ),
                              ]),
                            ),
                        ],
                      ))),
                    ),
                    SliverList.builder(
                      itemCount: items.length,
                      itemBuilder: (_, i) => _Appear(
                        order: i,
                        child: _SmallTile(
                          v: _chVideo(items[i]),
                          onTap: () {
                            final list = _videos;
                            final at = list.indexWhere((v) => v.url == items[i].url);
                            openYtList(context, list, at < 0 ? 0 : at);
                          },
                        ),
                      ),
                    ),
                    SliverToBoxAdapter(
                      child: _f.loading
                          ? _spinner()
                          : _f.error.isNotEmpty
                              ? _retry(_f.error, _load)
                              : SizedBox(height: _miniSpace(context)),
                    ),
                    if (_f.loading || _f.error.isNotEmpty)
                      SliverToBoxAdapter(child: SizedBox(height: _miniSpace(context))),
                  ],
                ),
                const Positioned.fill(child: _MiniDock()),
      ],
    );
  }
}

/// Khung chung của trang kênh và trang danh sách phát, theo giao diện của mục YouTube.
class _YtPageShell extends StatelessWidget {
  const _YtPageShell({required this.children});
  final List<Widget> children;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: AppSettings.instance,
        builder: (context, _) {
          final look = _look;
          return Theme(
            data: _theme(),
            child: AnnotatedRegion<SystemUiOverlayStyle>(
              value: look.overlay,
              child: LookScope(
                look: look,
                child: Scaffold(
                  backgroundColor: look.solid,
                  body: Stack(
                    fit: StackFit.expand,
                    children: [
                      if (look.clear) const GlassBackdrop(),
                      SafeArea(bottom: false, child: Stack(children: children)),
                    ],
                  ),
                ),
              ),
            ),
          );
        },
      );
}
