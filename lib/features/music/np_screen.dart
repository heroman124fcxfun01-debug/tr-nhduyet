import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:video_player/video_player.dart';

import '../../core/app_settings.dart';
import '../../core/toast.dart';
import '../../core/widgets/cat_route.dart';
import '../../core/widgets/glass.dart';
import '../../core/widgets/neo_controls.dart';
import 'music_models.dart';
import 'music_player.dart';
import 'music_store.dart';
import 'music_widgets.dart';
import 'music_yt.dart';

/// Mục YouTube kiểu NewPipe: tự tìm, tự lấy luồng video / âm thanh ngay trên máy
/// (youtube_explode_dart, thuần Dart), không trang web YouTube, không đăng nhập Google, không máy chủ trung gian.
class NpYouTube extends StatefulWidget {
  const NpYouTube({super.key, required this.bottomPad});
  final double bottomPad;

  /// Có đang mở trang xem hoặc danh sách con không (để nút Back của máy lùi đúng).
  static bool handleBack() => false;

  @override
  State<NpYouTube> createState() => _NpYouTubeState();
}

class _NpYouTubeState extends State<NpYouTube> {
  final TextEditingController _q = TextEditingController();
  final ScrollController _sc = ScrollController();
  List<NpHit> _hits = [];
  dynamic _page;
  bool _busy = false;
  bool _more = false;
  bool _end = false;
  String _err = '';
  String _last = '';
  List<String> _recent = [];

  /// true = bấm vào video thì xem hình + tiếng; false = chỉ nghe.
  static bool _wantVideo = true;

  @override
  void initState() {
    super.initState();
    _sc.addListener(_onScroll);
    _load();
  }

  @override
  void dispose() {
    _q.dispose();
    _sc.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    final p = await SharedPreferences.getInstance();
    _recent = p.getStringList('np_recent') ?? [];
    _wantVideo = p.getBool('np_video') ?? true;
    if (mounted) setState(() {});
  }

  Future<void> _remember(String q) async {
    _recent
      ..remove(q)
      ..insert(0, q);
    if (_recent.length > 12) _recent = _recent.sublist(0, 12);
    final p = await SharedPreferences.getInstance();
    await p.setStringList('np_recent', _recent);
  }

  Future<void> _search([String? text]) async {
    final q = (text ?? _q.text).trim();
    if (q.isEmpty) return;
    if (text != null) _q.text = text;
    FocusManager.instance.primaryFocus?.unfocus();
    setState(() {
      _busy = true;
      _err = '';
      _end = false;
      _last = q;
    });
    unawaited(_remember(q));
    try {
      final r = await MusicYt.searchContent(q).timeout(const Duration(seconds: 30),
          onTimeout: () => throw 'Quá 30 giây ở bước "Đang tìm trên YouTube".');
      if (!mounted) return;
      setState(() {
        _hits = r.items;
        _page = r.page;
        if (r.items.isEmpty) _err = 'Không thấy kết quả.';
      });
      if (_sc.hasClients) _sc.jumpTo(0);
    } catch (e) {
      if (mounted) setState(() => _err = 'Tìm lỗi: $e');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  void _onScroll() {
    if (_sc.position.pixels > _sc.position.maxScrollExtent - 500) _loadMore();
  }

  Future<void> _loadMore() async {
    if (_more || _end || _busy || _page == null) return;
    setState(() => _more = true);
    try {
      final n = await MusicYt.nextPage(_page);
      if (!mounted) return;
      if (n == null || n.items.isEmpty) {
        _end = true;
      } else {
        _hits = [..._hits, ...n.items];
        _page = n.page;
      }
    } finally {
      if (mounted) setState(() => _more = false);
    }
  }

  List<Track> get _videoTracks => [for (final h in _hits) if (h.track != null) h.track!];

  Future<void> _open(NpHit h) async {
    if (h.plId != null) {
      Navigator.of(context).push(lumiaRoute<void>((_) => NpListPage(plId: h.plId!, title: h.title)));
      return;
    }
    final list = _videoTracks;
    final at = list.indexWhere((t) => t.key == h.track!.key);
    final p = MusicPlayer.instance;
    // Bấm đúng bài đang phát thì chỉ mở lại trang xem.
    if (p.current?.key != h.track!.key) {
      unawaited(p.playQueue(list, at < 0 ? 0 : at, video: _wantVideo));
    }
    _openWatch();
  }

  void _openWatch() {
    Navigator.of(context).push(lumiaRoute<void>((_) => const NpWatch()));
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return SafeArea(
      bottom: false,
      child: Stack(
        children: [
          Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(18, 6, 8, 2),
                child: Row(
                  children: [
                    Icon(Icons.smart_display_rounded, color: const Color(0xFFFF2D2D), size: 30),
                    const SizedBox(width: 8),
                    Text('YouTube',
                        style: TextStyle(fontSize: 26, fontWeight: FontWeight.w900, color: cs.onSurface)),
                    const Spacer(),
                    IconButton(
                      tooltip: 'Nghe / Xem khi bấm vào video',
                      onPressed: () async {
                        setState(() => _wantVideo = !_wantVideo);
                        final p = await SharedPreferences.getInstance();
                        await p.setBool('np_video', _wantVideo);
                        if (mounted) {
                          showToast(context,
                              _wantVideo ? 'Bấm vào video sẽ xem hình + tiếng.' : 'Bấm vào video sẽ chỉ nghe tiếng.');
                        }
                      },
                      icon: Icon(_wantVideo ? Icons.videocam_rounded : Icons.headphones_rounded,
                          size: 28, color: cs.primary),
                    ),
                    IconButton(
                      tooltip: 'Dùng trang web YouTube',
                      onPressed: () => AppSettings.instance.update(() => AppSettings.instance.ytNative = false),
                      icon: Icon(Icons.public_rounded, size: 26, color: cs.onSurface.withValues(alpha: 0.7)),
                    ),
                  ],
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(14, 4, 14, 8),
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
                            hintText: 'Tìm video, bài hát, danh sách phát',
                            border: InputBorder.none,
                            enabledBorder: InputBorder.none,
                            focusedBorder: InputBorder.none,
                            filled: false,
                          ),
                        ),
                      ),
                      if (_busy)
                        const SizedBox(width: 22, height: 22, child: CircularProgressIndicator(strokeWidth: 2.5))
                      else
                        IconButton(
                          onPressed: _search,
                          icon: Icon(Icons.arrow_forward_rounded, color: cs.primary, size: 26),
                        ),
                    ],
                  ),
                ),
              ),
              Expanded(child: _body()),
            ],
          ),
          Positioned(
            left: 12,
            right: 12,
            bottom: widget.bottomPad - 6,
            child: MiniPlayer(onTap: _openWatch),
          ),
        ],
      ),
    );
  }

  Widget _body() {
    final cs = Theme.of(context).colorScheme;
    final mini = MusicPlayer.instance.current != null;
    final bottom = widget.bottomPad + (mini ? 90 : 10);
    if (_hits.isEmpty) {
      return ListView(
        padding: EdgeInsets.fromLTRB(18, 8, 18, bottom),
        children: [
          if (_err.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(bottom: 14),
              child: Text(_err, style: const TextStyle(color: Colors.redAccent, fontSize: 15.5)),
            ),
          if (_recent.isNotEmpty) ...[
            Row(
              children: [
                const Text('Tìm gần đây', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800)),
                const Spacer(),
                TextButton(
                  onPressed: () async {
                    setState(() => _recent = []);
                    final p = await SharedPreferences.getInstance();
                    await p.remove('np_recent');
                  },
                  child: const Text('Xóa'),
                ),
              ],
            ),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final r in _recent)
                  GestureDetector(
                    onTap: () => _search(r),
                    child: GlassBox(
                      radius: 99,
                      blur: 0,
                      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
                      child: Row(mainAxisSize: MainAxisSize.min, children: [
                        Icon(Icons.history_rounded, size: 19, color: cs.onSurface.withValues(alpha: 0.7)),
                        const SizedBox(width: 6),
                        Text(r, style: const TextStyle(fontSize: 15)),
                      ]),
                    ),
                  ),
              ],
            ),
          ] else if (_err.isEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 40),
              child: Text(
                'Gõ để tìm. App tự lấy luồng video và âm thanh của YouTube ngay trên điện thoại, không đăng nhập, không qua máy chủ trung gian. Nghe nền được, tắt màn hình vẫn phát.',
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 15.5, height: 1.45, color: cs.onSurface.withValues(alpha: 0.7)),
              ),
            ),
        ],
      );
    }
    return ListView.builder(
      controller: _sc,
      padding: EdgeInsets.fromLTRB(10, 0, 10, bottom),
      itemCount: _hits.length + 1,
      itemBuilder: (_, i) {
        if (i == _hits.length) {
          return Padding(
            padding: const EdgeInsets.all(16),
            child: Center(
              child: _more
                  ? const SizedBox(width: 24, height: 24, child: CircularProgressIndicator(strokeWidth: 2.5))
                  : Text(_end ? 'Hết kết quả cho "$_last"' : '',
                      style: TextStyle(color: cs.onSurface.withValues(alpha: 0.5))),
            ),
          );
        }
        return NpHitTile(h: _hits[i], onTap: () => _open(_hits[i]));
      },
    );
  }
}

/// Một kết quả tìm kiếm: ảnh 16:9 có thời lượng, tên, kênh.
class NpHitTile extends StatelessWidget {
  const NpHitTile({super.key, required this.h, required this.onTap});
  final NpHit h;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final pl = h.plId != null;
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(14),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 6, horizontal: 4),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            ClipRRect(
              borderRadius: BorderRadius.circular(10),
              child: SizedBox(
                width: 156,
                height: 88,
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    if (h.cover.isNotEmpty)
                      Image.network(h.cover,
                          fit: BoxFit.cover,
                          cacheWidth: 720,
                          gaplessPlayback: true,
                          errorBuilder: (_, __, ___) => const ColoredBox(color: Colors.black26))
                    else
                      ColoredBox(
                          color: cs.primary.withValues(alpha: 0.2),
                          child: Icon(Icons.queue_music_rounded, size: 38, color: cs.primary)),
                    if (h.dur.isNotEmpty)
                      Positioned(
                        right: 5,
                        bottom: 5,
                        child: Container(
                          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                          decoration: BoxDecoration(
                              color: Colors.black.withValues(alpha: 0.75), borderRadius: BorderRadius.circular(6)),
                          child: Text(h.dur,
                              style: const TextStyle(
                                  color: Colors.white, fontSize: 12.5, fontWeight: FontWeight.w700)),
                        ),
                      ),
                  ],
                ),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(h.title,
                      maxLines: 3,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontSize: 15.5, fontWeight: FontWeight.w700, height: 1.25)),
                  const SizedBox(height: 4),
                  Text(h.sub,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(fontSize: 13.5, color: cs.onSurface.withValues(alpha: 0.65))),
                ],
              ),
            ),
            if (!pl && h.track != null)
              IconButton(
                onPressed: () => trackMenu(context, h.track!),
                icon: Icon(Icons.more_vert_rounded, size: 26, color: cs.onSurface),
              ),
          ],
        ),
      ),
    );
  }
}

/// Danh sách phát YouTube mở từ kết quả tìm kiếm.
class NpListPage extends StatefulWidget {
  const NpListPage({super.key, required this.plId, required this.title});
  final String plId;
  final String title;

  @override
  State<NpListPage> createState() => _NpListPageState();
}

class _NpListPageState extends State<NpListPage> {
  List<Track>? _tracks;
  String _err = '';

  @override
  void initState() {
    super.initState();
    MusicYt.playlist(widget.plId)
        .timeout(const Duration(seconds: 30),
            onTimeout: () => throw 'Quá 30 giây ở bước "Đang đọc danh sách phát".')
        .then((r) {
      if (mounted) setState(() => _tracks = r.tracks);
    }).catchError((Object e) {
      if (mounted) setState(() => _err = 'Không đọc được danh sách: $e');
    });
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final list = _tracks;
    return Scaffold(
      appBar: AppBar(title: Text(widget.title, maxLines: 1, overflow: TextOverflow.ellipsis)),
      body: _err.isNotEmpty
          ? Center(child: Padding(padding: const EdgeInsets.all(24), child: Text(_err)))
          : list == null
              ? const Center(child: CircularProgressIndicator())
              : Column(
                  children: [
                    Padding(
                      padding: const EdgeInsets.fromLTRB(14, 6, 14, 6),
                      child: Row(children: [
                        FilledButton.icon(
                          onPressed: list.isEmpty
                              ? null
                              : () {
                                  MusicPlayer.instance.playQueue(list, 0, video: NpWatch.wantVideo);
                                  Navigator.of(context).push(lumiaRoute<void>((_) => const NpWatch()));
                                },
                          icon: const Icon(Icons.play_arrow_rounded),
                          label: const Text('Phát tất cả'),
                        ),
                        const SizedBox(width: 10),
                        OutlinedButton.icon(
                          onPressed: list.isEmpty
                              ? null
                              : () {
                                  final n = MusicStore.instance.saveAll(list);
                                  showToast(context, 'Đã lưu $n bài mới vào thư viện riêng.');
                                },
                          icon: const Icon(Icons.bookmark_add_rounded),
                          label: const Text('Lưu tất cả'),
                        ),
                      ]),
                    ),
                    Expanded(
                      child: ListView.builder(
                        itemCount: list.length,
                        itemBuilder: (_, i) => NpHitTile(
                          h: NpHit(
                            track: list[i],
                            title: list[i].title,
                            sub: list[i].artist,
                            cover: list[i].cover,
                            dur: MusicYt.durText(list[i].durationMs),
                          ),
                          onTap: () {
                            MusicPlayer.instance.playQueue(list, i, video: NpWatch.wantVideo);
                            Navigator.of(context).push(lumiaRoute<void>((_) => const NpWatch()));
                          },
                        ),
                      ),
                    ),
                  ],
                ),
      backgroundColor: cs.surface,
    );
  }
}

/// Trang xem / nghe: khung video (hoặc ảnh bìa khi chỉ nghe), nút chuyển Nghe / Xem, chất lượng, lưu, tải, hàng đợi.
class NpWatch extends StatefulWidget {
  const NpWatch({super.key});

  /// Lấy cùng lựa chọn Nghe / Xem mà màn tìm kiếm đang dùng.
  static bool get wantVideo => _NpYouTubeState._wantVideo;

  @override
  State<NpWatch> createState() => _NpWatchState();
}

class _NpWatchState extends State<NpWatch> {
  bool _full = false;
  bool _ctl = true;
  Timer? _hide;
  double? _drag;

  @override
  void initState() {
    super.initState();
    _autoHide();
  }

  @override
  void dispose() {
    _hide?.cancel();
    if (_full) {
      SystemChrome.setPreferredOrientations([DeviceOrientation.portraitUp]);
      SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
    }
    super.dispose();
  }

  void _autoHide() {
    _hide?.cancel();
    _hide = Timer(const Duration(seconds: 4), () {
      if (mounted && MusicPlayer.instance.playing) setState(() => _ctl = false);
    });
  }

  void _tapVideo() {
    setState(() => _ctl = !_ctl);
    if (_ctl) _autoHide();
  }

  Future<void> _setFull(bool on) async {
    _full = on;
    await SystemChrome.setPreferredOrientations(
        on ? [DeviceOrientation.landscapeLeft, DeviceOrientation.landscapeRight] : [DeviceOrientation.portraitUp]);
    await SystemChrome.setEnabledSystemUIMode(on ? SystemUiMode.immersiveSticky : SystemUiMode.edgeToEdge);
    if (mounted) setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final p = MusicPlayer.instance;
    return PopScope(
      canPop: !_full,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop && _full) _setFull(false);
      },
      child: ListenableBuilder(
        listenable: p,
        builder: (context, _) {
          final t = p.current;
          if (t == null) {
            return const Scaffold(body: Center(child: Text('Chưa phát gì.')));
          }
          if (_full) {
            return Scaffold(backgroundColor: Colors.black, body: _player(p, t, full: true));
          }
          return Scaffold(
            appBar: AppBar(
              title: const Text('Đang phát'),
              leading: IconButton(
                icon: const Icon(Icons.keyboard_arrow_down_rounded, size: 32),
                onPressed: () => Navigator.of(context).pop(),
              ),
            ),
            body: ListView(
              padding: EdgeInsets.zero,
              children: [
                AspectRatio(aspectRatio: 16 / 9, child: _player(p, t, full: false)),
                _info(p, t),
              ],
            ),
          );
        },
      ),
    );
  }

  Widget _player(MusicPlayer p, Track t, {required bool full}) {
    final cs = Theme.of(context).colorScheme;
    final c = p.videoCtl;
    final showVideo = p.hasVideo && c != null;
    final total = p.duration.inMilliseconds.toDouble();
    final pos = (_drag ?? p.position.inMilliseconds.toDouble()).clamp(0.0, total <= 0 ? 1.0 : total);
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: _tapVideo,
      child: Container(
        color: Colors.black,
        child: Stack(
          fit: StackFit.expand,
          children: [
            if (showVideo)
              Center(
                child: AspectRatio(
                  aspectRatio: c.value.aspectRatio <= 0 ? 16 / 9 : c.value.aspectRatio,
                  child: VideoPlayer(c),
                ),
              )
            else
              Stack(
                fit: StackFit.expand,
                children: [
                  if (t.cover.isNotEmpty)
                    Image.network(t.cover, fit: BoxFit.cover, cacheWidth: 720, errorBuilder: (_, __, ___) => const SizedBox()),
                  Container(color: Colors.black.withValues(alpha: 0.45)),
                  Center(
                    child: Icon(Icons.headphones_rounded, size: 52, color: Colors.white.withValues(alpha: 0.85)),
                  ),
                ],
              ),
            if (p.loading)
              Container(
                color: Colors.black54,
                alignment: Alignment.center,
                padding: const EdgeInsets.all(20),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const CircularProgressIndicator(color: Colors.white),
                    const SizedBox(height: 14),
                    Text(p.step.isEmpty ? 'Đang chuẩn bị…' : p.step,
                        textAlign: TextAlign.center,
                        style: const TextStyle(color: Colors.white, fontSize: 15, fontWeight: FontWeight.w600)),
                  ],
                ),
              ),
            if (!p.loading && p.error.isNotEmpty)
              Container(
                color: Colors.black87,
                alignment: Alignment.center,
                padding: const EdgeInsets.all(20),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(p.error,
                        textAlign: TextAlign.center,
                        style: const TextStyle(color: Colors.redAccent, fontSize: 15, fontWeight: FontWeight.w600)),
                    const SizedBox(height: 12),
                    FilledButton(onPressed: p.toggle, child: const Text('Thử lại')),
                  ],
                ),
              ),
            if (_ctl && !p.loading && p.error.isEmpty)
              Positioned.fill(
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      colors: [Colors.black.withValues(alpha: 0.35), Colors.transparent, Colors.black.withValues(alpha: 0.6)],
                    ),
                  ),
                  child: Stack(
                    children: [
                      Center(
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            IconButton(
                                onPressed: p.prev,
                                icon: const Icon(Icons.skip_previous_rounded, size: 40, color: Colors.white)),
                            const SizedBox(width: 12),
                            IconButton(
                              onPressed: () {
                                p.toggle();
                                _autoHide();
                              },
                              icon: Icon(
                                  p.playing ? Icons.pause_circle_filled_rounded : Icons.play_circle_fill_rounded,
                                  size: 64,
                                  color: Colors.white),
                            ),
                            const SizedBox(width: 12),
                            IconButton(
                                onPressed: p.next,
                                icon: const Icon(Icons.skip_next_rounded, size: 40, color: Colors.white)),
                          ],
                        ),
                      ),
                      Positioned(
                        left: 4,
                        right: 4,
                        bottom: 0,
                        child: Row(
                          children: [
                            const SizedBox(width: 8),
                            Text(fmtDur(Duration(milliseconds: pos.round())),
                                style: const TextStyle(color: Colors.white, fontSize: 13)),
                            Expanded(
                              child: Slider(
                                value: pos,
                                max: total <= 0 ? 1.0 : total,
                                onChanged: total <= 0 ? null : (v) => setState(() => _drag = v),
                                onChangeEnd: (v) {
                                  p.seek(Duration(milliseconds: v.round()));
                                  setState(() => _drag = null);
                                  _autoHide();
                                },
                              ),
                            ),
                            Text(fmtDur(p.duration), style: const TextStyle(color: Colors.white, fontSize: 13)),
                            IconButton(
                              onPressed: () => _setFull(!_full),
                              icon: Icon(_full ? Icons.fullscreen_exit_rounded : Icons.fullscreen_rounded,
                                  size: 30, color: Colors.white),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            if (p.note.isNotEmpty && !p.loading)
              Positioned(
                left: 8,
                right: 8,
                top: 6,
                child: Container(
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(color: Colors.black87, borderRadius: BorderRadius.circular(10)),
                  child: Text(p.note, style: TextStyle(color: cs.tertiary, fontSize: 13)),
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _info(MusicPlayer p, Track t) {
    final cs = Theme.of(context).colorScheme;
    final st = MusicStore.instance;
    Widget seg(String label, IconData i, bool on, VoidCallback f) => Expanded(
          child: GestureDetector(
            onTap: f,
            child: GlassBox(
              radius: 99,
              blur: 0,
              tint: on ? cs.primary.withValues(alpha: 0.5) : null,
              padding: const EdgeInsets.symmetric(vertical: 11),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(i, size: 22, color: cs.onSurface),
                  const SizedBox(width: 6),
                  Text(label, style: TextStyle(fontSize: 15.5, fontWeight: on ? FontWeight.w900 : FontWeight.w600)),
                ],
              ),
            ),
          ),
        );
    final upNext = <int>[for (var i = p.index + 1; i < p.queue.length && i < p.index + 25; i++) i];
    return Padding(
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(t.title, style: const TextStyle(fontSize: 18.5, fontWeight: FontWeight.w800, height: 1.25)),
          const SizedBox(height: 4),
          Text(t.artist, style: TextStyle(fontSize: 14.5, color: cs.onSurface.withValues(alpha: 0.65))),
          if (p.loading && p.step.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 6),
              child: Text(p.step, style: TextStyle(fontSize: 13.5, color: cs.primary)),
            ),
          const SizedBox(height: 12),
          Row(children: [
            seg('Nghe', Icons.headphones_rounded, !p.video, () => p.setVideo(false)),
            const SizedBox(width: 10),
            seg('Xem', Icons.videocam_rounded, p.video, () => p.setVideo(true)),
          ]),
          const SizedBox(height: 10),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceAround,
            children: [
              SaveButton(t),
              IconButton(
                tooltip: 'Tải về',
                onPressed: () => _downloadMenu(p, t),
                icon: Icon(Icons.download_rounded, size: 27, color: cs.onSurface),
              ),
              IconButton(
                tooltip: 'Thêm vào danh sách phát',
                onPressed: () => pickPlaylist(context, t),
                icon: Icon(Icons.playlist_add_rounded, size: 28, color: cs.onSurface),
              ),
              if (p.video && p.muxList.length > 1)
                TextButton.icon(
                  onPressed: () => showNeoMenu(context, [
                    for (var i = 0; i < p.muxList.length; i++)
                      NeoMenuItem(p.muxList[i].label, Icons.high_quality_rounded, () => p.setQuality(i),
                          color: i == p.qIdx ? cs.primary : null, tintText: i == p.qIdx),
                  ]),
                  icon: const Icon(Icons.high_quality_rounded, size: 22),
                  label: Text(p.qIdx >= 0 && p.qIdx < p.muxList.length ? p.muxList[p.qIdx].label : 'Chất lượng',
                      style: const TextStyle(fontSize: 14.5)),
                ),
              IconButton(
                tooltip: 'Toàn màn hình',
                onPressed: () => _setFull(true),
                icon: Icon(Icons.fullscreen_rounded, size: 30, color: cs.onSurface),
              ),
            ],
          ),
          ListenableBuilder(
            listenable: st,
            builder: (context, _) {
              final vd = st.downloads['v:${t.key}'];
              if (vd == null) return const SizedBox.shrink();
              return Padding(
                padding: const EdgeInsets.only(top: 4, bottom: 6),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                        'Đang tải video: ${vd.fraction == null ? '…' : '${(vd.fraction! * 100).round()}%'}',
                        style: const TextStyle(fontSize: 13.5)),
                    const SizedBox(height: 4),
                    LinearProgressIndicator(value: vd.fraction),
                  ],
                ),
              );
            },
          ),
          const SizedBox(height: 4),
          Text(
              'Phát nền: thoát ra hoặc tắt màn hình vẫn nghe tiếp, điều khiển ở thông báo. Link luồng chỉ lấy lúc bấm phát, không lưu.',
              style: TextStyle(fontSize: 12.5, color: cs.onSurface.withValues(alpha: 0.55), height: 1.35)),
          if (upNext.isNotEmpty) ...[
            const SizedBox(height: 16),
            const Text('Tiếp theo', style: TextStyle(fontSize: 16.5, fontWeight: FontWeight.w800)),
            const SizedBox(height: 6),
            for (final i in upNext)
              NpHitTile(
                h: NpHit(
                  track: p.queue[i],
                  title: p.queue[i].title,
                  sub: p.queue[i].artist,
                  cover: p.queue[i].cover,
                  dur: MusicYt.durText(p.queue[i].durationMs),
                ),
                onTap: () => p.jump(i),
              ),
          ],
        ],
      ),
    );
  }

  void _downloadMenu(MusicPlayer p, Track t) {
    final st = MusicStore.instance;
    final items = <NeoMenuItem>[
      if (t.canDownload)
        NeoMenuItem('Tải âm thanh (m4a)', Icons.music_note_rounded, () async {
          showToast(context, 'Đang tải âm thanh…');
          final e = await st.download(t);
          if (e != null && mounted) showToast(context, 'Không tải được: $e');
        }),
      for (final o in p.muxList.where((x) => x.downloadable))
        NeoMenuItem('Tải video ${o.label} (có tiếng)', Icons.movie_rounded, () async {
          showToast(context, 'Đang tải video ${o.label}…');
          final e = await st.downloadVideo(t, o);
          if (e != null && mounted) showToast(context, 'Không tải được: $e');
        }),
      if (!p.muxList.any((x) => x.downloadable))
        NeoMenuItem('Video này phát kiểu HLS nên chưa tải được video (bản thử)', Icons.info_outline_rounded, () {}),
    ];
    showNeoMenu(context, items);
  }
}
