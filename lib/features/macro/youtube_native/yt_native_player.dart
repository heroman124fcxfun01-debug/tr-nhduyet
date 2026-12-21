import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:video_player/video_player.dart';
import 'package:wakelock_plus/wakelock_plus.dart';

import '../../../core/toast.dart';
import 'yt_native_service.dart';

String ytFmtDuration(Duration d) {
  final h = d.inHours;
  final m = d.inMinutes.remainder(60).toString().padLeft(h > 0 ? 2 : 1, '0');
  final s = d.inSeconds.remainder(60).toString().padLeft(2, '0');
  return h > 0 ? '$h:$m:$s' : '$m:$s';
}

/// Phát một video YouTube bằng trình phát gốc của máy (không qua WebView).
class YtNativePlayer extends StatefulWidget {
  const YtNativePlayer({super.key, required this.video});
  final YtResult video;

  @override
  State<YtNativePlayer> createState() => _YtNativePlayerState();
}

class _YtNativePlayerState extends State<YtNativePlayer> {
  VideoPlayerController? _vc;
  List<YtSource> _srcs = const [];
  int _srcIdx = 0;
  bool _wantHls = false;
  bool _loading = true;
  String? _error;
  String _status = '';
  final List<String> _diag = [];
  bool _controls = true;
  bool _full = false;
  Timer? _hide;
  int _gen = 0;
  double _tapX = 0;
  final ValueNotifier<double?> _dragMs = ValueNotifier<double?>(null);

  @override
  void initState() {
    super.initState();
    WakelockPlus.enable();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _start();
    });
  }

  @override
  void dispose() {
    _gen++;
    _hide?.cancel();
    _vc?.dispose();
    _dragMs.dispose();
    WakelockPlus.disable();
    SystemChrome.setPreferredOrientations(DeviceOrientation.values);
    SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
    super.dispose();
  }

  Future<VideoPlayerController?> _tryPlay(YtSource s, String client) async {
    final c = VideoPlayerController.networkUrl(
      s.url,
      formatHint: s.hls ? VideoFormat.hls : null,
      httpHeaders: s.headers,
    );
    try {
      await c.initialize().timeout(const Duration(seconds: 15));
      return c;
    } catch (e) {
      _diag.add('$client / ${s.label}: không phát được ($e)');
      await c.dispose();
      return null;
    }
  }

  /// Lấy luồng và phát. Giữ vị trí đang xem khi đổi chất lượng.
  Future<void> _start() async {
    final gen = ++_gen;
    final resume = _vc?.value.position ?? Duration.zero;
    final old = _vc;
    _diag.clear();
    setState(() {
      _vc = null;
      _loading = true;
      _error = null;
      _status = 'Đang lấy luồng video…';
    });
    // Đợi khung hình tiếp theo để giao diện bỏ trình phát cũ rồi mới giải phóng nó.
    await WidgetsBinding.instance.endOfFrame;
    await old?.dispose();
    if (gen != _gen || !mounted) return;
    try {
      for (var ci = 0; ci < YtNativeService.clientCount; ci++) {
        if (gen != _gen || !mounted) return;
        final name = YtNativeService.clientName(ci);
        setState(() => _status = 'Đang thử cách ${ci + 1}/${YtNativeService.clientCount} ($name)…');
        YtManifest info;
        try {
          info = await YtNativeService.i.manifest(widget.video.id, ci);
        } catch (e) {
          _diag.add('$name: không lấy được danh sách luồng ($e)');
          continue;
        }
        if (gen != _gen || !mounted) return;
        _diag.add(info.summary);
        final list = info.sources;
        // Nguồn người dùng muốn (mượt/nét) thử trước, nguồn còn lại dự phòng.
        final order = <int>[
          for (var i = 0; i < list.length; i++)
            if (list[i].hls == _wantHls) i,
          for (var i = 0; i < list.length; i++)
            if (list[i].hls != _wantHls) i,
        ];
        for (final i in order) {
          final c = await _tryPlay(list[i], name);
          if (gen != _gen || !mounted) {
            await c?.dispose();
            return;
          }
          if (c == null) continue;
          if (resume > Duration.zero) await c.seekTo(resume);
          await c.play();
          if (gen != _gen || !mounted) {
            await c.dispose();
            return;
          }
          setState(() {
            _vc = c;
            _srcs = list;
            _srcIdx = i;
            _wantHls = list[i].hls;
            _loading = false;
          });
          _kickHide();
          return;
        }
      }
      if (gen == _gen && mounted) {
        setState(() {
          _loading = false;
          _error = 'Không phát được video này bằng cách nào.';
        });
      }
    } catch (e) {
      if (gen == _gen && mounted) {
        setState(() {
          _loading = false;
          _error = 'Lỗi tải video: $e';
        });
      }
    }
  }

  void _kickHide() {
    _hide?.cancel();
    _hide = Timer(const Duration(seconds: 3), () {
      final c = _vc;
      if (mounted && c != null && c.value.isPlaying && _controls) {
        setState(() => _controls = false);
      }
    });
  }

  void _toggleControls() {
    setState(() => _controls = !_controls);
    if (_controls) _kickHide();
  }

  void _togglePlay() {
    final c = _vc;
    if (c == null) return;
    c.value.isPlaying ? c.pause() : c.play();
    _kickHide();
  }

  void _seekBy(int sec) {
    final c = _vc;
    if (c == null) return;
    final dur = c.value.duration;
    var t = c.value.position + Duration(seconds: sec);
    if (t < Duration.zero) t = Duration.zero;
    if (t > dur) t = dur;
    c.seekTo(t);
    _kickHide();
  }

  Future<void> _toggleFull() async {
    _full = !_full;
    if (_full) {
      await SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky);
      await SystemChrome.setPreferredOrientations(const [
        DeviceOrientation.landscapeLeft,
        DeviceOrientation.landscapeRight,
      ]);
    } else {
      await SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
      await SystemChrome.setPreferredOrientations(DeviceOrientation.values);
    }
    if (mounted) setState(() {});
  }

  void _pickQuality(bool hls) {
    if (_wantHls == hls && _vc != null) return;
    _wantHls = hls;
    _start();
  }

  Widget _video(VideoPlayerController c) {
    return LayoutBuilder(
      key: const ValueKey('video-box'),
      builder: (context, box) {
        return Stack(
          fit: StackFit.expand,
          children: [
            Center(
              key: const ValueKey('video'),
              child: AspectRatio(
                aspectRatio: c.value.aspectRatio == 0 ? 16 / 9 : c.value.aspectRatio,
                child: VideoPlayer(c),
              ),
            ),
            Positioned.fill(
              key: const ValueKey('tap'),
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: _toggleControls,
                onDoubleTapDown: (d) => _tapX = d.localPosition.dx,
                onDoubleTap: () => _seekBy(_tapX < box.maxWidth / 2 ? -10 : 10),
              ),
            ),
            Positioned.fill(
              key: const ValueKey('controls'),
              child: IgnorePointer(
                ignoring: !_controls,
                child: AnimatedOpacity(
                  duration: const Duration(milliseconds: 160),
                  opacity: _controls ? 1 : 0,
                  child: _controlsLayer(c),
                ),
              ),
            ),
          ],
        );
      },
    );
  }

  Widget _controlsLayer(VideoPlayerController c) {
    return ValueListenableBuilder<VideoPlayerValue>(
      valueListenable: c,
      builder: (context, v, _) {
        final maxMs = v.duration.inMilliseconds <= 0 ? 1.0 : v.duration.inMilliseconds.toDouble();
        final posMs = v.position.inMilliseconds.toDouble().clamp(0.0, maxMs).toDouble();
        return DecoratedBox(
          decoration: const BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [Color(0x66000000), Color(0x00000000), Color(0x99000000)],
              stops: [0, 0.5, 1],
            ),
          ),
          child: Stack(
            children: [
              Center(
                child: IconButton(
                  iconSize: 56,
                  color: Colors.white,
                  onPressed: _togglePlay,
                  icon: Icon(v.isPlaying
                      ? Icons.pause_circle_filled_rounded
                      : Icons.play_circle_fill_rounded),
                ),
              ),
              Positioned(
                left: 8,
                right: 4,
                bottom: 0,
                child: Row(
                  children: [
                    Text(ytFmtDuration(v.position),
                        style: const TextStyle(color: Colors.white, fontSize: 12)),
                    Expanded(
                      child: ValueListenableBuilder<double?>(
                        valueListenable: _dragMs,
                        builder: (context, drag, _) => Slider(
                          value: (drag ?? posMs).clamp(0.0, maxMs).toDouble(),
                          max: maxMs,
                          onChanged: (x) => _dragMs.value = x,
                          onChangeEnd: (x) {
                            _dragMs.value = null;
                            c.seekTo(Duration(milliseconds: x.round()));
                            _kickHide();
                          },
                        ),
                      ),
                    ),
                    Text(ytFmtDuration(v.duration),
                        style: const TextStyle(color: Colors.white, fontSize: 12)),
                    IconButton(
                      color: Colors.white,
                      onPressed: _toggleFull,
                      icon: Icon(_full
                          ? Icons.fullscreen_exit_rounded
                          : Icons.fullscreen_rounded),
                    ),
                  ],
                ),
              ),
              if (v.hasError)
                Center(
                  child: Container(
                    padding: const EdgeInsets.all(12),
                    color: const Color(0xCC000000),
                    child: const Text('Phát bị lỗi, thử đổi chất lượng hoặc tải lại.',
                        style: TextStyle(color: Colors.white)),
                  ),
                ),
            ],
          ),
        );
      },
    );
  }

  Widget _stage() {
    final c = _vc;
    if (c != null) return _video(c);
    return Center(
      key: const ValueKey('stage-wait'),
      child: _error != null
          ? Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(_error!,
                      textAlign: TextAlign.center,
                      style: const TextStyle(color: Colors.white, fontSize: 14)),
                  const SizedBox(height: 10),
                  Wrap(
                    spacing: 8,
                    children: [
                      FilledButton(onPressed: _start, child: const Text('Thử lại')),
                      OutlinedButton(
                        onPressed: () {
                          Clipboard.setData(ClipboardData(text: _diag.join('\n')));
                          showToast(context, 'Đã sao chép chi tiết lỗi.');
                        },
                        child: const Text('Sao chép lỗi'),
                      ),
                    ],
                  ),
                ],
              ),
            )
          : Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const CircularProgressIndicator(color: Colors.white),
                const SizedBox(height: 12),
                Text(_status,
                    textAlign: TextAlign.center,
                    style: const TextStyle(color: Color(0xFFAAAAAA), fontSize: 12)),
              ],
            ),
    );
  }

  Widget _info() {
    final v = widget.video;
    final hasMuxed = _srcs.any((s) => !s.hls);
    final hasHls = _srcs.any((s) => s.hls);
    return ListView(
      key: const ValueKey('info'),
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 24),
      children: [
        Text(v.title,
            style: const TextStyle(color: Colors.white, fontSize: 17, fontWeight: FontWeight.w600)),
        const SizedBox(height: 6),
        Text(v.author, style: const TextStyle(color: Color(0xFFAAAAAA), fontSize: 14)),
        const SizedBox(height: 16),
        Wrap(
          spacing: 8,
          children: [
            ChoiceChip(
              label: const Text('Mượt (mp4)'),
              selected: !_wantHls,
              onSelected: _loading || (_srcs.isNotEmpty && !hasMuxed)
                  ? null
                  : (_) => _pickQuality(false),
            ),
            ChoiceChip(
              label: const Text('Nét (HLS)'),
              selected: _wantHls,
              onSelected: _loading || (_srcs.isNotEmpty && !hasHls)
                  ? null
                  : (_) => _pickQuality(true),
            ),
            ActionChip(
              label: const Text('Tải lại'),
              onPressed: _loading ? null : _start,
            ),
          ],
        ),
        if (_srcs.isNotEmpty) ...[
          const SizedBox(height: 10),
          Text('Đang phát: ${_srcs[_srcIdx].label}',
              style: const TextStyle(color: Color(0xFF888888), fontSize: 12)),
        ],
        if (_error != null && _diag.isNotEmpty) ...[
          const SizedBox(height: 12),
          const Text('Chi tiết (gửi cho mình để sửa):',
              style: TextStyle(color: Color(0xFFAAAAAA), fontSize: 12)),
          const SizedBox(height: 4),
          SelectableText(_diag.join('\n'),
              style: const TextStyle(color: Color(0xFFCCCCCC), fontSize: 11)),
        ],
        const SizedBox(height: 10),
        const Text('Bản thử: phát bằng trình phát gốc, không qua trang web YouTube.',
            style: TextStyle(color: Color(0xFF888888), fontSize: 12)),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: !_full,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop && _full) _toggleFull();
      },
      child: Scaffold(
        backgroundColor: const Color(0xFF0F0F0F),
        body: _full
            ? ColoredBox(
                key: const ValueKey('full'),
                color: Colors.black,
                child: SizedBox.expand(child: _stage()),
              )
            : SafeArea(
                key: const ValueKey('normal'),
                child: Column(
                  children: [
                    Row(
                      children: [
                        IconButton(
                          color: Colors.white,
                          onPressed: () => Navigator.of(context).maybePop(),
                          icon: const Icon(Icons.arrow_back_rounded),
                        ),
                        const Expanded(
                          child: Text('YouTube (bản thử)',
                              style: TextStyle(color: Colors.white, fontSize: 15)),
                        ),
                        IconButton(
                          color: Colors.white,
                          tooltip: 'Sao chép link',
                          onPressed: () {
                            Clipboard.setData(ClipboardData(
                                text: 'https://youtu.be/${widget.video.id}'));
                            showToast(context, 'Đã sao chép link.');
                          },
                          icon: const Icon(Icons.link_rounded),
                        ),
                      ],
                    ),
                    AspectRatio(
                      aspectRatio: 16 / 9,
                      child: ColoredBox(color: Colors.black, child: _stage()),
                    ),
                    Expanded(child: _info()),
                  ],
                ),
              ),
      ),
    );
  }
}
