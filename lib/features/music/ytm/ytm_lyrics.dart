/// Lời bài hát của mục YouTube Music: ưu tiên lời chạy theo nhạc từ lrclib.net (kho lời miễn phí, app đã dùng
/// cho Karaoke), không có thì lấy lời YouTube Music hiện (đứng yên).
library;

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:phosphor_flutter/phosphor_flutter.dart';

import '../../../core/theme/lux.dart';
import '../../macro/youtube_kara/kara_lyrics.dart';
import '../../macro/youtube_kara/kara_models.dart';
import 'ytm_models.dart';
import 'ytm_player.dart';
import 'ytm_store.dart';

typedef _Words = ({List<LyricLine> timed, String plain, String from});

final Map<String, Future<_Words>> _cache = {};

Future<_Words> _find(SongItem s) async {
  final seconds = s.duration?.inSeconds ?? YtmPlayer.i.duration.inSeconds;
  final artist = s.artists.isEmpty ? '' : s.artists.first.name;
  LyricsCand? other;
  try {
    final list = await KaraLyrics.search('${KaraLyrics.clean(s.title)} $artist'.trim());
    other = KaraLyrics.best(list, seconds);
  } catch (_) {}
  // Lời chạy theo giờ chỉ dùng khi đúng độ dài bài, lệch là chữ chạy sai.
  if (other != null && other.hasSynced && (seconds <= 0 || (other.duration - seconds).abs() <= 6)) {
    final lines = KaraLyrics.parse(other.synced!);
    if (lines.isNotEmpty) return (timed: lines, plain: '', from: 'lrclib.net');
  }
  String? own;
  Object? failed;
  try {
    own = await YtmStore.i.client.lyrics(s.videoId);
  } catch (e) {
    failed = e;
  }
  if (own != null) return (timed: const <LyricLine>[], plain: own, from: 'YouTube Music');
  var plain = (other?.plain ?? '').trim();
  if (plain.isEmpty && other != null && other.hasSynced) {
    plain = KaraLyrics.parse(other.synced!).map((l) => l.text).join('\n');
  }
  if (plain.isNotEmpty) return (timed: const <LyricLine>[], plain: plain, from: 'lrclib.net');
  if (failed != null) throw failed;
  return (timed: const <LyricLine>[], plain: '', from: '');
}

Future<void> showYtmLyrics(BuildContext context, SongItem song) {
  return showModalBottomSheet<void>(
    context: context,
    useRootNavigator: true,
    isScrollControlled: true,
    useSafeArea: true,
    backgroundColor: Colors.transparent,
    builder: (_) => _Lyrics(song: song),
  );
}

class _Lyrics extends StatefulWidget {
  const _Lyrics({required this.song});
  final SongItem song;

  @override
  State<_Lyrics> createState() => _LyricsState();
}

class _LyricsState extends State<_Lyrics> {
  late Future<_Words> _words = _get();
  List<LyricLine> _timed = const [];
  List<GlobalKey> _keys = const [];
  int _at = -1;

  Future<_Words> _get() {
    final id = widget.song.videoId;
    return _cache[id] ??= _find(widget.song).catchError((Object e) {
      _cache.remove(id); // lần sau thử lại
      throw e;
    });
  }

  @override
  void initState() {
    super.initState();
    YtmPlayer.i.position.addListener(_follow);
  }

  @override
  void dispose() {
    YtmPlayer.i.position.removeListener(_follow);
    super.dispose();
  }

  /// Tô dòng đang hát và cuộn theo.
  void _follow() {
    if (_timed.isEmpty || YtmPlayer.i.current?.videoId != widget.song.videoId) return;
    final ms = YtmPlayer.i.position.value.inMilliseconds + 250;
    var at = -1;
    for (var i = 0; i < _timed.length && _timed[i].ms <= ms; i++) {
      at = i;
    }
    if (at == _at || !mounted) return;
    setState(() => _at = at);
    final ctx = at >= 0 ? _keys[at].currentContext : null;
    if (ctx != null) {
      unawaited(Scrollable.ensureVisible(ctx,
          alignment: 0.4, duration: const Duration(milliseconds: 320), curve: Curves.easeOutCubic));
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final soft = cs.onSurface.withValues(alpha: 0.55);
    return Container(
      height: MediaQuery.sizeOf(context).height * 0.84,
      decoration: BoxDecoration(
        color: theme.scaffoldBackgroundColor.withValues(alpha: 1),
        borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
        border: Border.all(color: Lux.thread.withValues(alpha: 0.5)),
      ),
      child: Column(children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 10, 12, 4),
          child: Row(children: [
            Expanded(
              child: Text('Lời · ${widget.song.title}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontSize: 15.5, fontWeight: FontWeight.w900)),
            ),
            IconButton(
              tooltip: 'Đóng lời bài hát',
              onPressed: () => Navigator.pop(context),
              icon: const PhosphorIcon(PhosphorIconsDuotone.x, size: 20),
            ),
          ]),
        ),
        Expanded(
          child: FutureBuilder<_Words>(
            future: _words,
            builder: (context, snap) {
              if (snap.connectionState != ConnectionState.done) {
                return const Center(child: CircularProgressIndicator(strokeWidth: 3));
              }
              final w = snap.data;
              if (w == null) {
                return Center(
                  child: Column(mainAxisSize: MainAxisSize.min, children: [
                    Text('Không tải được lời bài hát.', style: TextStyle(color: soft)),
                    TextButton(onPressed: () => setState(() => _words = _get()), child: const Text('Thử lại')),
                  ]),
                );
              }
              if (w.timed.isEmpty && w.plain.isEmpty) {
                return Center(child: Text('Chưa có lời cho bài này.', style: TextStyle(color: soft)));
              }
              if (!identical(_timed, w.timed) && w.timed.isNotEmpty) {
                _timed = w.timed;
                _keys = [for (final _ in w.timed) GlobalKey()];
                _at = -1;
                WidgetsBinding.instance.addPostFrameCallback((_) => _follow());
              }
              final from = Padding(
                padding: const EdgeInsets.only(top: 18),
                child: Text('Nguồn lời: ${w.from}', style: TextStyle(fontSize: 12, color: soft)),
              );
              return SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(22, 8, 22, 40),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    if (w.timed.isEmpty)
                      Text(w.plain, style: const TextStyle(fontSize: 17, height: 1.65, fontWeight: FontWeight.w600))
                    else
                      for (var i = 0; i < w.timed.length; i++)
                        InkWell(
                          key: _keys[i],
                          onTap: () => unawaited(YtmPlayer.i.seek(Duration(milliseconds: w.timed[i].ms))),
                          child: Padding(
                            padding: const EdgeInsets.symmetric(vertical: 8),
                            child: Text(w.timed[i].text,
                                style: TextStyle(
                                    fontSize: i == _at ? 21 : 17,
                                    height: 1.3,
                                    fontWeight: i == _at ? FontWeight.w900 : FontWeight.w600,
                                    color: i == _at ? Lux.accentText(Lux.isDark(context)) : soft)),
                          ),
                        ),
                    from,
                  ],
                ),
              );
            },
          ),
        ),
      ]),
    );
  }
}
