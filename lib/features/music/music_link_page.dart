import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../core/toast.dart';
import '../../core/widgets/glass.dart';
import 'music_import.dart';
import 'music_models.dart';
import 'music_player.dart';
import 'music_store.dart';
import 'music_widgets.dart';
import 'music_yt.dart';

/// Mục của một nền tảng: dán link (bài, album, danh sách phát) hoặc tìm bài, lấy thẳng trong app, không mở web.
class LinkPage extends StatefulWidget {
  const LinkPage({super.key, required this.platform, required this.onOpen, required this.bottom});
  final String platform;
  final void Function(MusicPlaylist) onOpen;
  final double bottom;

  @override
  State<LinkPage> createState() => _LinkPageState();
}

class _LinkPageState extends State<LinkPage> {
  final TextEditingController _link = TextEditingController();
  final TextEditingController _q = TextEditingController();
  LinkResult? _res;
  List<Track> _found = [];
  bool _busy = false;
  String _err = '';

  MusicSrc get src => musicSrc(widget.platform);
  bool get _yt => widget.platform == 'ytmusic';

  @override
  void dispose() {
    _link.dispose();
    _q.dispose();
    super.dispose();
  }

  String get _hint => switch (widget.platform) {
        'ytmusic' => 'Dán link bài hát hoặc danh sách phát YouTube Music',
        'spotify' => 'Dán link bài, album hoặc danh sách phát Spotify',
        'soundcloud' => 'Dán link bài hoặc danh sách SoundCloud',
        _ => 'Dán link bài, album hoặc danh sách phát Deezer',
      };

  String get _note => switch (widget.platform) {
        'ytmusic' =>
          'Âm thanh lấy thẳng từ YouTube ngay trên máy, không qua web. Danh sách phát phải công khai hoặc không công khai (biết link).',
        'spotify' =>
          'Spotify chỉ cho lấy tên bài và ca sĩ (âm thanh của họ có khóa bản quyền). Khi phát, app tìm đúng bài đó trên YouTube để lấy tiếng.',
        'soundcloud' =>
          'Lấy tên bài và ca sĩ từ link công khai; khi phát app tìm bài tương ứng trên YouTube. Danh sách dài có thể chỉ đọc được một phần.',
        _ =>
          'Lấy tên bài và ca sĩ từ link công khai; khi phát app tìm bài tương ứng trên YouTube.',
      };

  Future<void> _paste() async {
    final d = await Clipboard.getData(Clipboard.kTextPlain);
    final t = d?.text?.trim() ?? '';
    if (t.isEmpty) {
      if (mounted) showToast(context, 'Chưa sao chép link nào.');
      return;
    }
    _link.text = t;
    await _fetch();
  }

  Future<void> _fetch() async {
    final u = _link.text.trim();
    if (u.isEmpty || _busy) return;
    FocusManager.instance.primaryFocus?.unfocus();
    final d = MusicImport.detect(u);
    if (d.isNotEmpty && d != widget.platform && !(d == 'youtube' && _yt)) {
      setState(() => _err = 'Link này là của ${musicSrc(d).name}, hãy dán vào mục ${musicSrc(d).name}.');
      return;
    }
    setState(() {
      _busy = true;
      _err = '';
      _res = null;
    });
    try {
      final r = await MusicImport.fetch(widget.platform, u);
      if (mounted) setState(() => _res = r);
    } catch (e) {
      if (mounted) setState(() => _err = '$e'.replaceFirst('Exception: ', ''));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _search() async {
    final q = _q.text.trim();
    if (q.isEmpty || _busy) return;
    FocusManager.instance.primaryFocus?.unfocus();
    setState(() {
      _busy = true;
      _err = '';
      _res = null;
    });
    try {
      final r = await MusicYt.search(q);
      if (!mounted) return;
      setState(() {
        _found = [
          for (final t in r)
            Track(
                source: 'ytmusic',
                sourceId: t.sourceId,
                title: t.title,
                artist: t.artist,
                durationMs: t.durationMs,
                cover: t.cover)
        ];
        _res = LinkResult('Kết quả cho "$q"', _found);
        if (r.isEmpty) _err = 'Không thấy kết quả.';
      });
    } catch (e) {
      if (mounted) setState(() => _err = 'Tìm lỗi: $e');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Widget _field(TextEditingController c, String hint, IconData icon, VoidCallback go, {Widget? extra}) {
    final cs = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.fromLTRB(14, 0, 14, 8),
      child: GlassBox(
        radius: 99,
        blur: 0,
        padding: const EdgeInsets.symmetric(horizontal: 12),
        height: 46,
        child: Row(
          children: [
            Icon(icon, size: 21, color: cs.onSurface.withValues(alpha: 0.7)),
            const SizedBox(width: 8),
            Expanded(
              child: TextField(
                controller: c,
                maxLines: 1,
                textInputAction: TextInputAction.go,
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
              icon: Icon(Icons.arrow_forward_rounded, size: 22, color: cs.primary),
            ),
          ],
        ),
      ),
    );
  }

  Widget _btn(IconData i, String t, VoidCallback f) {
    final cs = Theme.of(context).colorScheme;
    return Padding(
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
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final st = MusicStore.instance;
    final r = _res;
    return ListenableBuilder(
      listenable: st,
      builder: (context, _) {
        final saved = [for (final p in st.playlists) if (p.source == widget.platform) p];
        return ListView(
          padding: EdgeInsets.only(bottom: widget.bottom),
          children: [
            if (_yt)
              _field(_q, 'Tìm bài hát trên YouTube Music', Icons.search_rounded, _search),
            _field(
              _link,
              _hint,
              Icons.link_rounded,
              _fetch,
              extra: IconButton(
                visualDensity: VisualDensity.compact,
                tooltip: 'Dán và lấy',
                onPressed: _paste,
                icon: Icon(Icons.content_paste_rounded, size: 21, color: cs.onSurface.withValues(alpha: 0.75)),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 0, 20, 8),
              child: Text(_note,
                  style: TextStyle(fontSize: 12.5, height: 1.35, color: cs.onSurface.withValues(alpha: 0.6))),
            ),
            if (_busy)
              const Padding(
                padding: EdgeInsets.all(16),
                child: Center(child: SizedBox(width: 26, height: 26, child: CircularProgressIndicator(strokeWidth: 2.6))),
              ),
            if (_err.isNotEmpty)
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 4, 20, 8),
                child: Text(_err, style: const TextStyle(color: Colors.redAccent, fontSize: 14)),
              ),
            if (r != null && r.tracks.isNotEmpty) ...[
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 6, 20, 4),
                child: Text('${r.name} · ${r.tracks.length} bài',
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w900)),
              ),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 14),
                child: Wrap(children: [
                  _btn(Icons.play_arrow_rounded, 'Phát tất cả', () {
                    MusicPlayer.instance.shuffle = false;
                    MusicPlayer.instance.playQueue(r.tracks, 0);
                  }),
                  _btn(Icons.bookmark_add_rounded, 'Lưu thành danh sách', () {
                    final p = st.importPlaylist(
                        source: widget.platform, name: r.name, remote: _link.text.trim(), list: r.tracks);
                    showToast(context, 'Đã lưu "${p.name}" (${r.tracks.length} bài).');
                    setState(() => _res = null);
                  }),
                  _btn(Icons.library_add_rounded, 'Lưu bài vào thư viện', () {
                    final n = st.saveAll(r.tracks);
                    showToast(context, 'Đã lưu $n bài mới vào thư viện riêng.');
                  }),
                ]),
              ),
              for (var i = 0; i < r.tracks.length; i++)
                TrackTile(
                  key: ValueKey('${r.tracks[i].key}#$i'),
                  t: r.tracks[i],
                  showSave: true,
                  onTap: () => MusicPlayer.instance.playQueue(r.tracks, i),
                ),
            ] else if (saved.isNotEmpty) ...[
              const Padding(
                padding: EdgeInsets.fromLTRB(20, 8, 20, 4),
                child: Text('Đã lưu', style: TextStyle(fontSize: 15, fontWeight: FontWeight.w900)),
              ),
              for (final p in saved)
                ListTile(
                  dense: true,
                  leading: Icon(src.icon, color: src.color, size: 26),
                  title: Text(p.name, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 15)),
                  subtitle: Text('${p.keys.length} bài', style: const TextStyle(fontSize: 12.5)),
                  onTap: () => widget.onOpen(p),
                ),
            ],
          ],
        );
      },
    );
  }
}
