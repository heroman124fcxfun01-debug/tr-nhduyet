import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:phosphor_flutter/phosphor_flutter.dart';

import '../../../core/theme/lux.dart';
import 'yt_account.dart';
import 'yt_native_player.dart';

/// Mở trình xem Shorts dọc tại mục [start] của [list]; gần hết thì lấy tiếp dãy YouTube phát sau đó.
/// [list] rỗng thì mở như mục Shorts của YouTube.
void openShorts(BuildContext context, List<YtVideo> list, {int start = 0}) {
  Navigator.of(context, rootNavigator: true).push(
    MaterialPageRoute<void>(builder: (_) => YtShortsPage(items: list, start: start)),
  );
}

class YtShortsPage extends StatefulWidget {
  const YtShortsPage({super.key, required this.items, this.start = 0});
  final List<YtVideo> items;
  final int start;

  @override
  State<YtShortsPage> createState() => _YtShortsPageState();
}

class _YtShortsPageState extends State<YtShortsPage> with WidgetsBindingObserver {
  final NativeYt yt = NativeYt.i;
  late final List<YtVideo> _items = [...widget.items];
  late final int _first = widget.items.isEmpty ? 0 : widget.start.clamp(0, widget.items.length - 1);
  late final PageController _pages = PageController(initialPage: _first);
  String _token = '';
  String _error = '';
  bool _loading = false;
  bool _wasPlaying = false;
  int _at = 0;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    yt.fullOpen = true; // giữ sáng màn hình khi đang phát
    if (_items.isEmpty) {
      unawaited(_more());
    } else {
      _show(_first);
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _pages.dispose();
    yt.fullOpen = false;
    // Ra khỏi Shorts thì tắt hẳn (đợi dựng xong khung hình rồi mới báo cho màn bên dưới).
    scheduleMicrotask(yt.close);
    super.dispose();
  }

  // Shorts không nghe nền: rời app thì dừng, quay lại thì phát tiếp.
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.paused) {
      _wasPlaying = yt.playing;
      unawaited(yt.pause());
    } else if (state == AppLifecycleState.resumed && _wasPlaying) {
      _wasPlaying = false;
      unawaited(yt.play());
    }
  }

  bool get _nearEnd => _at >= _items.length - 3;

  void _show(int i) {
    _at = i;
    unawaited(yt.openShort(_items[i]));
    if (i + 1 < _items.length) yt.prefetch(_items[i + 1]);
    if (_nearEnd) unawaited(_more());
  }

  Future<void> _more() async {
    if (_loading) return;
    _loading = true;
    if (_error.isNotEmpty) setState(() => _error = '');
    final wasEmpty = _items.isEmpty;
    var added = 0;
    try {
      final seed = wasEmpty ? '' : YtAccount.videoId(_items.last.url);
      final page = await YtAccount.i.reel(seed: seed, token: _token);
      if (!mounted) return;
      final seen = {for (final v in _items) v.url};
      final fresh = [for (final v in page.shorts) if (seen.add(v.url)) v];
      added = fresh.length;
      // Đoạn không có gì mới thì lần sau xin dãy khác từ video cuối.
      _token = added > 0 ? page.next : '';
      setState(() => _items.addAll(fresh));
      if (_items.isEmpty) setState(() => _error = 'Chưa lấy được Shorts.');
    } catch (e) {
      if (mounted && _items.isEmpty) setState(() => _error = YtAccount.friendly(e));
    } finally {
      _loading = false;
    }
    if (!mounted || _items.isEmpty) return;
    if (wasEmpty) {
      _show(0); // đoạn đầu ngắn quá thì _show tự lấy thêm
    } else if (added > 0 && _nearEnd) {
      unawaited(_more());
    }
  }

  @override
  Widget build(BuildContext context) {
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.light,
      child: Theme(
        data: ThemeData(brightness: Brightness.dark, useMaterial3: true),
        child: Scaffold(
          backgroundColor: Colors.black,
          body: Stack(
            children: [
              if (_items.isEmpty)
                Center(
                  child: _error.isEmpty
                      ? const CircularProgressIndicator(strokeWidth: 2.5, color: Colors.white)
                      : Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Padding(
                              padding: const EdgeInsets.symmetric(horizontal: 32),
                              child: Text(_error, textAlign: TextAlign.center),
                            ),
                            TextButton(onPressed: _more, child: const Text('Thử lại')),
                          ],
                        ),
                )
              else
                PageView.builder(
                  controller: _pages,
                  scrollDirection: Axis.vertical,
                  itemCount: _items.length,
                  onPageChanged: _show,
                  itemBuilder: (context, i) => _Short(v: _items[i]),
                ),
              SafeArea(
                child: Row(
                  children: [
                    IconButton(
                      onPressed: () => Navigator.of(context).pop(),
                      icon: const PhosphorIcon(PhosphorIconsDuotone.arrowLeft, color: Colors.white),
                    ),
                    const Text('Shorts',
                        style: TextStyle(
                            fontSize: 18,
                            fontWeight: FontWeight.w800,
                            color: Colors.white,
                            shadows: [Shadow(blurRadius: 6)])),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Một trang Shorts: ảnh bìa trong lúc chờ, có hình thì hiện video. Bấm để dừng / phát tiếp.
class _Short extends StatelessWidget {
  const _Short({required this.v});
  final YtVideo v;

  @override
  Widget build(BuildContext context) {
    final yt = NativeYt.i;
    final bottom = MediaQuery.paddingOf(context).bottom;
    return ListenableBuilder(
      listenable: yt,
      builder: (context, _) {
        final mine = yt.shorts && yt.current?.url == v.url;
        final now = mine ? yt.current! : v;
        final id = yt.textureId;
        final video = mine && id != null && yt.firstFrame && yt.videoW > 0 && yt.videoH > 0;
        final ok = mine && yt.playError.isEmpty;
        return GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: mine ? () => unawaited(yt.playError.isNotEmpty ? yt.retry() : yt.toggle()) : null,
          child: Stack(
            fit: StackFit.expand,
            children: [
              if (v.thumb.isNotEmpty)
                Image.network(v.thumb,
                    fit: BoxFit.cover, gaplessPlayback: true, errorBuilder: (_, __, ___) => const SizedBox.shrink()),
              if (video)
                ColoredBox(
                  color: Colors.black,
                  child: Center(
                    child: AspectRatio(aspectRatio: yt.videoW / yt.videoH, child: Texture(textureId: id)),
                  ),
                ),
              if (ok && (yt.opening || yt.buffering))
                const Center(child: CircularProgressIndicator(strokeWidth: 2.5, color: Colors.white)),
              if (ok && video && !yt.playing && !yt.buffering && !yt.opening)
                const Center(child: PhosphorIcon(PhosphorIconsDuotone.play, size: 72, color: Colors.white70)),
              if (mine && yt.playError.isNotEmpty)
                Center(
                  child: Padding(
                    padding: const EdgeInsets.all(32),
                    child: Text('${yt.playError}\nBấm để thử lại',
                        textAlign: TextAlign.center,
                        style: const TextStyle(color: Colors.white, shadows: [Shadow(blurRadius: 6)])),
                  ),
                ),
              const Positioned(
                left: 0,
                right: 0,
                bottom: 0,
                height: 190,
                child: IgnorePointer(
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                          begin: Alignment.topCenter,
                          end: Alignment.bottomCenter,
                          colors: [Colors.transparent, Color(0xB3000000)]),
                    ),
                  ),
                ),
              ),
              Positioned(
                left: 14,
                right: 56,
                bottom: bottom + 18,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (now.uploader.isNotEmpty)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 8),
                        child: Row(
                          children: [
                            if (now.avatar.isNotEmpty) ...[
                              CircleAvatar(radius: 16, backgroundImage: NetworkImage(now.avatar)),
                              const SizedBox(width: 9),
                            ],
                            Flexible(
                              child: Text(now.uploader,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w800)),
                            ),
                          ],
                        ),
                      ),
                    if (now.title.isNotEmpty)
                      Text(now.title,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(color: Colors.white, fontSize: 14.5, height: 1.3)),
                  ],
                ),
              ),
              if (mine)
                Positioned(
                  left: 0,
                  right: 0,
                  bottom: bottom,
                  child: ValueListenableBuilder<int>(
                    valueListenable: yt.position,
                    builder: (_, p, __) => LinearProgressIndicator(
                      value: yt.duration > 0 ? (p / yt.duration).clamp(0.0, 1.0) : 0.0,
                      minHeight: 2,
                      color: Lux.goldOnBlack,
                      backgroundColor: Colors.white24,
                    ),
                  ),
                ),
            ],
          ),
        );
      },
    );
  }
}
