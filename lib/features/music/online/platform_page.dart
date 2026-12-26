import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:phosphor_flutter/phosphor_flutter.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../core/toast.dart';
import '../../../core/widgets/glass.dart';
import '../music_models.dart';
import '../music_player.dart';
import '../music_store.dart';
import '../music_widgets.dart';
import 'platform_api.dart';

/// Trang của một nền tảng, bày như một ứng dụng nghe nhạc: các nhóm bài, album, danh sách phát,
/// nghe gần đây, tìm kiếm và dán link.
class PlatformPage extends StatefulWidget {
  const PlatformPage({super.key, required this.platform, required this.onOpen, required this.bottom});
  final String platform;
  final void Function(MusicPlaylist) onOpen;
  final double bottom;

  @override
  State<PlatformPage> createState() => _PlatformPageState();
}

/// Trạng thái đang xem của một nền tảng, giữ lại khi chuyển qua lại giữa các mục.
class _Shown {
  List<MusicGroup> groups = [];
  List<MusicGroup> albums = [];
  List<MusicGroup> lists = [];
  String title = '';
  List<Track> tracks = [];
  bool started = false;
}

final Map<String, _Shown> _cache = {};

/// Ca sĩ nữ cho các nhóm "Nhạc nữ" (nền tảng không cho biết giới tính nên chọn sẵn theo tên).
const _women = {
  'Nhạc nữ Việt': [
    'Mỹ Tâm', 'Hòa Minzy', 'Hương Tràm', 'Bích Phương', 'Hoàng Thùy Linh',
    'MIN', 'tlinh', 'Phương Ly', 'AMEE', 'Văn Mai Hương'
  ],
  'Nữ Âu Mỹ': ['Taylor Swift', 'Adele', 'Billie Eilish', 'Ariana Grande', 'Dua Lipa', 'Olivia Rodrigo'],
  'Nữ Hàn': ['IU', 'BLACKPINK', 'NewJeans', 'TWICE', 'TAEYEON'],
};

const _queries = [
  ('Nhạc nữ', 'nhạc trẻ nữ ca sĩ'),
  ('V-Pop', 'v-pop'),
  ('US-UK', 'top pop hits'),
  ('K-Pop', 'k-pop'),
  ('Lofi', 'lofi chill'),
  ('Bolero', 'bolero'),
  ('EDM', 'edm remix'),
];

class _PlatformPageState extends State<PlatformPage> {
  final _q = TextEditingController();
  final _link = TextEditingController();
  bool _busy = false;
  String _err = '';
  int _round = 0;

  String get pf => widget.platform;
  MusicSrc get src => musicSrc(pf);
  _Shown get s => _cache.putIfAbsent(pf, _Shown.new);

  @override
  void initState() {
    super.initState();
    _start();
  }

  @override
  void dispose() {
    _q.dispose();
    _link.dispose();
    super.dispose();
  }

  Future<void> _start() async {
    await MusicKeys.load();
    if (!mounted) return;
    if (s.started) {
      setState(() {});
      return;
    }
    s.started = true;
    _buildGroups();
    if (pf == 'deezer') {
      // Nhóm bài có sẵn hiện ngay; album, danh sách, thể loại nạp thêm sau.
      _extras();
    }
    if (MusicKeys.ready(pf) && s.groups.isNotEmpty) {
      await _show(s.groups.first);
    } else if (mounted) {
      setState(() {});
    }
  }

  void _buildGroups() {
    final g = <MusicGroup>[];
    if (pf == 'deezer') {
      g.add(MusicGroup('Thịnh hành', () => PlatformApi.deezerChart()));
      for (final e in _women.entries) {
        g.add(MusicGroup(e.key, () => PlatformApi.deezerArtists(e.value)));
      }
    } else if (MusicKeys.ready(pf)) {
      if (pf == 'ytmusic') g.add(MusicGroup('Thịnh hành', PlatformApi.youtubeTrending));
      for (final (name, q) in _queries) {
        g.add(MusicGroup(name, () => _searchApi(q)));
      }
    }
    s.groups = g;
  }

  Future<void> _extras() async {
    final shown = s;
    Future<void> add(Future<List<MusicGroup>> f, void Function(List<MusicGroup>) put) async {
      try {
        final v = await f;
        put(v);
        if (mounted) setState(() {});
      } catch (_) {
        // Thiếu album / thể loại thì trang vẫn dùng được.
      }
    }

    await Future.wait([
      add(PlatformApi.deezerAlbums(), (v) => shown.albums = v),
      add(PlatformApi.deezerPlaylists(), (v) => shown.lists = v),
      add(PlatformApi.deezerGenres(), (v) => shown.groups = [...shown.groups, ...v]),
    ]);
  }

  Future<List<Track>> _searchApi(String q) => switch (pf) {
        'ytmusic' => PlatformApi.youtubeSearch(q),
        'spotify' => PlatformApi.spotifySearch(q),
        'soundcloud' => PlatformApi.soundcloudSearch(q),
        _ => PlatformApi.deezerSearch(q),
      };

  /// Nạp một nhóm / album / danh sách và hiện danh sách bài. Kết quả của lần bấm cũ bị bỏ.
  Future<void> _show(MusicGroup g) async {
    final round = ++_round;
    setState(() {
      _busy = true;
      _err = '';
      s.title = g.title;
      s.tracks = [];
    });
    final shown = s;
    try {
      final t = await g.load();
      if (!mounted || round != _round) return;
      setState(() {
        shown.tracks = t;
        _busy = false;
        if (t.isEmpty) _err = 'Không có bài nào.';
      });
    } catch (e) {
      if (!mounted || round != _round) return;
      setState(() {
        _busy = false;
        _err = '$e'.replaceFirst('Exception: ', '');
      });
    }
  }

  Future<void> _search() async {
    final q = _q.text.trim();
    if (q.isEmpty) return;
    FocusManager.instance.primaryFocus?.unfocus();
    if (pf == 'spotify') {
      try {
        s.albums = await PlatformApi.spotifyAlbums(q);
      } catch (_) {}
      if (!mounted) return;
    }
    await _show(MusicGroup('Kết quả cho "$q"', () => _searchApi(q)));
  }

  Future<void> _fromLink([String? text]) async {
    if (text != null) _link.text = text;
    final u = _link.text.trim();
    if (u.isEmpty) return;
    FocusManager.instance.primaryFocus?.unfocus();
    await _show(MusicGroup('Từ link', () async => (await PlatformApi.fromLink(pf, u)).tracks));
  }

  Future<void> _paste() async {
    final d = await Clipboard.getData(Clipboard.kTextPlain);
    final t = d?.text?.trim() ?? '';
    if (!mounted) return;
    if (t.isEmpty) {
      showToast(context, 'Chưa sao chép link nào.');
      return;
    }
    await _fromLink(t);
  }

  // ---------------------------------------------------------------- khóa API

  ({List<(String, String)> fields, String help, String url}) get _keyInfo => switch (pf) {
        'ytmusic' => (
            fields: [(MusicKeys.ytKey, 'Khóa YouTube Data API v3')],
            help: 'Miễn phí: tạo dự án trong Google Cloud Console, bật "YouTube Data API v3", tạo API key. '
                'Có khóa thì tìm bài và xem nhạc thịnh hành được.',
            url: 'https://console.cloud.google.com/apis/library/youtube.googleapis.com',
          ),
        'spotify' => (
            fields: [(MusicKeys.spId, 'Client ID'), (MusicKeys.spSecret, 'Client Secret')],
            help: 'Tạo app tại developer.spotify.com. Spotify yêu cầu tài khoản chủ app đang có Premium.',
            url: 'https://developer.spotify.com/dashboard',
          ),
        _ => (
            fields: [(MusicKeys.scId, 'Client ID'), (MusicKeys.scSecret, 'Client Secret')],
            help: 'SoundCloud chỉ cấp khóa cho tài khoản đang có gói Artist Pro.',
            url: 'https://soundcloud.com/you/apps',
          ),
      };

  Future<void> _editKeys() async {
    final info = _keyInfo;
    final ctl = [for (final (k, _) in info.fields) TextEditingController(text: MusicKeys.get(k))];
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('Khóa ${src.name}'),
        content: SingleChildScrollView(
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Text(info.help, style: const TextStyle(fontSize: 13.5, height: 1.35)),
            for (var i = 0; i < ctl.length; i++)
              TextField(
                controller: ctl[i],
                obscureText: i > 0,
                autocorrect: false,
                enableSuggestions: false,
                decoration: InputDecoration(labelText: info.fields[i].$2),
              ),
          ]),
        ),
        actions: [
          TextButton(
              onPressed: () => launchUrl(Uri.parse(info.url), mode: LaunchMode.externalApplication),
              child: const Text('Trang lấy khóa')),
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Hủy')),
          TextButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Lưu')),
        ],
      ),
    );
    if (ok == true) {
      for (var i = 0; i < ctl.length; i++) {
        await MusicKeys.set(info.fields[i].$1, ctl[i].text);
      }
      if (!mounted) return;
      _cache.remove(pf);
      await _start();
    }
  }

  // ---------------------------------------------------------------- giao diện

  Widget _field(TextEditingController c, String hint, PhosphorDuotoneIconData icon, VoidCallback go, {Widget? extra}) {
    final cs = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.fromLTRB(14, 0, 14, 8),
      child: GlassBox(
        radius: 99,
        blur: 0,
        height: 46,
        padding: const EdgeInsets.symmetric(horizontal: 12),
        child: Row(children: [
          PhosphorIcon(icon, size: 21, color: cs.onSurface.withValues(alpha: 0.7)),
          const SizedBox(width: 8),
          Expanded(
            child: TextField(
              controller: c,
              maxLines: 1,
              textInputAction: TextInputAction.search,
              onSubmitted: (_) => go(),
              style: const TextStyle(fontSize: 14.5),
              decoration: InputDecoration(
                hintText: hint,
                hintMaxLines: 1,
                isDense: true,
                border: InputBorder.none,
                enabledBorder: InputBorder.none,
                focusedBorder: InputBorder.none,
                filled: false,
              ),
            ),
          ),
          if (extra != null) extra,
          IconButton(
            visualDensity: VisualDensity.compact,
            onPressed: go,
            icon: PhosphorIcon(PhosphorIconsDuotone.arrowRight, size: 22, color: cs.primary),
          ),
        ]),
      ),
    );
  }

  Widget _heading(String t, {Widget? trailing}) => Padding(
        padding: const EdgeInsets.fromLTRB(20, 10, 12, 6),
        child: Row(children: [
          Expanded(
            child: Text(t,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w900)),
          ),
          if (trailing != null) trailing,
        ]),
      );

  /// Một hàng thẻ vuông cuộn ngang (bìa + hai dòng chữ).
  Widget _cards(int count, Widget Function(int) cover, String Function(int) title,
      String Function(int) sub, void Function(int) onTap) {
    final cs = Theme.of(context).colorScheme;
    return SizedBox(
      height: 156,
      child: ListView.builder(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 14),
        itemExtent: 112,
        itemCount: count,
        itemBuilder: (_, i) => GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: () => onTap(i),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 6),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              cover(i),
              const SizedBox(height: 6),
              Text(title(i),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w800)),
              Text(sub(i),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: 11.5, color: cs.onSurface.withValues(alpha: 0.6))),
            ]),
          ),
        ),
      ),
    );
  }

  Widget _groupCards(List<MusicGroup> l) => _cards(
        l.length,
        (i) => TrackCover(
            Track(source: pf, sourceId: '', title: l[i].title, cover: l[i].cover),
            size: 100),
        (i) => l[i].title,
        (i) => l[i].sub,
        (i) => _show(l[i]),
      );

  Widget _chips() {
    final cs = Theme.of(context).colorScheme;
    return SizedBox(
      height: 36,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 14),
        itemCount: s.groups.length,
        separatorBuilder: (_, __) => const SizedBox(width: 8),
        itemBuilder: (_, i) {
          final g = s.groups[i];
          final on = s.title == g.title;
          return GestureDetector(
            onTap: () => _show(g),
            child: DecoratedBox(
              decoration: BoxDecoration(
                color: on ? src.color.withValues(alpha: 0.4) : cs.onSurface.withValues(alpha: 0.08),
                borderRadius: BorderRadius.circular(99),
              ),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 13),
                child: Center(
                  child: Text(g.title,
                      style: TextStyle(fontSize: 13, fontWeight: on ? FontWeight.w800 : FontWeight.w600)),
                ),
              ),
            ),
          );
        },
      ),
    );
  }

  String get _note => switch (pf) {
        'deezer' => 'Deezer: nghe thử 30 giây mỗi bài (nghe đủ bài cần app Deezer). Không cho tải.',
        'ytmusic' =>
          'Phát bằng trình phát chính thức của YouTube: phải để khung hình hiện, rời màn này thì tạm dừng. Không cho tải.',
        'spotify' =>
          'Phát bằng trình phát nhúng của Spotify: trên điện thoại thường chỉ nghe thử 30 giây. Không cho tải.',
        _ => 'Phát bằng trình phát chính thức của SoundCloud. Chỉ tải được bài nghệ sĩ bật cho tải (cần khóa).',
      };

  List<Widget> _top(MusicStore st) {
    final cs = Theme.of(context).colorScheme;
    final recent = st.recentOf(pf).take(20).toList();
    final mine = [for (final p in st.playlists) if (p.source == pf) p];
    final ready = MusicKeys.ready(pf);
    return [
      if (ready) _field(_q, 'Tìm trên ${src.name}', PhosphorIconsDuotone.magnifyingGlass, _search),
      _field(_link, 'Dán link ${src.name}', PhosphorIconsDuotone.link, () => _fromLink(),
          extra: IconButton(
            visualDensity: VisualDensity.compact,
            tooltip: 'Dán và mở',
            onPressed: _paste,
            icon: PhosphorIcon(PhosphorIconsDuotone.clipboardText, size: 21, color: cs.onSurface.withValues(alpha: 0.75)),
          )),
      Padding(
        padding: const EdgeInsets.fromLTRB(20, 0, 10, 4),
        child: Row(children: [
          Expanded(
            child: Text(_note,
                style: TextStyle(fontSize: 12, height: 1.3, color: cs.onSurface.withValues(alpha: 0.6))),
          ),
          if (pf != 'deezer')
            IconButton(
              tooltip: 'Khóa API',
              onPressed: _editKeys,
              icon: PhosphorIcon(PhosphorIconsDuotone.key, size: 22, color: ready ? cs.primary : cs.onSurface),
            ),
        ]),
      ),
      if (!ready)
        Padding(
          padding: const EdgeInsets.fromLTRB(14, 0, 14, 4),
          child: GlassBox(
            radius: 18,
            blur: 0,
            padding: const EdgeInsets.all(14),
            child: Text(
                'Chưa có khóa nên chưa tìm kiếm và duyệt được. Vẫn dán link ở trên để nghe.\n'
                'Muốn có tìm kiếm và các nhóm bài: bấm biểu tượng chìa khóa.',
                style: TextStyle(fontSize: 13.5, height: 1.4, color: cs.onSurface.withValues(alpha: 0.8))),
          ),
        ),
      if (s.groups.isNotEmpty) ...[const SizedBox(height: 4), _chips()],
      if (recent.isNotEmpty) ...[
        _heading('Nghe gần đây'),
        _cards(
          recent.length,
          (i) => TrackCover(recent[i], size: 100),
          (i) => recent[i].title,
          (i) => recent[i].line,
          (i) => MusicPlayer.instance.playQueue(recent, i),
        ),
      ],
      if (mine.isNotEmpty) ...[
        _heading('Playlist đã lưu'),
        _cards(
          mine.length,
          (i) {
            final l = st.tracksOf(mine[i]);
            return TrackCover(
                Track(source: pf, sourceId: '', title: '', cover: l.isEmpty ? '' : l.first.cover),
                size: 100);
          },
          (i) => mine[i].name,
          (i) => '${mine[i].keys.length} bài',
          (i) => widget.onOpen(mine[i]),
        ),
      ],
      if (s.lists.isNotEmpty) ...[_heading('Playlist nổi bật'), _groupCards(s.lists)],
      if (s.albums.isNotEmpty) ...[_heading('Album'), _groupCards(s.albums)],
      if (s.title.isNotEmpty)
        _heading(
          s.tracks.isEmpty ? s.title : '${s.title} · ${s.tracks.length} bài',
          trailing: s.tracks.isEmpty
              ? null
              : Row(mainAxisSize: MainAxisSize.min, children: [
                  IconButton(
                    tooltip: 'Phát tất cả',
                    onPressed: () => MusicPlayer.instance.playQueue(s.tracks, 0),
                    icon: PhosphorIcon(PhosphorIconsDuotone.playCircle, size: 30, color: cs.primary),
                  ),
                  IconButton(
                    tooltip: 'Lưu thành playlist',
                    onPressed: () {
                      final p = st.importPlaylist(source: pf, name: s.title, remote: '', list: s.tracks);
                      showToast(context, 'Đã lưu playlist "${p.name}".');
                    },
                    icon: const PhosphorIcon(PhosphorIconsDuotone.listChecks, size: 28),
                  ),
                ]),
        ),
      if (_busy)
        const Padding(
          padding: EdgeInsets.all(18),
          child: Center(child: SizedBox(width: 26, height: 26, child: CircularProgressIndicator(strokeWidth: 2.6))),
        ),
      if (_err.isNotEmpty)
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 4, 20, 8),
          child: Text(_err, style: const TextStyle(color: Colors.redAccent, fontSize: 14)),
        ),
    ];
  }

  /// Các bài bên trong album / danh sách đang chạy trong trình phát nhúng.
  Widget _inside() => ListenableBuilder(
        listenable: MusicPlayer.instance,
        builder: (context, _) {
          final p = MusicPlayer.instance;
          if (!p.embed || p.current?.source != pf || p.embedItems.length < 2) {
            return const SizedBox.shrink();
          }
          final cs = Theme.of(context).colorScheme;
          return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            _heading('Trong bộ đang phát'),
            for (var i = 0; i < p.embedItems.length; i++)
              if (p.embedItems[i].$1.isNotEmpty)
                ListTile(
                  dense: true,
                  selected: i == p.embedIndex,
                  leading: Text('${i + 1}', style: TextStyle(color: cs.onSurface.withValues(alpha: 0.6))),
                  title: Text(p.embedItems[i].$1, maxLines: 1, overflow: TextOverflow.ellipsis),
                  subtitle: p.embedItems[i].$2.isEmpty ? null : Text(p.embedItems[i].$2, maxLines: 1),
                  onTap: () => p.bridge?.skip(i),
                ),
          ]);
        },
      );

  @override
  Widget build(BuildContext context) {
    final st = MusicStore.instance;
    return ListenableBuilder(
      listenable: st,
      builder: (context, _) {
        final top = _top(st);
        final list = s.tracks;
        return CustomScrollView(
          key: PageStorageKey('platform-$pf'),
          slivers: [
            SliverList.list(children: top),
            // Danh sách bài dựng dần theo lúc cuộn để mượt cả khi có hàng trăm bài.
            SliverPadding(
              padding: const EdgeInsets.symmetric(horizontal: 8),
              sliver: SliverList.builder(
                itemCount: list.length,
                itemBuilder: (_, i) => TrackTile(
                  t: list[i],
                  showSave: true,
                  onTap: () => MusicPlayer.instance.playQueue(list, i),
                ),
              ),
            ),
            SliverToBoxAdapter(child: _inside()),
            SliverToBoxAdapter(child: SizedBox(height: widget.bottom)),
          ],
        );
      },
    );
  }
}
