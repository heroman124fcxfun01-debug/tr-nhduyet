import 'dart:async';
import 'dart:collection';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_inappwebview/flutter_inappwebview.dart';
import 'package:phosphor_flutter/phosphor_flutter.dart';
import 'package:video_player/video_player.dart';
import 'package:wakelock_plus/wakelock_plus.dart';

import '../../../core/app_settings.dart';
import '../../../core/text_utils.dart';
import '../../../core/net_speed.dart';
import '../../../core/theme/lux.dart';
import '../../../core/widgets/lumia_dots.dart';
import '../../../core/widgets/lux_widgets.dart';
import '../../web/web_state.dart';
import 'embed_resolver.dart';
import 'macro_models.dart';
import 'macro_store.dart';
import '../../../core/widgets/unzoomed.dart';

/// Trình phát: mp4/HLS bằng video_player (ExoPlayer), trang nhúng thì mở trong
/// WebView có chặn quảng cáo. Lưu tiến độ mỗi vài giây và khi thoát.
class PlayerScreen extends StatefulWidget {
  const PlayerScreen({
    super.key,
    required this.item,
    required this.ext,
    required this.episodes,
    required this.index,
    required this.resume,
    this.pick = '',
  });

  final MovieItem item;
  final MacroInfo ext;
  final List<Episode> episodes;
  final int index;
  final bool resume;

  /// Tùy chọn máy chủ/chất lượng của trang (ví dụ "VIETSUB 4K V1"), có thể rỗng.
  final String pick;

  @override
  State<PlayerScreen> createState() => _PlayerScreenState();
}

class _PlayerScreenState extends State<PlayerScreen> {
  final _store = MacroStore.instance;

  late int _index = widget.index;
  StreamInfo? _stream;
  int _quality = 0;
  VideoPlayerController? _video;
  String _error = '';
  bool _viaEmbed = false; // link lấy từ trang nhúng (có thể gắn phiên, ExoPlayer không phát được)
  bool _loading = true;
  String _status = 'Đang mở tập...';

  /// Trang nhúng gốc của tập đang mở (dùng khi phải mở bằng WebView).
  String _pageUrl = '';
  final Set<int> _resolved = {};

  /// Luồng phát của các tập kế tiếp đang được lấy sẵn ở nền.
  final Map<int, Future<ResolveResult?>> _pre = {};
  bool _embed = false;
  bool _failed = false;
  String _failLog = '';
  bool _controls = true;
  bool _full = false;
  bool _autoRotated = false;
  String _hint = '';
  Timer? _hintT;
  bool _finishedHandled = false;
  double _speed = 1;
  Timer? _hide;
  Timer? _saveTimer;

  /// Tăng mỗi lần đổi tập để bỏ kết quả của lần tải cũ.
  int _round = 0;
  bool _resumeFirst = true;

  /// Vị trí cần nhảy tới sau khi đổi chất lượng, -1 là không có.
  int _pendingSeek = -1;

  MovieItem get item => widget.item;

  @override
  void initState() {
    super.initState();
    WakelockPlus.enable();
    _saveTimer = Timer.periodic(const Duration(seconds: 5), (_) => _save());
    _open(_index);
  }

  @override
  void dispose() {
    _saveTimer?.cancel();
    _hide?.cancel();
    _hintT?.cancel();
    _save();
    _video?.removeListener(_tick);
    _video?.dispose();
    WakelockPlus.disable();
    SystemChrome.setPreferredOrientations(DeviceOrientation.values);
    SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
    super.dispose();
  }

  // ------------------------------------------------------------------ mở tập

  Future<void> _open(int index, {bool keepQuality = false}) async {
    final round = ++_round;
    _save();
    _video?.removeListener(_tick);
    final old = _video;
    _video = null;
    unawaited(old?.dispose());
    setState(() {
      _index = index;
      _loading = true;
      _status = 'Đang mở tập...';
      _error = '';
      _embed = false;
      _failed = false;
      _finishedHandled = false;
      _resolved.remove(index);
      if (!keepQuality) _quality = 0;
    });
    _store.beginEpisode(item, index, widget.episodes.length);
    try {
      final info = await _store.stream(widget.ext, widget.episodes[index]);
      if (!mounted || round != _round) return;
      if (info.sources.isEmpty) {
        throw const MacroError('Tập này chưa có link phát.');
      }
      _stream = info;
      _pageUrl = info.sources.first.url;
      _quality = _quality.clamp(0, info.sources.length - 1).toInt();
      await _start(round);
    } catch (e) {
      if (!mounted || round != _round) return;
      setState(() {
        _loading = false;
        _error = '$e';
      });
    }
  }

  /// Chẩn đoán: tự tải thử link bằng Dart với đúng header, trả về mã HTTP và đầu nội dung.
  Future<String> _probe(String url, Map<String, String> headers) async {
    final c = HttpClient()..connectionTimeout = const Duration(seconds: 10);
    try {
      final req = await c.getUrl(Uri.parse(url));
      headers.forEach((k, v) => req.headers.set(k, v));
      final res = await req.close().timeout(const Duration(seconds: 12));
      final bytes = <int>[];
      await for (final b in res) {
        bytes.addAll(b);
        if (bytes.length > 160) break;
      }
      final body = utf8.decode(bytes, allowMalformed: true).replaceAll('\n', ' ');
      final ct = res.headers.contentType?.mimeType ?? '';
      return 'Thử tải: HTTP ${res.statusCode} $ct\n'
          'Header gửi: ${headers.keys.join(', ')} (cookie ${headers['Cookie']?.length ?? 0} ký tự)\n'
          'Nội dung: ${body.length > 160 ? body.substring(0, 160) : body}';
    } catch (e) {
      return 'Thử tải lỗi: $e';
    } finally {
      c.close(force: true);
    }
  }

  Future<void> _start(int round) async {
    final info = _stream!;
    final src = info.sources[_quality];
    final kind = streamKindOf(src.url, info.hint);
    if (kind == StreamKind.embed && !_resolved.contains(_index)) {
      // Chạy ẩn trang tập phim để lấy link video thật, phát bằng trình phát
      // của app: không phải mở web.
      _resolved.add(_index);
      setState(() {
        _loading = true;
        _status = 'Đang tìm luồng phát...';
      });
      final pre = _pre.remove(_index);
      final r = await (pre ??
          EmbedResolver.resolve(src.url,
              pick: widget.pick,
              cancelled: () => !mounted || round != _round));
      if (!mounted || round != _round) return;
      if (r != null && r.sources.isNotEmpty) {
        _stream = StreamInfo(
            sources: r.sources,
            headers: r.headers,
            hint: r.hls ? 'hls' : 'mp4');
        _quality = 0;
        _viaEmbed = true;
        await _start(round);
        return;
      }
      // Không bắt được link: nhúng thẳng khung video của trang vào trình phát
      // của app (ẩn phần còn lại của web), vẫn ở trong giao diện của app.
      _failLog = EmbedResolver.lastLog;
      // Báo màn trước mở trang web (chế độ xem trong trang) thay cho trình phát riêng.
      Navigator.of(context).pop('web');
      return;
    }
    if (kind == StreamKind.embed) {
      setState(() {
        _embed = true;
        _loading = false;
      });
      return;
    }
    final controller = VideoPlayerController.networkUrl(
      Uri.parse(src.url),
      httpHeaders: info.headers,
      formatHint: kind == StreamKind.hls ? VideoFormat.hls : null,
    );
    try {
      await controller.initialize();
    } catch (e) {
      await controller.dispose();
      if (!mounted || round != _round) return;
      if (_viaEmbed) {
        // Link gắn với phiên của trang: trình phát app không mở được → xem ngay trong trang web.
        Navigator.of(context).pop('web');
        return;
      }
      final probe = await _probe(src.url, info.headers);
      if (!mounted || round != _round) return;
      setState(() {
        _failed = true;
        final u = src.url.length > 120 ? '${src.url.substring(0, 120)}…' : src.url;
        _failLog = 'Link: $u\nLỗi: $e\n$probe';
        _loading = false;
      });
      return;
    }
    if (!mounted || round != _round) {
      await controller.dispose();
      return;
    }
    final pos = _pendingSeek >= 0
        ? _pendingSeek
        : (_resumeFirst && widget.resume && _index == widget.index
            ? item.positionMs
            : 0);
    final dur = controller.value.duration.inMilliseconds;
    if (pos > 3000 && (dur == 0 || pos < dur - 5000)) {
      await controller.seekTo(Duration(milliseconds: pos));
    }
    _pendingSeek = -1;
    _resumeFirst = false;
    await controller.setPlaybackSpeed(_speed);
    controller.addListener(_tick);
    await controller.play();
    setState(() {
      _video = controller;
      _loading = false;
    });
    _scheduleHide();
    _prefetchNext();
    if (AppSettings.instance.autoRotate && !_full && !_autoRotated) {
      _autoRotated = true;
      unawaited(_toggleFull());
    }
  }

  /// Lấy sẵn luồng phát của tập kế tiếp trong lúc đang xem, để chuyển tập
  /// không phải chờ.
  Future<void> _prefetchNext() async {
    final next = _index + 1;
    if (next >= widget.episodes.length || _pre.containsKey(next)) return;
    final round = _round;
    try {
      final info = await _store.stream(widget.ext, widget.episodes[next]);
      if (!mounted || round != _round || info.sources.isEmpty) return;
      final first = info.sources.first;
      if (streamKindOf(first.url, info.hint) != StreamKind.embed) return;
      _pre[next] = EmbedResolver.resolve(first.url,
          pick: widget.pick, cancelled: () => !mounted);
    } catch (_) {}
  }

  void _tick() {
    final v = _video;
    if (v == null || !mounted) return;
    final dur = v.value.duration;
    if (!_finishedHandled &&
        dur > Duration.zero &&
        v.value.position >= dur - const Duration(milliseconds: 500) &&
        !v.value.isPlaying) {
      _finishedHandled = true;
      _onEnded();
    }
    setState(() {});
  }

  Future<void> _onEnded() async {
    final v = _video;
    await _store.saveProgress(item,
        episode: _index,
        total: widget.episodes.length,
        positionMs: v?.value.position.inMilliseconds ?? 0,
        durationMs: v?.value.duration.inMilliseconds ?? 0,
        finished: true);
    if (_index + 1 < widget.episodes.length && mounted) {
      _resumeFirst = false;
      _open(_index + 1);
    }
  }

  void _save() {
    final v = _video;
    if (v == null || !v.value.isInitialized) {
      // Trang nhúng không biết được vị trí, chỉ nhớ đang ở tập nào.
      if (_embed) {
        _store.saveProgress(item,
            episode: _index,
            total: widget.episodes.length,
            positionMs: 0,
            durationMs: 0);
      }
      return;
    }
    _store.saveProgress(item,
        episode: _index,
        total: widget.episodes.length,
        positionMs: v.value.position.inMilliseconds,
        durationMs: v.value.duration.inMilliseconds);
  }

  // ----------------------------------------------------------- điều khiển

  double _dtX = 0;

  void _showHint(String t) {
    setState(() => _hint = t);
    _hintT?.cancel();
    _hintT = Timer(const Duration(milliseconds: 700), () {
      if (mounted) setState(() => _hint = '');
    });
  }

  void _scheduleHide() {
    _hide?.cancel();
    _hide = Timer(const Duration(seconds: 4), () {
      if (mounted && (_video?.value.isPlaying ?? false)) {
        setState(() => _controls = false);
      }
    });
  }

  void _toggleControls() {
    setState(() => _controls = !_controls);
    if (_controls) _scheduleHide();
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

  void _togglePlay() {
    final v = _video;
    if (v == null) return;
    v.value.isPlaying ? v.pause() : v.play();
    _scheduleHide();
  }

  void _seekBy(int seconds) {
    final v = _video;
    if (v == null) return;
    final target = v.value.position + Duration(seconds: seconds);
    final max = v.value.duration;
    v.seekTo(target < Duration.zero
        ? Duration.zero
        : (target > max ? max : target));
    _scheduleHide();
  }

  Future<void> _pickQuality() async {
    final info = _stream;
    if (info == null || info.sources.length < 2) return;
    final picked = await showModalBottomSheet<int>(
      context: context,
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            for (var i = 0; i < info.sources.length; i++)
              ListTile(
                title: Text(info.sources[i].label),
                trailing: i == _quality ? const PhosphorIcon(PhosphorIconsDuotone.check) : null,
                onTap: () => Navigator.of(ctx).pop(i),
              ),
          ],
        ),
      ),
    );
    if (picked == null || picked == _quality) return;
    final pos = _video?.value.position.inMilliseconds ?? 0;
    _quality = picked;
    _pendingSeek = pos;
    final round = ++_round;
    _video?.removeListener(_tick);
    final old = _video;
    _video = null;
    unawaited(old?.dispose());
    setState(() => _loading = true);
    await _start(round);
  }

  Future<void> _pickSpeed() async {
    const speeds = [0.75, 1.0, 1.25, 1.5, 2.0];
    final picked = await showModalBottomSheet<double>(
      context: context,
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            for (final s in speeds)
              ListTile(
                title: Text('${s}x'),
                trailing: s == _speed ? const PhosphorIcon(PhosphorIconsDuotone.check) : null,
                onTap: () => Navigator.of(ctx).pop(s),
              ),
          ],
        ),
      ),
    );
    if (picked == null) return;
    _speed = picked;
    await _video?.setPlaybackSpeed(picked);
    if (mounted) setState(() {});
  }

  // ------------------------------------------------------------------ vẽ

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: !_full,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop && _full) _toggleFull();
      },
      child: Scaffold(
        backgroundColor: Colors.black,
        body: SafeArea(
          top: !_full,
          bottom: !_full,
          child: Stack(
            fit: StackFit.expand,
            children: [
              _content(),
              if (!_embed) _overlay(),
              if (_hint.isNotEmpty)
                Center(
                  child: Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 18, vertical: 10),
                    decoration: BoxDecoration(
                        color: Colors.black54,
                        borderRadius: BorderRadius.circular(40)),
                    child: Text(_hint,
                        style: const TextStyle(
                            color: Colors.white,
                            fontSize: 15,
                            fontWeight: FontWeight.w800)),
                  ),
                ),
              if (_embed) _embedBar(),
            ],
          ),
        ),
      ),
    );
  }

  Widget _content() {
    if (_loading) {
      return Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const LumiaDots(),
            const SizedBox(height: 18),
            Text(_status,
                style: const TextStyle(color: Colors.white70, fontSize: 12.5)),
          ],
        ),
      );
    }
    if (_error.isNotEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(_error,
                  textAlign: TextAlign.center,
                  style: const TextStyle(color: Colors.white)),
              const SizedBox(height: 12),
              FilledButton(
                  onPressed: () => _open(_index, keepQuality: true),
                  child: const Text('Thử lại')),
            ],
          ),
        ),
      );
    }
    if (_failed) return _failView();
    if (_embed) return _embedView();
    final v = _video;
    if (v == null) return const SizedBox.shrink();
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: _toggleControls,
      onDoubleTapDown: (d) => _dtX = d.localPosition.dx,
      onDoubleTap: () {
        final w = MediaQuery.sizeOf(context).width;
        final rel = _dtX / w;
        if (rel < 0.4) {
          _seekBy(-10);
          _showHint('-10 giây');
        } else if (rel > 0.6) {
          _seekBy(10);
          _showHint('+10 giây');
        } else {
          _togglePlay();
        }
      },
      child: Stack(
        fit: StackFit.expand,
        children: [
          Center(
            child: AspectRatio(
              aspectRatio: v.value.aspectRatio == 0 ? 16 / 9 : v.value.aspectRatio,
              child: VideoPlayer(v),
            ),
          ),
          // Đang đệm / chưa phát: chấm chạy giữa màn hình để biết app không đứng.
          ValueListenableBuilder<VideoPlayerValue>(
            valueListenable: v,
            builder: (_, val, __) => (val.isBuffering || !val.isInitialized)
                ? const IgnorePointer(child: Center(child: LumiaDots()))
                : const SizedBox.shrink(),
          ),
          Positioned(
            top: MediaQuery.paddingOf(context).top + 8,
            left: 12,
            child: IgnorePointer(
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                decoration: BoxDecoration(
                    color: Colors.black.withOpacity(0.55),
                    borderRadius: BorderRadius.circular(14)),
                child: const NetSpeedText(
                    style: TextStyle(
                        color: Lux.goldOnBlack,
                        fontSize: 11,
                        fontWeight: FontWeight.w800)),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _failView() {
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(22),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const PhosphorIcon(PhosphorIconsDuotone.cloudSlash, color: Colors.white70, size: 40),
            const SizedBox(height: 10),
            const Text('Chưa lấy được luồng phát trực tiếp',
                style: TextStyle(
                    color: Colors.white,
                    fontSize: 15,
                    fontWeight: FontWeight.w800)),
            const SizedBox(height: 14),
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                FilledButton(
                    onPressed: () => _open(_index, keepQuality: true),
                    child: const Text('Thử lại')),
                const SizedBox(width: 10),
                OutlinedButton(
                    onPressed: () => Navigator.of(context).pop('web'),
                    child: const Text('Mở trang gốc')),
              ],
            ),
            if (_failLog.isNotEmpty) ...[
              const SizedBox(height: 16),
              SelectableText(_failLog,
                  style: const TextStyle(
                      color: Colors.white38, fontSize: 10.5, height: 1.35)),
            ],
          ],
        ),
      ),
    );
  }

  Widget _embedView() {
    final url =
        _pageUrl.isNotEmpty ? _pageUrl : _stream!.sources[_quality].url;
    final web = WebState.instance;
    return Unzoomed(child: InAppWebView(
      initialUrlRequest: URLRequest(url: WebUri(url)),
      initialSettings: InAppWebViewSettings(
        javaScriptEnabled: true,
        javaScriptCanOpenWindowsAutomatically: false,
        supportMultipleWindows: false,
        // Cứng hóa: trang phim không đọc được tệp trong máy, bật cảnh báo trang độc hại.
        allowFileAccess: false,
        allowContentAccess: false,
        allowFileAccessFromFileURLs: false,
        allowUniversalAccessFromFileURLs: false,
        safeBrowsingEnabled: true,
        saveFormData: false,
        mediaPlaybackRequiresUserGesture: false,
        allowsInlineMediaPlayback: true,
        contentBlockers: web.rules,
      ),
      initialUserScripts: UnmodifiableListView<UserScript>([
        if (web.cosmeticUserScript case final hide?) hide,
      ]),
      // Trang nhúng không được tự mở trang khác hay ứng dụng khác.
      shouldOverrideUrlLoading: (controller, action) async {
        final u = action.request.url?.toString() ?? '';
        if (!u.startsWith('http')) return NavigationActionPolicy.CANCEL;
        if (action.isForMainFrame && !(action.hasGesture ?? false)) {
          final from = Uri.tryParse(url)?.host ?? '';
          final to = action.request.url?.host ?? '';
          if (from.isNotEmpty && to.isNotEmpty && from != to) {
            return NavigationActionPolicy.CANCEL;
          }
        }
        return NavigationActionPolicy.ALLOW;
      },
      onCreateWindow: (controller, action) async => false,
      onPermissionRequest: (controller, request) async => PermissionResponse(
          resources: request.resources, action: PermissionResponseAction.DENY),
      onLoadStop: (controller, _) async {
        await controller.evaluateJavascript(
            source: EmbedResolver.embedScript(widget.pick));
      },
    ));
  }

  Widget _embedBar() {
    return Positioned(
      top: 0,
      left: 0,
      right: 0,
      child: Container(
        color: Colors.black54,
        child: Row(
          children: [
            IconButton(
              color: Colors.white,
              icon: const PhosphorIcon(PhosphorIconsDuotone.arrowLeft),
              onPressed: () => Navigator.of(context).maybePop(),
            ),
            Expanded(
              child: Text(
                  '${item.title} · ${widget.episodes[_index].title}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(color: Colors.white, fontSize: 13)),
            ),
            if (_index > 0)
              IconButton(
                color: Colors.white,
                icon: const PhosphorIcon(PhosphorIconsDuotone.skipBack),
                onPressed: () => _open(_index - 1),
              ),
            if (_index + 1 < widget.episodes.length)
              IconButton(
                color: Colors.white,
                icon: const PhosphorIcon(PhosphorIconsDuotone.skipForward),
                onPressed: () => _open(_index + 1),
              ),
            if ((_stream?.sources.length ?? 0) > 1)
              IconButton(
                color: Colors.white,
                icon: const PhosphorIcon(PhosphorIconsDuotone.highDefinition),
                onPressed: () async {
                  final info = _stream!;
                  final picked = await showModalBottomSheet<int>(
                    context: context,
                    builder: (ctx) => SafeArea(
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          for (var i = 0; i < info.sources.length; i++)
                            ListTile(
                              title: Text(info.sources[i].label),
                              trailing: i == _quality
                                  ? const PhosphorIcon(PhosphorIconsDuotone.check)
                                  : null,
                              onTap: () => Navigator.of(ctx).pop(i),
                            ),
                        ],
                      ),
                    ),
                  );
                  if (picked == null || picked == _quality) return;
                  setState(() {
                    _quality = picked;
                    _embed = false;
                    _loading = true;
                    _status = 'Đang mở...';
                  });
                  await _start(++_round);
                },
              ),
          ],
        ),
      ),
    );
  }

  Widget _overlay() {
    final v = _video;
    if (v == null || !_controls) return const SizedBox.shrink();
    final pos = v.value.position.inMilliseconds;
    final dur = v.value.duration.inMilliseconds;
    const white = TextStyle(color: Colors.white, fontSize: 12);
    return Stack(
      children: [
        Positioned(
          top: 0,
          left: 0,
          right: 0,
          child: Container(
            decoration: const BoxDecoration(
              gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [Colors.black87, Colors.transparent]),
            ),
            child: Row(
              children: [
                IconButton(
                  color: Colors.white,
                  icon: const PhosphorIcon(PhosphorIconsDuotone.arrowLeft),
                  onPressed: () => Navigator.of(context).maybePop(),
                ),
                Expanded(
                  child: Text(
                      '${item.title} · ${widget.episodes[_index].title}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(color: Colors.white, fontSize: 14)),
                ),
              ],
            ),
          ),
        ),
        Center(
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              IconButton(
                iconSize: 38,
                color: Colors.white,
                icon: const PhosphorIcon(PhosphorIconsDuotone.skipBack),
                onPressed: _index > 0 ? () => _open(_index - 1) : null,
              ),
              IconButton(
                iconSize: 34,
                color: Colors.white,
                icon: const LuxSkipIcon(forward: false),
                onPressed: () => _seekBy(-10),
              ),
              IconButton(
                iconSize: 56,
                color: Colors.white,
                icon: PhosphorIcon(v.value.isPlaying
                    ? PhosphorIconsDuotone.pauseCircle
                    : PhosphorIconsDuotone.playCircle),
                onPressed: _togglePlay,
              ),
              IconButton(
                iconSize: 34,
                color: Colors.white,
                icon: const LuxSkipIcon(forward: true),
                onPressed: () => _seekBy(10),
              ),
              IconButton(
                iconSize: 38,
                color: Colors.white,
                icon: const PhosphorIcon(PhosphorIconsDuotone.skipForward),
                onPressed: _index + 1 < widget.episodes.length
                    ? () => _open(_index + 1)
                    : null,
              ),
            ],
          ),
        ),
        Positioned(
          bottom: 0,
          left: 0,
          right: 0,
          child: Container(
            padding: const EdgeInsets.fromLTRB(12, 18, 4, 4),
            decoration: const BoxDecoration(
              gradient: LinearGradient(
                  begin: Alignment.bottomCenter,
                  end: Alignment.topCenter,
                  colors: [Colors.black87, Colors.transparent]),
            ),
            child: Row(
              children: [
                Text(formatClock(pos), style: white),
                Expanded(
                  child: Slider(
                    value: dur > 0 ? pos.clamp(0, dur).toDouble() : 0,
                    max: dur > 0 ? dur.toDouble() : 1,
                    onChanged: dur > 0
                        ? (x) => v.seekTo(Duration(milliseconds: x.round()))
                        : null,
                    onChangeEnd: (_) => _scheduleHide(),
                  ),
                ),
                Text(formatClock(dur), style: white),
                TextButton(
                  onPressed: _pickSpeed,
                  child: Text('${_speed}x', style: white),
                ),
                if ((_stream?.sources.length ?? 0) > 1)
                  IconButton(
                    color: Colors.white,
                    icon: const PhosphorIcon(PhosphorIconsDuotone.highDefinition),
                    onPressed: _pickQuality,
                  ),
                IconButton(
                  color: Colors.white,
                  icon: PhosphorIcon(_full
                      ? PhosphorIconsDuotone.cornersIn
                      : PhosphorIconsDuotone.cornersOut),
                  onPressed: _toggleFull,
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}
