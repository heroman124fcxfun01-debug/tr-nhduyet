import '../../core/widgets/rise_in.dart';
import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show SystemUiOverlayStyle;
import 'package:phosphor_flutter/phosphor_flutter.dart';

import '../../core/app_settings.dart';
import '../../core/theme/lux.dart';
import '../../core/toast.dart';
import '../../core/widgets/floating_nav.dart';
import '../../core/widgets/glass.dart';
import '../../core/widgets/lux_widgets.dart';
import '../../core/widgets/neo_controls.dart';
import '../../core/widgets/pane_look.dart';
import 'music_models.dart';
import 'online/embed_player.dart';
import 'music_player.dart';
import 'music_store.dart';
import 'music_widgets.dart';
import 'music_yt.dart';
import 'ytm/ytm_nav.dart';
import 'ytm/ytm_now_playing.dart';
import 'ytm/ytm_player.dart';
import 'ytm/ytm_store.dart';
import 'ytm/ytm_views.dart';
import 'ytm/osu_style.dart';
import 'ytm/ytm_widgets.dart';

/// Mục Music: YouTube Music (trang chủ, tìm kiếm, thư viện đồng bộ với tài khoản, phát nền ngay trong
/// app) và thư viện nhạc trên máy.
class MusicScreen extends StatefulWidget {
  const MusicScreen({super.key, required this.nav});

  final NavController nav;

  /// Nút Back của máy: đóng trang con / kết quả tìm / về trang chủ của mục.
  static Future<bool> Function()? back;

  /// Trang toàn thẻ, danh sách (để chuyển mục hiện từng khối).
  static bool Function()? library;

  @override
  State<MusicScreen> createState() => _MusicScreenState();
}

/// Phần của mục: 0 trang chủ, 1 tìm kiếm, 2 thư viện tài khoản, 3 nhạc trên máy.
const int _secLocal = 3;

class _MusicScreenState extends State<MusicScreen> {
  int _sec = 0;
  // Đã mở qua phần nào thì giữ nguyên trạng thái của phần đó.
  final Set<int> _visited = {0};
  // Trong nhạc trên máy: 0 bài hát, 1 danh sách phát, 2 tìm kiếm, 3 đã tải.
  int _tab = 0;
  MusicPlaylist? _open;

  final TextEditingController _q = TextEditingController();
  List<Track> _res = [];
  bool _searching = false;
  String _searchErr = '';

  @override
  void initState() {
    super.initState();
    widget.nav.musicBar = _dockPlayer;
    // Chỉ khi trình phát nhúng cũ (WebView) đang mở thì menu mới bỏ hiệu ứng cho đỡ giật.
    widget.nav.musicHeavy = () => MusicPlayer.instance.embed;
    MusicStore.instance.load();
    MusicPlayer.instance.addListener(_localStarted);
    MusicPlayer.instance.addListener(_playerKind);
    YtmPlayer.i.addListener(_playerKind);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _playerKind();
    });
    MusicScreen.library = () => true;
    MusicScreen.back = () async {
      if (YtmNav.i.pop()) return true;
      if (_sec == 1 && (YtmSearchView.back?.call() ?? false)) return true;
      if (_sec == _secLocal && _open != null) {
        setState(() => _open = null);
        return true;
      }
      if (_sec != 0) {
        _show(0);
        return true;
      }
      return false;
    };
  }

  @override
  void dispose() {
    MusicPlayer.instance.removeListener(_localStarted);
    MusicPlayer.instance.removeListener(_playerKind);
    YtmPlayer.i.removeListener(_playerKind);
    widget.nav.musicBar = null;
    widget.nav.musicHeavy = null;
    MusicScreen.back = null;
    MusicScreen.library = null;
    _q.dispose();
    super.dispose();
  }

  /// Bắt đầu phát nhạc trên máy thì tắt trình phát YouTube Music, khỏi có hai thanh phát.
  void _localStarted() {
    if (MusicPlayer.instance.loading && YtmPlayer.i.current != null) unawaited(YtmPlayer.i.stop());
  }

  /// Viên phát nhạc ở đáy (chỗ dock), chỉ hiện khi đang có bài.
  Widget? _dockPlayer() => switch (_kind) {
        1 => const MiniPlayer(),
        2 => const YtmMiniPlayer(),
        _ => null,
      };

  /// 0 = không phát gì, 1 = nhạc trên máy, 2 = YouTube Music. Đổi loại thì báo dock dựng lại.
  int _kind = 0;
  void _playerKind() {
    final k = MusicPlayer.instance.current != null ? 1 : (YtmPlayer.i.current != null ? 2 : 0);
    if (k == _kind) return;
    _kind = k;
    widget.nav.bump();
  }

  void _openSearch() {
    _show(1);
    WidgetsBinding.instance.addPostFrameCallback((_) => YtmSearchView.focusField?.call());
  }

  /// Đầu trang: viên tìm kiếm mảnh và nút lọc / cài đặt.
  Widget _topBar(int section) {
    final cs = PaneLook.music.theme().colorScheme;
    final dim = cs.onSurface.withValues(alpha: 0.6);
    return YtmTopBar(
      onBack: section == 0 ? null : () => _show(0),
      onMenu: _moreMenu,
      onLibrary: () => _show(section == 2 ? 0 : 2),
      inLibrary: section == 2,
      onDark: _toggleDark,
      onDarkHold: () => showLookSheet(context, youtube: false),
      dark: PaneLook.music.dark,
      onLocal: () => _show(section == _secLocal ? 0 : _secLocal),
      inLocal: section == _secLocal,
      field: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: _openSearch,
        child: Row(children: [
          PhosphorIcon(PhosphorIconsDuotone.magnifyingGlass, size: 15, color: dim),
          const SizedBox(width: 8),
          Expanded(
              child: Text('Tìm bài hát…',
                  maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 13, color: dim))),
        ]),
      ),
    );
  }

  /// Sáng / tối của riêng mục Music (bit 0 của lựa chọn giao diện).
  void _toggleDark() {
    final st = AppSettings.instance;
    final dark = PaneLook.music.dark;
    st.update(() => st.ytmLook = dark ? st.ytmLook & ~1 : st.ytmLook | 1);
  }

  bool _importing = false;

  /// Chọn tệp nhạc trong điện thoại và chép vào thư viện của app.
  Future<void> _importLocal() async {
    if (_importing) return;
    _importing = true;
    try {
      final r = await MusicStore.instance.addLocalFiles();
      if (r == null || !mounted) return;
      if (r.added > 0) {
        setState(() {
          _tab = 0;
          _open = null;
        });
      }
      final bad = r.failed > 0 ? ' ${r.failed} tệp không nhập được.' : '';
      showToast(context, r.added > 0 ? 'Đã nhập ${r.added} bài.$bad' : 'Chưa nhập được bài nào.$bad');
    } catch (e) {
      if (mounted) showToast(context, 'Không nhập được nhạc: $e');
    } finally {
      _importing = false;
    }
  }

  void _show(int i) {
    YtmNav.i.clear();
    setState(() {
      _sec = i;
      _visited.add(i);
      _open = null;
    });
    widget.nav.setVisible(true);
    widget.nav.bump();
  }

  Future<void> _search() async {
    final q = _q.text.trim();
    if (q.isEmpty) return;
    setState(() {
      _searching = true;
      _searchErr = '';
    });
    try {
      final r = await MusicYt.search(q);
      if (!mounted) return;
      setState(() {
        _res = r;
        if (r.isEmpty) _searchErr = 'Không thấy kết quả.';
      });
    } catch (e) {
      if (mounted) setState(() => _searchErr = 'Tìm lỗi: $e');
    } finally {
      if (mounted) setState(() => _searching = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final inset = dockInset(context);
    // Đỉnh thanh nhạc khi dock chính đang thu lại thành nút.
    final barTop = inset + kDockBottom + kDockHeight;
    // Sáng / tối, đặc / trong suốt theo lựa chọn riêng của mục này (nút lọc cạnh ô tìm).
    return ListenableBuilder(
      listenable: AppSettings.instance,
      builder: (context, _) {
        final look = PaneLook.music;
        return AnnotatedRegion<SystemUiOverlayStyle>(
          value: look.overlay,
          child: Theme(
            data: look.theme(),
            child: LookScope(
              look: look,
              // Phong cách osu! tự vẽ khung neon nên không lồng thêm khung nền chung.
              framed: look.osu,
              child: OsuText(theme: look.theme(), child: MusicText(child: ColoredBox(
                color: look.solid,
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    if (look.clear) const GlassBackdrop(key: ValueKey('music-bg')),
                    if (look.osu)
                      OsuBackdrop(
                          key: const ValueKey('music-osu-bg'),
                          dark: look.dark,
                          image: AppSettings.instance.bgPath.isNotEmpty),
                    SafeArea(
                      key: const ValueKey('music-body'),
                      bottom: false,
                      child: _PlayerInset(
                        builder: (extra) {
                          final pad = (top: extra, bottom: barTop + 12);
                          // Trang con (album, nghệ sĩ...) chừa thêm chút ở mép trên.
                          return YtmPageStack(
                              pad: (top: extra < 6 ? 6.0 : extra, bottom: pad.bottom), root: _sections(pad));
                        },
                      ),
                    ),
                    // Trình phát nằm trên đầu; thanh chọn phần do dock chung vẽ.
                    Positioned(
                      key: const ValueKey('music-player'),
                      left: 12,
                      right: 12,
                      top: MediaQuery.viewPaddingOf(context).top + 6,
                      child: const EmbedHost(),
                    ),
                  ],
                ),
              ))),
            ),
          ),
        );
      },
    );
  }

  Widget _sections(YtmPad pad) {
    final below = (top: 4.0, bottom: pad.bottom);
    // Các trang (trừ tìm kiếm, có ô riêng) nằm dưới đầu trang chung.
    Widget withBar(int i, Widget child) => Column(
          children: [
            SizedBox(height: pad.top),
            _topBar(i),
            Expanded(child: child),
          ],
        );
    Widget view(int i) => switch (i) {
          0 => withBar(0, YtmHomeView(pad: below)),
          1 => YtmSearchView(pad: pad, onBack: () => _show(0), onMenu: _moreMenu),
          2 => withBar(2, YtmLibraryView(pad: below)),
          _ => withBar(_secLocal, _body(pad.bottom)),
        };
    return Stack(
      fit: StackFit.expand,
      children: [
        for (var i = 0; i <= _secLocal; i++)
          if (_visited.contains(i))
            _SectionPane(key: ValueKey('music-sec-$i'), active: i == _sec, child: view(i)),
      ],
    );
  }

  /// Nút lọc / cài đặt: chuyển phần, thêm nhạc, tải lại, đồng bộ, tài khoản.
  void _moreMenu() {
    final signed = YtmStore.i.signedIn == true;
    showNeoMenu(context, [
      if (_sec != 0) NeoMenuItem('Trang chủ', PhosphorIconsDuotone.houseSimple, () => _show(0)),
      if (_sec != 2) NeoMenuItem('Thư viện', PhosphorIconsDuotone.books, () => _show(2)),
      if (_sec == _secLocal) NeoMenuItem('Thêm nhạc', PhosphorIconsDuotone.plusCircle, _addMenu),
      NeoMenuItem('Tải lại trang chủ', PhosphorIconsDuotone.arrowClockwise, () {
        _show(0);
        YtmStore.i.refreshHome();
      }),
      if (signed)
        NeoMenuItem('Đồng bộ thư viện', PhosphorIconsDuotone.arrowsClockwise, () async {
          _show(2);
          await YtmStore.i.loadLibrary(force: true);
          if (mounted && YtmStore.i.libraryError.isEmpty) showToast(context, 'Đã đồng bộ thư viện.');
        })
      else
        NeoMenuItem('Đăng nhập Google', PhosphorIconsDuotone.signIn, () => ytmSignIn(context)),
      NeoMenuItem('Tài khoản và đăng xuất', PhosphorIconsDuotone.userCircle, () => widget.nav.onSettings?.call()),
      if (YtmPlayer.i.current != null)
        NeoMenuItem('Tắt nhạc', PhosphorIconsDuotone.stopCircle, () => YtmPlayer.i.stop()),
    ]);
  }

  Widget _body(double bottom) {
    return FramedPage(
      bottom: bottom,
      builder: (_, pad) => _open != null
          ? _PlaylistDetail(
              key: ValueKey(_open!.id),
              pl: _open!,
              bottom: pad,
              onBack: () => setState(() => _open = null),
            )
          : _library(pad),
    );
  }

  // ---------------------------------------------------------------- thư viện riêng

  Widget _library(double bottom) {
    final cs = PaneLook.music.theme().colorScheme;
    return ListenableBuilder(
      listenable: MusicStore.instance,
      builder: (context, _) {
        final st = MusicStore.instance;
        final nSaved = st.saved.length;
        final off = st.tracks.values.where((t) => t.hasFile).length;
        Widget tab(int i, String label) {
          final on = _tab == i;
          return Padding(
            padding: const EdgeInsets.only(right: 6),
            child: GestureDetector(
              onTap: () => setState(() => _tab = i),
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                decoration: on
                    ? LuxDecoration(black: true, dark: PaneLook.music.dark, depth: 2, shadow: false)
                    : null,
                child: Text(label,
                    style: TextStyle(
                        fontSize: 14,
                        fontWeight: on ? FontWeight.w900 : FontWeight.w600,
                        color: on ? Lux.goldOnBlack : cs.onSurface.withValues(alpha: 0.6))),
              ),
            ),
          );
        }

        return Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 2, 14, 6),
              child: Row(children: [
                Expanded(
                  child: Text('Nhạc trên máy',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(fontSize: 16, fontWeight: FontWeight.w900, color: cs.onSurface)),
                ),
                LuxButton(
                    icon: PhosphorIconsDuotone.downloadSimple,
                    label: 'Nhập nhạc',
                    black: true,
                    height: 32,
                    onTap: _importLocal),
              ]),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 4, 12, 8),
              child: SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Row(children: [
                  tab(0, 'Bài hát ($nSaved)'),
                  tab(1, 'Danh sách (${st.playlists.length})'),
                  tab(2, 'Tìm kiếm'),
                  tab(3, 'Đã tải ($off)'),
                  tab(4, 'Gần đây'),
                ]),
              ),
            ),
            Expanded(
              child: switch (_tab) {
                0 => _songs(bottom),
                1 => _lists(bottom),
                2 => _searchTab(bottom),
                4 => _recent(bottom),
                _ => _offline(bottom),
              },
            ),
          ],
        );
      },
    );
  }

  Widget _rise(int i, Widget child) => i < 9 ? RiseIn(index: i, child: child) : child;

  Widget _empty(String s) {
    final cs = PaneLook.music.theme().colorScheme;
    return Padding(
      padding: const EdgeInsets.all(28),
      child: Center(
        child: Text(s,
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 15.5, height: 1.45, color: cs.onSurface.withValues(alpha: 0.7))),
      ),
    );
  }

  Widget _playBar(List<Track> list) {
    Widget btn(PhosphorDuotoneIconData i, String t, VoidCallback f, {bool black = false}) => Padding(
          padding: const EdgeInsets.only(right: 8),
          child: LuxButton(icon: i, label: t, black: black, height: 36, onTap: f),
        );
    return Padding(
      padding: const EdgeInsets.fromLTRB(14, 0, 14, 6),
      child: Row(children: [
        btn(PhosphorIconsDuotone.play, 'Phát tất cả', () {
          MusicPlayer.instance.shuffle = false;
          MusicPlayer.instance.playQueue(list, 0);
        }, black: true),
        btn(PhosphorIconsDuotone.shuffle, 'Ngẫu nhiên', () {
          MusicPlayer.instance.shuffle = true;
          MusicPlayer.instance.playQueue(list, (list.length * (DateTime.now().millisecond / 1000)).floor());
        }),
      ]),
    );
  }

  Widget _songs(double bottom) {
    final st = MusicStore.instance;
    final list = [for (final k in st.saved) if (st.tracks[k] != null) st.tracks[k]!]
      ..sort((a, b) => b.addedAt.compareTo(a.addedAt));
    if (list.isEmpty) {
      return _empty(
          'Chưa có bài nào.\n\nBấm "Nhập nhạc" để chọn tệp nhạc trong điện thoại (giữ lâu để chọn nhiều tệp).');
    }
    return Column(
      children: [
        _playBar(list),
        Expanded(
          child: ListView.builder(
            padding: EdgeInsets.fromLTRB(8, 0, 8, bottom),
            itemCount: list.length,
            itemBuilder: (_, i) => _rise(
              i,
              TrackTile(
                t: list[i],
                onTap: () => MusicPlayer.instance.playQueue(list, i),
                onRemove: () => st.unsave(list[i].key),
                removeLabel: 'Bỏ khỏi thư viện riêng',
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _recent(double bottom) {
    final st = MusicStore.instance;
    final list = st.recentOf();
    if (list.isEmpty) return _empty('Chưa nghe bài nào.');
    return ListView.builder(
      padding: EdgeInsets.fromLTRB(8, 0, 8, bottom),
      itemCount: list.length + 1,
      itemBuilder: (_, i) => i == list.length
          ? TextButton(onPressed: st.clearRecent, child: const Text('Xóa lịch sử nghe'))
          : _rise(i, TrackTile(t: list[i], showSave: true, onTap: () => MusicPlayer.instance.playQueue(list, i))),
    );
  }

  Widget _lists(double bottom) {
    final st = MusicStore.instance;
    final cs = PaneLook.music.theme().colorScheme;
    return ListView(
      padding: EdgeInsets.fromLTRB(12, 0, 12, bottom),
      children: [
        ListTile(
          onTap: () async {
            final n = await askText(context, 'Tên danh sách phát', '');
            if (n != null) st.createPlaylist(n);
          },
          leading: Container(
            width: 46,
            height: 46,
            decoration: BoxDecoration(
                color: cs.primary.withValues(alpha: 0.18), borderRadius: BorderRadius.circular(12)),
            child: PhosphorIcon(PhosphorIconsDuotone.plus, color: cs.primary, size: 28),
          ),
          title: const Text('Tạo danh sách phát', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
        ),
        if (st.playlists.isEmpty)
          _empty('Chưa có danh sách phát nào.')
        else
          for (final l in st.playlists)
            ListTile(
              onTap: () => setState(() => _open = l),
              leading: PlaylistCover(l),
              title: Text(l.name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
              subtitle: Text(
                  '${l.keys.length} bài · ${l.mine ? 'Của bạn' : musicSrc(l.source).name}',
                  style: const TextStyle(fontSize: 13.5)),
              trailing: const PhosphorIcon(PhosphorIconsDuotone.caretRight),
            ),
      ],
    );
  }

  Widget _searchTab(double bottom) {
    final cs = PaneLook.music.theme().colorScheme;
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(14, 0, 14, 8),
          child: GlassBox(
            radius: 99,
            blur: 0,
            padding: const EdgeInsets.symmetric(horizontal: 14),
            child: Row(
              children: [
                PhosphorIcon(PhosphorIconsDuotone.magnifyingGlass, size: 26, color: cs.onSurface.withValues(alpha: 0.7)),
                const SizedBox(width: 8),
                Expanded(
                  child: TextField(
                    controller: _q,
                    textInputAction: TextInputAction.search,
                    onSubmitted: (_) => _search(),
                    style: const TextStyle(fontSize: 17),
                    decoration: const InputDecoration(
                      hintText: 'Tìm bài hát trên YouTube',
                      border: InputBorder.none,
                      enabledBorder: InputBorder.none,
                      focusedBorder: InputBorder.none,
                      filled: false,
                    ),
                  ),
                ),
                if (_searching)
                  const SizedBox(
                      width: 22, height: 22, child: CircularProgressIndicator(strokeWidth: 2.5))
                else
                  IconButton(
                    onPressed: _search,
                    icon: PhosphorIcon(PhosphorIconsDuotone.arrowRight, color: cs.primary, size: 26),
                  ),
              ],
            ),
          ),
        ),
        Expanded(
          child: _res.isEmpty
              ? _empty(_searchErr.isEmpty
                  ? 'Gõ tên bài hoặc nghệ sĩ để nghe ngay. Bấm biểu tượng lưu để đưa vào thư viện riêng, biểu tượng mũi tên xuống để tải về máy.'
                  : _searchErr)
              : ListView.builder(
                  padding: EdgeInsets.fromLTRB(8, 0, 8, bottom),
                  itemCount: _res.length,
                  itemBuilder: (_, i) => TrackTile(
                    t: _res[i],
                    showSave: true,
                    onTap: () => MusicPlayer.instance.playQueue(_res, i),
                  ),
                ),
        ),
      ],
    );
  }

  Widget _offline(double bottom) {
    final st = MusicStore.instance;
    final list = [
      for (final t in st.tracks.values)
        if (t.hasFile || st.downloads.containsKey(t.key)) t
    ]..sort((a, b) => b.addedAt.compareTo(a.addedAt));
    if (list.isEmpty) {
      return _empty(
          'Chưa có bài nào nghe được không cần mạng.\n\nBấm biểu tượng mũi tên xuống cạnh bài trong tab "Tìm kiếm", hoặc "Tải về máy" trong menu bài YouTube Music.');
    }
    return Column(
      children: [
        _playBar([for (final t in list) if (t.hasFile) t]),
        Expanded(
          child: ListView.builder(
            padding: EdgeInsets.fromLTRB(8, 0, 8, bottom),
            itemCount: list.length,
            itemBuilder: (_, i) => TrackTile(
              t: list[i],
              onTap: () {
                final play = [for (final t in list) if (t.hasFile) t];
                final at = play.indexWhere((x) => x.key == list[i].key);
                if (at >= 0) MusicPlayer.instance.playQueue(play, at);
              },
            ),
          ),
        ),
      ],
    );
  }

  void _addMenu() {
    final st = MusicStore.instance;
    showNeoMenu(context, [
      NeoMenuItem('Thêm nhạc từ máy', PhosphorIconsDuotone.folderOpen, _importLocal),
      NeoMenuItem('Dán link âm thanh', PhosphorIconsDuotone.link, () async {
        final u = await askText(context, 'Link mp3 / m4a / m3u8', '', hint: 'https://...');
        if (u == null || !u.trim().startsWith('http')) return;
        if (!mounted) return;
        final n = await askText(context, 'Tên bài (có thể để trống)', '');
        st.addUrl(u, n ?? '');
        if (mounted) showToast(context, 'Đã lưu link vào thư viện riêng.');
      }),
      NeoMenuItem('Nhập danh sách phát YouTube', PhosphorIconsDuotone.listChecks, () async {
        final u = await askText(context, 'Link danh sách phát YouTube', '', hint: 'https://youtube.com/playlist?list=...');
        if (u == null || u.trim().isEmpty) return;
        if (mounted) showToast(context, 'Đang đọc danh sách…');
        try {
          final r = await MusicYt.playlist(u.trim());
          st.importPlaylist(source: 'youtube', name: r.name, remote: u.trim(), list: r.tracks);
          if (mounted) showToast(context, 'Đã nhập "${r.name}" (${r.tracks.length} bài).');
        } catch (e) {
          if (mounted) showToast(context, 'Không đọc được danh sách: $e');
        }
      }),
      NeoMenuItem('Tạo danh sách phát', PhosphorIconsDuotone.queue, () async {
        final n = await askText(context, 'Tên danh sách phát', '');
        if (n != null) st.createPlaylist(n);
        if (mounted) setState(() => _tab = 1);
      }),
    ]);
  }
}

/// Chừa chỗ đầu trang cho trình phát. Chỉ dựng lại trang khi chiều cao trình phát đổi, không phải
/// mỗi lần thanh tiến độ nhích (trước đây cả màn Music bị dựng lại liên tục khi đang phát).
class _PlayerInset extends StatefulWidget {
  const _PlayerInset({required this.builder});
  final Widget Function(double extra) builder;

  @override
  State<_PlayerInset> createState() => _PlayerInsetState();
}

class _PlayerInsetState extends State<_PlayerInset> {
  double _extra = _measure();

  static double _measure() {
    final p = MusicPlayer.instance;
    final t = p.current;
    return t != null && p.embed ? embedHeight(t.source) + 8 : 0;
  }

  void _changed() {
    final v = _measure();
    if (v != _extra) setState(() => _extra = v);
  }

  @override
  void initState() {
    super.initState();
    MusicPlayer.instance.addListener(_changed);
  }

  @override
  void dispose() {
    MusicPlayer.instance.removeListener(_changed);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.builder(_extra);
}

/// Một phần của mục Music: ẩn thì giữ trạng thái, mở ra thì trượt nhẹ từ dưới lên.
class _SectionPane extends StatefulWidget {
  const _SectionPane({super.key, required this.active, required this.child});
  final bool active;
  final Widget child;

  @override
  State<_SectionPane> createState() => _SectionPaneState();
}

class _SectionPaneState extends State<_SectionPane> with SingleTickerProviderStateMixin {
  late final AnimationController _c =
      AnimationController(vsync: this, duration: const Duration(milliseconds: 260), value: 1);
  late final Animation<double> _t = CurvedAnimation(parent: _c, curve: Curves.easeOutCubic);

  @override
  void didUpdateWidget(_SectionPane old) {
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
    return Offstage(
      offstage: !widget.active,
      child: TickerMode(
        enabled: widget.active,
        child: FadeTransition(
          opacity: _t,
          child: AnimatedBuilder(
            animation: _t,
            child: widget.child,
            builder: (_, child) => Transform.translate(offset: Offset(0, (1 - _t.value) * 28), child: child),
          ),
        ),
      ),
    );
  }
}

/// Chi tiết một danh sách phát (của mình hoặc đồng bộ từ nền tảng).
class _PlaylistDetail extends StatelessWidget {
  const _PlaylistDetail(
      {super.key, required this.pl, required this.bottom, required this.onBack});
  final MusicPlaylist pl;
  final double bottom;
  final VoidCallback onBack;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final st = MusicStore.instance;
    return ListenableBuilder(
      listenable: st,
      builder: (context, _) {
        final list = st.tracksOf(pl);
        final src = musicSrc(pl.source);
        Widget btn(PhosphorDuotoneIconData i, String t, VoidCallback f, {bool black = false}) => Padding(
              padding: const EdgeInsets.only(right: 8, bottom: 6),
              child: LuxButton(icon: i, label: t, black: black, height: 36, onTap: f),
            );
        return Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(6, 0, 12, 0),
              child: Row(
                children: [
                  IconButton(
                      onPressed: onBack,
                      icon: PhosphorIcon(PhosphorIconsDuotone.arrowLeft, size: 28, color: cs.onSurface)),
                  GestureDetector(
                    onTap: () => pickPlaylistCover(context, pl),
                    child: PlaylistCover(pl, size: 56),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(pl.name,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w900)),
                        Text('${list.length} bài · ${pl.mine ? 'Của bạn' : src.name}',
                            style: TextStyle(fontSize: 13.5, color: cs.onSurface.withValues(alpha: 0.65))),
                      ],
                    ),
                  ),
                  if (pl.mine)
                    IconButton(
                      onPressed: () => showNeoMenu(context, [
                        NeoMenuItem('Đổi ảnh bìa', PhosphorIconsDuotone.image, () => pickPlaylistCover(context, pl)),
                        NeoMenuItem('Đổi tên', PhosphorIconsDuotone.pencilSimple, () async {
                          final n = await askText(context, 'Tên danh sách phát', pl.name);
                          if (n != null) st.rename(pl, n);
                        }),
                        NeoMenuItem('Xóa danh sách', PhosphorIconsDuotone.trash, () {
                          st.deletePlaylist(pl);
                          onBack();
                        }, color: Colors.redAccent),
                      ]),
                      icon: PhosphorIcon(PhosphorIconsDuotone.dotsThreeVertical, size: 28, color: cs.onSurface),
                    )
                  else
                    IconButton(
                      tooltip: 'Xóa danh sách đồng bộ',
                      onPressed: () {
                        st.deletePlaylist(pl);
                        onBack();
                      },
                      icon: const PhosphorIcon(PhosphorIconsDuotone.trash, size: 26, color: Colors.redAccent),
                    ),
                ],
              ),
            ),
            if (list.isNotEmpty)
              Padding(
                padding: const EdgeInsets.fromLTRB(14, 4, 14, 0),
                child: Wrap(children: [
                  btn(PhosphorIconsDuotone.play, 'Phát tất cả', () {
                    MusicPlayer.instance.shuffle = false;
                    MusicPlayer.instance.playQueue(list, 0);
                  }, black: true),
                  btn(PhosphorIconsDuotone.bookmarkSimple, 'Lưu tất cả vào thư viện', () {
                    final n = st.saveAll(list);
                    showToast(context, 'Đã lưu $n bài mới vào thư viện riêng.');
                  }),
                  if (list.any((t) => t.canDownload))
                    btn(PhosphorIconsDuotone.downloadSimple, 'Tải các bài tải được', () async {
                      var n = 0;
                      for (final t in list) {
                        if (t.canDownload && !st.downloads.containsKey(t.key)) {
                          n++;
                          await st.download(t);
                        }
                      }
                      if (context.mounted) showToast(context, 'Đang tải $n bài…');
                    }),
                ]),
              ),
            Expanded(
              child: list.isEmpty
                  ? const Center(child: Text('Danh sách trống.', style: TextStyle(fontSize: 15)))
                  : ListView.builder(
                      padding: EdgeInsets.fromLTRB(8, 0, 8, bottom),
                      itemCount: list.length,
                      itemBuilder: (_, i) => TrackTile(
                        t: list[i],
                        showSave: true,
                        onTap: () => MusicPlayer.instance.playQueue(list, i),
                        onRemove: pl.mine ? () => st.removeFromPlaylist(pl, list[i].key) : null,
                      ),
                    ),
            ),
          ],
        );
      },
    );
  }
}
