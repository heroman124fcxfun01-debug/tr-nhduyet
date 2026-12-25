import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../core/app_settings.dart';
import '../../core/toast.dart';
import '../../core/widgets/floating_nav.dart';
import '../../core/widgets/stable_insets.dart';
import '../../core/widgets/glass.dart';
import '../../core/widgets/neo_controls.dart';
import 'music_models.dart';
import 'online/embed_player.dart';
import 'online/web_now.dart';
import 'online/web_platform.dart';
import 'music_player.dart';
import 'music_store.dart';
import 'music_widgets.dart';
import 'music_yt.dart';

/// Mục Music: thư viện riêng + 4 mục nền tảng (Zing MP3, NhacCuaTui, YouTube Music, Spotify),
/// mỗi mục mở thẳng trang web chính thức của nền tảng (`online/web_platform.dart`).
const List<String> _kPlat = ['zing', 'nct', 'ytmusic', 'spotify'];

class MusicScreen extends StatefulWidget {
  const MusicScreen({super.key, required this.nav});

  final NavController nav;

  /// Nút Back của máy: lùi trong trang nhạc đang xem, nếu có.
  static Future<bool> Function()? back;

  @override
  State<MusicScreen> createState() => _MusicScreenState();
}

class _MusicScreenState extends State<MusicScreen> {
  // 0 = thư viện riêng, 1.. = nền tảng theo _kPlat.
  int _sec = 0;
  // Trong thư viện: 0 bài hát, 1 danh sách phát, 2 tìm kiếm, 3 đã tải.
  int _tab = 0;
  MusicPlaylist? _open;

  final TextEditingController _q = TextEditingController();
  List<Track> _res = [];
  bool _searching = false;
  String _searchErr = '';

  final GlobalKey<MusicWebHostState> _web = GlobalKey<MusicWebHostState>();

  // Đang xem một trang nhạc: tràn viền (ẩn thanh trạng thái và thanh điều hướng của máy).
  bool _fullOn = false;
  bool get _edge => _sec > 0 && _open == null;
  bool get _full => widget.nav.tab == AppTab.music && _edge;

  void _applyUi() {
    // Không đổi gì thì để yên hẹn giờ đang chạy (nhất là hẹn nhả lề sau khi rời trang toàn màn).
    if (_full == _fullOn) {
      if (_fullOn || !StableInsets.hold.value) _uiT?.cancel();
      return;
    }
    _uiT?.cancel();
    if (!_full) {
      // Rời trang toàn màn: hiện lại thanh hệ thống ngay, lề vẫn giữ nguyên nên không có gì bị đẩy.
      _fullOn = false;
      SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
      _uiT = Timer(const Duration(milliseconds: 700), () => StableInsets.hold.value = false);
      return;
    }
    // Vào trang toàn màn: đợi trang trượt xong mới ẩn thanh hệ thống.
    _uiT = Timer(const Duration(milliseconds: 420), () {
      if (!mounted || !_full || _fullOn) return;
      _fullOn = true;
      StableInsets.hold.value = true;
      SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky);
    });
  }

  Timer? _uiT;

  // Vuốt lên trên trang thì ẩn thanh, vuốt xuống thì hiện (như YouTube). Đo ngón tay nên đúng cả với
  // trang cuộn trong khung riêng.
  int _fingers = 0;
  double _drag = 0;

  void _onDrag(PointerMoveEvent e) {
    final dy = e.delta.dy;
    if (_fingers != 1 || dy.abs() <= e.delta.dx.abs()) return;
    _drag = (dy > 0) == (_drag > 0) ? _drag + dy : dy;
    if (_drag < -28) widget.nav.setVisible(false);
    if (_drag > 28) widget.nav.setVisible(true);
  }

  void _onUp(PointerEvent _) {
    if (_fingers > 0) _fingers--;
  }

  @override
  void initState() {
    super.initState();
    widget.nav.addListener(_applyUi);
    MusicStore.instance.load();
    MusicScreen.back = () async => _sec > 0 && (await _web.currentState?.back() ?? false);
  }

  @override
  void dispose() {
    _uiT?.cancel();
    widget.nav.removeListener(_applyUi);
    MusicScreen.back = null;
    _q.dispose();
    super.dispose();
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
    final inset = MediaQuery.paddingOf(context).bottom;
    // Đỉnh thanh nhạc khi dock chính đang thu lại thành nút.
    final barTop = inset + kDockBottom + kDockHeight;
    return Stack(
      fit: StackFit.expand,
      children: [
        const GlassBackdrop(),
        SafeArea(
          bottom: false,
          top: !_edge,
          left: !_edge,
          right: !_edge,
          child: _PlayerInset(
            builder: (extra) => Stack(
              fit: StackFit.expand,
              children: [
                // Khung nhạc nằm trên đầu nên danh sách chừa chỗ phía trên.
                if (_sec == 0 || _open != null)
                  Padding(padding: EdgeInsets.only(top: extra > 12 ? extra : 0), child: _body(barTop + 12)),
                // Luôn nằm trong cây để trang đang phát không bị tắt khi đổi mục.
                // Trang web chiếm trọn màn hình, thanh chọn nguồn nổi lên trên và tự ẩn khi vuốt.
                Listener(
                  onPointerDown: (_) {
                    _fingers++;
                    _drag = 0;
                  },
                  onPointerMove: _onDrag,
                  onPointerUp: _onUp,
                  onPointerCancel: _onUp,
                  child: MusicWebHost(
                      key: _web, platform: _sec > 0 && _open == null ? _kPlat[_sec - 1] : null),
                ),
              ],
            ),
          ),
        ),
        // Trình phát và thanh chọn nguồn: dock chính xổ ra thì nhích lên trên nó.
        ListenableBuilder(
          key: const ValueKey('music-bar'),
          listenable: widget.nav,
          builder: (context, _) {
            final open = widget.nav.ytDockOpen;
            final base = inset + kDockBottom + (open ? kDockHeight + 8 : 0);
            final away = !widget.nav.visible;
            final show = !widget.nav.keyboard;
            return Stack(
              fit: StackFit.expand,
              children: [
                AnimatedPositioned(
                  key: const ValueKey('music-player'),
                  duration: _sec > 0 ? Duration.zero : const Duration(milliseconds: 240),
                  curve: Curves.easeOutCubic,
                  left: 12,
                  right: 12,
                  top: MediaQuery.viewPaddingOf(context).top + 6,
                  child: const Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      EmbedHost(),
                      SizedBox(height: 4),
                      MiniPlayer(),
                      WebNowCard(),
                    ],
                  ),
                ),
                AnimatedPositioned(
                  key: const ValueKey('music-nav'),
                  duration: const Duration(milliseconds: 240),
                  curve: Curves.easeOutCubic,
                  left: 12,
                  // Chừa chỗ bên phải cho nút mở dock chính.
                  right: open ? 12 : 12 + kDockHeight + 8,
                  bottom: base,
                  child: Offstage(
                    offstage: !show,
                    child: IgnorePointer(
                      ignoring: away,
                      child: AnimatedSlide(
                        duration: const Duration(milliseconds: 280),
                        curve: Curves.easeInOutCubic,
                        offset: away ? const Offset(0, 2.2) : Offset.zero,
                        child: _navBar(),
                      ),
                    ),
                  ),
                ),
              ],
            );
          },
        ),
      ],
    );
  }

  /// Thanh dưới của mục Music: thư viện, các trang nhạc và nút thao tác.
  Widget _navBar() {
    final cs = Theme.of(context).colorScheme;
    Widget item(int i, String tip, IconData icon, Color color) {
      final on = _sec == i;
      return Expanded(
        child: Tooltip(
          message: tip,
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: () {
              setState(() {
                _sec = i;
                _open = null;
              });
              widget.nav.setVisible(true);
              _applyUi();
            },
            child: Center(
              child: Container(
                width: 38,
                height: 34,
                decoration: BoxDecoration(
                  color: on ? color.withValues(alpha: 0.22) : Colors.transparent,
                  borderRadius: BorderRadius.circular(17),
                ),
                child: Icon(icon, size: 23, color: on ? color : cs.onSurface.withValues(alpha: 0.75)),
              ),
            ),
          ),
        ),
      );
    }

    return RepaintBoundary(
      child: GlassBox(
        height: kDockHeight,
        // Cùng độ mờ với dock chính; trên trang web thì theo công tắc trong Cài đặt.
        blur: _sec > 0 && !AppSettings.instance.glassWebBlur ? 0 : 12,
        padding: const EdgeInsets.symmetric(horizontal: 4),
        child: Row(
          children: [
            item(0, 'Thư viện', Icons.library_music_rounded, cs.primary),
            for (var i = 0; i < _kPlat.length; i++)
              item(i + 1, musicSrc(_kPlat[i]).name,
                  _kPlat[i] == 'ytmusic' ? Icons.play_circle_fill_rounded : musicSrc(_kPlat[i]).icon,
                  musicSrc(_kPlat[i]).color),
            Expanded(
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: _moreMenu,
                child: Center(child: Icon(Icons.more_horiz_rounded, size: 24, color: cs.onSurface)),
              ),
            ),
          ],
        ),
      ),
    );
  }

  /// Nút ba chấm: ở Thư viện là thêm nhạc, ở trang web là lùi / trang chủ / tải lại.
  void _moreMenu() {
    if (_sec == 0) {
      _addMenu();
      return;
    }
    showNeoMenu(context, [
      NeoMenuItem('Lùi', Icons.arrow_back_rounded, () => _web.currentState?.back()),
      NeoMenuItem('Trang chủ', Icons.home_rounded, () => _web.currentState?.home()),
      NeoMenuItem('Tải lại', Icons.refresh_rounded, () => _web.currentState?.reload()),
      if (_kPlat[_sec - 1] != 'zing')
        NeoMenuItem('Đổi kiểu máy tính / điện thoại', Icons.desktop_windows_rounded,
            () => _web.currentState?.toggleDesktop()),
    ]);
  }

  Widget _body(double bottom) {
    if (_open != null) {
      return _PlaylistDetail(
        key: ValueKey(_open!.id),
        pl: _open!,
        bottom: bottom,
        onBack: () => setState(() => _open = null),
      );
    }
    return _library(bottom);
  }

  // ---------------------------------------------------------------- thư viện riêng

  Widget _library(double bottom) {
    final cs = Theme.of(context).colorScheme;
    return ListenableBuilder(
      listenable: MusicStore.instance,
      builder: (context, _) {
        final st = MusicStore.instance;
        final nSaved = st.saved.length;
        final off = st.tracks.values.where((t) => t.hasFile).length;
        Widget tab(int i, String label) {
          final on = _tab == i;
          return Padding(
            padding: const EdgeInsets.only(right: 18),
            child: GestureDetector(
              onTap: () => setState(() => _tab = i),
              child: Text(label,
                  style: TextStyle(
                      fontSize: 14.5,
                      fontWeight: on ? FontWeight.w900 : FontWeight.w600,
                      color: on ? cs.primary : cs.onSurface.withValues(alpha: 0.6))),
            ),
          );
        }

        return Column(
          children: [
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

  Widget _empty(String s) {
    final cs = Theme.of(context).colorScheme;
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
    final cs = Theme.of(context).colorScheme;
    Widget btn(IconData i, String t, VoidCallback f) => Padding(
          padding: const EdgeInsets.only(right: 8),
          child: GestureDetector(
            onTap: f,
            child: GlassBox(
              radius: 99,
              blur: 0,
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
              child: Row(mainAxisSize: MainAxisSize.min, children: [
                Icon(i, size: 19, color: cs.primary),
                const SizedBox(width: 6),
                Text(t, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w800)),
              ]),
            ),
          ),
        );
    return Padding(
      padding: const EdgeInsets.fromLTRB(14, 0, 14, 6),
      child: Row(children: [
        btn(Icons.play_arrow_rounded, 'Phát tất cả', () {
          MusicPlayer.instance.shuffle = false;
          MusicPlayer.instance.playQueue(list, 0);
        }),
        btn(Icons.shuffle_rounded, 'Ngẫu nhiên', () {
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
          'Thư viện riêng đang trống.\n\nBấm dấu + để thêm nhạc từ máy, hoặc vào "Tìm kiếm" để nghe nhạc YouTube, hoặc đồng bộ danh sách phát từ YouTube Music, Spotify... rồi bấm biểu tượng lưu cạnh bài.');
    }
    return Column(
      children: [
        _playBar(list),
        Expanded(
          child: ListView.builder(
            padding: EdgeInsets.fromLTRB(8, 0, 8, bottom),
            itemCount: list.length,
            itemBuilder: (_, i) => TrackTile(
              t: list[i],
              onTap: () => MusicPlayer.instance.playQueue(list, i),
              onRemove: () => st.unsave(list[i].key),
              removeLabel: 'Bỏ khỏi thư viện riêng',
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
          : TrackTile(t: list[i], showSave: true, onTap: () => MusicPlayer.instance.playQueue(list, i)),
    );
  }

  Widget _lists(double bottom) {
    final st = MusicStore.instance;
    final cs = Theme.of(context).colorScheme;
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
            child: Icon(Icons.add_rounded, color: cs.primary, size: 28),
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
              trailing: const Icon(Icons.chevron_right_rounded),
            ),
      ],
    );
  }

  Widget _searchTab(double bottom) {
    final cs = Theme.of(context).colorScheme;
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
                Icon(Icons.search_rounded, size: 26, color: cs.onSurface.withValues(alpha: 0.7)),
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
                    icon: Icon(Icons.arrow_forward_rounded, color: cs.primary, size: 26),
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
          'Chưa có bài nào nghe được không cần mạng.\n\nBấm biểu tượng mũi tên xuống cạnh bài YouTube hoặc link âm thanh để tải về máy. Bài SoundCloud tải được khi nghệ sĩ bật cho tải. YouTube Music, Spotify, Deezer chỉ nghe online.');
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
      NeoMenuItem('Thêm nhạc từ máy', Icons.folder_open_rounded, () async {
        final n = await st.addLocalFiles();
        if (mounted && n > 0) showToast(context, 'Đã thêm $n bài vào thư viện riêng.');
      }),
      NeoMenuItem('Dán link âm thanh', Icons.link_rounded, () async {
        final u = await askText(context, 'Link mp3 / m4a / m3u8', '', hint: 'https://...');
        if (u == null || !u.trim().startsWith('http')) return;
        if (!mounted) return;
        final n = await askText(context, 'Tên bài (có thể để trống)', '');
        st.addUrl(u, n ?? '');
        if (mounted) showToast(context, 'Đã lưu link vào thư viện riêng.');
      }),
      NeoMenuItem('Nhập danh sách phát YouTube', Icons.playlist_add_check_rounded, () async {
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
      NeoMenuItem('Tạo danh sách phát', Icons.queue_music_rounded, () async {
        final n = await askText(context, 'Tên danh sách phát', '');
        if (n != null) st.createPlaylist(n);
        if (mounted) setState(() => _tab = 1);
      }),
    ]);
  }
}

/// Chừa chỗ cuối trang cho trình phát. Chỉ dựng lại trang khi chiều cao trình phát đổi, không phải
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
    final web = WebNow.instance.active ? 60.0 : 0.0;
    if (t == null) return web > 0 ? web + 8 : 12;
    return 92 + web + (p.embed ? embedHeight(t.source) + 4 : 0);
  }

  void _changed() {
    final v = _measure();
    if (v != _extra) setState(() => _extra = v);
  }

  @override
  void initState() {
    super.initState();
    MusicPlayer.instance.addListener(_changed);
    WebNow.instance.addListener(_changed);
  }

  @override
  void dispose() {
    MusicPlayer.instance.removeListener(_changed);
    WebNow.instance.removeListener(_changed);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.builder(_extra);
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
        Widget btn(IconData i, String t, VoidCallback f) => Padding(
              padding: const EdgeInsets.only(right: 8, bottom: 6),
              child: GestureDetector(
                onTap: f,
                child: GlassBox(
                  radius: 99,
                  blur: 0,
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
                  child: Row(mainAxisSize: MainAxisSize.min, children: [
                    Icon(i, size: 19, color: cs.primary),
                    const SizedBox(width: 5),
                    Text(t, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w800)),
                  ]),
                ),
              ),
            );
        return Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(6, 0, 12, 0),
              child: Row(
                children: [
                  IconButton(
                      onPressed: onBack,
                      icon: Icon(Icons.arrow_back_rounded, size: 28, color: cs.onSurface)),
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
                        NeoMenuItem('Đổi ảnh bìa', Icons.image_rounded, () => pickPlaylistCover(context, pl)),
                        NeoMenuItem('Đổi tên', Icons.edit_rounded, () async {
                          final n = await askText(context, 'Tên danh sách phát', pl.name);
                          if (n != null) st.rename(pl, n);
                        }),
                        NeoMenuItem('Xóa danh sách', Icons.delete_outline_rounded, () {
                          st.deletePlaylist(pl);
                          onBack();
                        }, color: Colors.redAccent),
                      ]),
                      icon: Icon(Icons.more_vert_rounded, size: 28, color: cs.onSurface),
                    )
                  else
                    IconButton(
                      tooltip: 'Xóa danh sách đồng bộ',
                      onPressed: () {
                        st.deletePlaylist(pl);
                        onBack();
                      },
                      icon: const Icon(Icons.delete_outline_rounded, size: 26, color: Colors.redAccent),
                    ),
                ],
              ),
            ),
            if (list.isNotEmpty)
              Padding(
                padding: const EdgeInsets.fromLTRB(14, 4, 14, 0),
                child: Wrap(children: [
                  btn(Icons.play_arrow_rounded, 'Phát tất cả', () {
                    MusicPlayer.instance.shuffle = false;
                    MusicPlayer.instance.playQueue(list, 0);
                  }),
                  btn(Icons.bookmark_add_rounded, 'Lưu tất cả vào thư viện', () {
                    final n = st.saveAll(list);
                    showToast(context, 'Đã lưu $n bài mới vào thư viện riêng.');
                  }),
                  if (list.any((t) => t.canDownload))
                    btn(Icons.download_rounded, 'Tải các bài tải được', () async {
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
