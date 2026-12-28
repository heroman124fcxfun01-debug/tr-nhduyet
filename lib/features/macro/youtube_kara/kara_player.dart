import 'dart:async';
import 'dart:collection';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_inappwebview/flutter_inappwebview.dart';
import 'package:phosphor_flutter/phosphor_flutter.dart';
import 'package:wakelock_plus/wakelock_plus.dart';

import '../../../core/cookies.dart';
import '../../../core/bg_audio.dart';
import '../../../core/widgets/lux_widgets.dart';
import '../../web/adblock.dart';
import '../../web/web_state.dart';
import 'kara_lyrics.dart';
import 'kara_models.dart';
import '../../../core/widgets/unzoomed.dart';
import '../../../core/yt_jar.dart';

/// Tình trạng video do trang báo về (khoảng 4 lần mỗi giây).
class KState {
  const KState(this.t, this.d, this.paused, this.rate, this.ended, this.ad);
  static const zero = KState(0, 0, true, 1, false, false);
  final double t;
  final double d;
  final bool paused;
  final double rate;
  final bool ended;
  final bool ad;
}

String _fmt(double sec) {
  final s = sec.isNaN || sec < 0 ? 0 : sec.floor();
  final h = s ~/ 3600;
  final m = (s % 3600) ~/ 60;
  final r = s % 60;
  final rr = r.toString().padLeft(2, '0');
  return h > 0 ? '$h:${m.toString().padLeft(2, '0')}:$rr' : '$m:$rr';
}

/// Phát video bằng trang xem YouTube thật (chỉ giữ khung video), điều khiển và lời bài hát do Flutter vẽ.
class KaraPlayer extends StatefulWidget {
  const KaraPlayer({super.key, required this.video});
  final KVideo video;

  @override
  State<KaraPlayer> createState() => _KaraPlayerState();
}

class _KaraPlayerState extends State<KaraPlayer> {
  static const _ua =
      'Mozilla/5.0 (Linux; Android 14; Pixel 8) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/124.0.0.0 Mobile Safari/537.36';
  static const double _lineH = 52;
  static const _rates = [0.75, 1.0, 1.25, 1.5];

  // Chỉ giữ khung video, phủ kín khung; báo tình trạng về app; nhận lệnh từ app.
  static const _bridge = r'''
(function () {
  if (window.__kt) return;
  var st = document.createElement('style');
  st.textContent = 'html,body{overflow:hidden !important;background:#000 !important}' +
    'body::before{content:"";position:fixed;left:0;top:0;right:0;bottom:0;background:#000;z-index:2147483646}' +
    'video{position:fixed !important;left:0 !important;top:0 !important;width:100vw !important;height:100vh !important;' +
    'max-width:none !important;max-height:none !important;z-index:2147483647 !important;background:#000 !important;object-fit:contain !important;transform:none !important}';
  (document.head || document.documentElement).appendChild(st);
  function vid() { return document.querySelector('video'); }
  var tries = 0;
  var starter = setInterval(function () {
    var v = vid();
    if (v && v.paused && !v.ended && tries < 8) { try { v.play(); } catch (e) {} }
    if (++tries > 40) clearInterval(starter);
  }, 500);
  function send() {
    var v = vid();
    var h = window.flutter_inappwebview;
    if (!v || !h || !h.callHandler) return;
    var ad = !!document.querySelector('.ad-showing, .ytp-ad-player-overlay, .ytp-ad-text');
    h.callHandler('kt', {
      t: v.currentTime || 0,
      d: isFinite(v.duration) ? v.duration : 0,
      p: v.paused,
      r: v.playbackRate,
      e: v.ended,
      a: ad
    });
  }
  setInterval(send, 250);
  window.__kt = {
    cmd: function (op, x) {
      var v = vid();
      if (!v) return;
      if (op === 'play') { try { v.play(); } catch (e) {} }
      else if (op === 'pause') v.pause();
      else if (op === 'seek') v.currentTime = Math.max(0, x);
      else if (op === 'rate') v.playbackRate = x;
    }
  };
})();
''';

  InAppWebViewController? _c;
  final ValueNotifier<KState> _st = ValueNotifier<KState>(KState.zero);
  final ValueNotifier<double?> _drag = ValueNotifier<double?>(null);
  final ValueNotifier<int> _idx = ValueNotifier<int>(-1);
  final ScrollController _sc = ScrollController();

  bool _webLoading = true;
  bool _redirecting = false;
  DateTime _manualUntil = DateTime.fromMillisecondsSinceEpoch(0);

  List<LyricLine> _lines = const [];
  String? _plain;
  String _lyTitle = '';
  int _offset = 0;
  bool _lyLoading = true;
  String? _lyErr;

  @override
  void initState() {
    super.initState();
    WakelockPlus.enable();
    _idx.addListener(_onIdx);
    _loadLyrics();
  }

  @override
  void dispose() {
    _idx.removeListener(_onIdx);
    BgAudio.instance.release(_c);
    WakelockPlus.disable();
    _st.dispose();
    _drag.dispose();
    _idx.dispose();
    _sc.dispose();
    super.dispose();
  }

  // ---- Lời bài hát ----

  Future<void> _loadLyrics() async {
    setState(() {
      _lyLoading = true;
      _lyErr = null;
    });
    try {
      final saved = await KaraLyrics.load(widget.video.id);
      if (saved != null) {
        _apply(saved.cand, saved.offsetMs);
        return;
      }
      final c = await KaraLyrics.auto(widget.video.title, widget.video.seconds);
      if (!mounted) return;
      if (c == null) {
        setState(() {
          _lyLoading = false;
          _lines = const [];
          _plain = null;
          _lyTitle = '';
        });
        return;
      }
      _apply(c, 0);
      await KaraLyrics.save(widget.video.id, c, 0);
    } catch (e) {
      if (mounted) {
        setState(() {
          _lyLoading = false;
          _lyErr = 'Không tải được lời: $e';
        });
      }
    }
  }

  void _apply(LyricsCand c, int offset) {
    if (!mounted) return;
    final lines = c.hasSynced ? KaraLyrics.parse(c.synced!) : <LyricLine>[];
    setState(() {
      _lyLoading = false;
      _lyErr = null;
      _lines = lines;
      _plain = lines.isEmpty ? (c.plain ?? c.synced) : null;
      _lyTitle = c.artist.isEmpty ? c.title : '${c.title} - ${c.artist}';
      _offset = offset;
    });
    _idx.value = -1;
    _updateIdx(_st.value);
  }

  Future<void> _pickLyrics() async {
    final c = await showModalBottomSheet<LyricsCand>(
      context: context,
      isScrollControlled: true,
      backgroundColor: const Color(0xFF1C1C1C),
      builder: (_) => _LyricsPicker(
        initial: KaraLyrics.clean(widget.video.title),
        seconds: widget.video.seconds,
      ),
    );
    if (c == null || !mounted) return;
    _apply(c, 0);
    await KaraLyrics.save(widget.video.id, c, 0);
  }

  void _shift(int deltaMs) {
    setState(() => _offset += deltaMs);
    _updateIdx(_st.value);
    final id = widget.video.id;
    KaraLyrics.load(id).then((s) {
      if (s != null) KaraLyrics.save(id, s.cand, _offset);
    });
  }

  void _updateIdx(KState s) {
    if (_lines.isEmpty || s.ad) return;
    final x = (s.t * 1000).round() + _offset;
    var lo = 0, hi = _lines.length - 1, r = -1;
    while (lo <= hi) {
      final mid = (lo + hi) >> 1;
      if (_lines[mid].ms <= x) {
        r = mid;
        lo = mid + 1;
      } else {
        hi = mid - 1;
      }
    }
    if (r != _idx.value) _idx.value = r;
  }

  void _onIdx() {
    final i = _idx.value;
    if (i < 0 || !_sc.hasClients) return;
    if (DateTime.now().isBefore(_manualUntil)) return;
    final target = (i * _lineH).clamp(0.0, _sc.position.maxScrollExtent).toDouble();
    _sc.animateTo(target, duration: const Duration(milliseconds: 280), curve: Curves.easeOut);
  }

  // ---- Video ----

  void _onState(Map m) {
    final ns = KState(
      (m['t'] as num?)?.toDouble() ?? 0,
      (m['d'] as num?)?.toDouble() ?? 0,
      m['p'] != false,
      (m['r'] as num?)?.toDouble() ?? 1,
      m['e'] == true,
      m['a'] == true,
    );
    final o = _st.value;
    if ((ns.t - o.t).abs() < 0.15 &&
        ns.paused == o.paused &&
        ns.d == o.d &&
        ns.rate == o.rate &&
        ns.ended == o.ended &&
        ns.ad == o.ad) {
      return;
    }
    _st.value = ns;
    _updateIdx(ns);
  }

  void _cmd(String op, [num? v]) {
    _c?.evaluateJavascript(
        source: "window.__kt&&window.__kt.cmd('$op'${v == null ? '' : ',$v'})");
  }

  void _seekBy(double delta) {
    final s = _st.value;
    final to = (s.t + delta).clamp(0.0, s.d > 0 ? s.d : double.infinity).toDouble();
    _cmd('seek', to);
  }

  void _cycleRate() {
    final cur = _st.value.rate;
    var i = _rates.indexWhere((r) => (r - cur).abs() < 0.01);
    i = (i + 1) % _rates.length;
    _cmd('rate', _rates[i]);
  }

  NavigationActionPolicy _navPolicy(NavigationAction a) {
    final u = a.request.url;
    final h = u?.host ?? '';
    final ok = (u?.scheme == 'https' || u?.scheme == 'http' || u?.scheme == 'about') &&
        (hostUnder(h, 'youtube.com') ||
            hostUnder(h, 'google.com') ||
            hostUnder(h, 'gstatic.com') ||
            hostUnder(h, 'googlevideo.com') ||
            h.isEmpty);
    return ok ? NavigationActionPolicy.ALLOW : NavigationActionPolicy.CANCEL;
  }

  Widget _web() {
    final web = WebState.instance;
    return Stack(
      children: [
        Positioned.fill(
          key: const ValueKey('kp-webview'),
          child: ClipRect(
            child: Unzoomed(child: InAppWebView(
              initialUrlRequest:
                  URLRequest(url: WebUri('https://m.youtube.com/watch?v=${widget.video.id}')),
              initialSettings: YtJar.mark(InAppWebViewSettings(
                javaScriptEnabled: true,
                useHybridComposition: false,
                userAgent: _ua,
                allowBackgroundAudioPlaying: true,
                mediaPlaybackRequiresUserGesture: false,
                allowsInlineMediaPlayback: true,
                useShouldOverrideUrlLoading: true,
                supportMultipleWindows: false,
                supportZoom: false,
                builtInZoomControls: false,
                displayZoomControls: false,
                allowFileAccess: false,
                allowContentAccess: false,
                allowFileAccessFromFileURLs: false,
                allowUniversalAccessFromFileURLs: false,
                safeBrowsingEnabled: true,
                saveFormData: false,
              )),
              initialUserScripts: UnmodifiableListView([
                UserScript(
                  source: BgAudio.js,
                  injectionTime: UserScriptInjectionTime.AT_DOCUMENT_START,
                  forMainFrameOnly: false,
                ),
                if (web.adblock && web.youtubeAds)
                  UserScript(
                    source: AdBlock.youtubeScript,
                    injectionTime: UserScriptInjectionTime.AT_DOCUMENT_START,
                    forMainFrameOnly: true,
                  ),
                UserScript(
                  source: _bridge,
                  injectionTime: UserScriptInjectionTime.AT_DOCUMENT_END,
                  forMainFrameOnly: true,
                ),
              ]),
              onWebViewCreated: (c) {
                _c = c;
                BgAudio.instance.adopt(c);
                c.addJavaScriptHandler(
                  handlerName: 'kt',
                  callback: (args) {
                    if (args.isNotEmpty && args.first is Map) _onState(args.first as Map);
                    return null;
                  },
                );
              },
              onLoadStart: (c, u) {
                if (mounted && !_webLoading) setState(() => _webLoading = true);
              },
              onLoadStop: (c, u) {
                if (mounted && _webLoading) setState(() => _webLoading = false);
              },
              onUpdateVisitedHistory: (c, url, isReload) {
                // YouTube tự chuyển sang video gợi ý khi hết bài: kéo về đúng bài đang xem.
                final u = Uri.tryParse('${url ?? ''}');
                final v = u?.queryParameters['v'];
                if (u != null &&
                    u.path == '/watch' &&
                    v != null &&
                    v != widget.video.id &&
                    !_redirecting) {
                  _redirecting = true;
                  c
                      .loadUrl(
                          urlRequest: URLRequest(
                              url: WebUri('https://m.youtube.com/watch?v=${widget.video.id}')))
                      .whenComplete(() => _redirecting = false);
                }
              },
              onConsoleMessage: (c, m) {
                if (m.message.startsWith(BgAudio.prefix)) {
                  BgAudio.instance.onMessage(c, m.message);
                }
              },
              shouldOverrideUrlLoading: (c, a) async => _navPolicy(a),
              onCreateWindow: (c, a) async => false,
              onPermissionRequest: (c, r) async => PermissionResponse(
                  resources: r.resources, action: PermissionResponseAction.DENY),
            )),
          ),
        ),
        if (_webLoading)
          const Positioned.fill(
            key: ValueKey('kp-wait'),
            child: IgnorePointer(
              child: ColoredBox(
                color: Colors.black,
                child: Center(child: CircularProgressIndicator(color: Colors.white)),
              ),
            ),
          ),
      ],
    );
  }

  // ---- Giao diện ----

  Widget _topBar() {
    return Row(
      children: [
        IconButton(
          color: Colors.white,
          onPressed: () => Navigator.of(context).maybePop(),
          icon: const PhosphorIcon(PhosphorIconsDuotone.arrowLeft),
        ),
        Expanded(
          child: Text(widget.video.title,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(color: Colors.white, fontSize: 14)),
        ),
        const SizedBox(width: 8),
      ],
    );
  }

  Widget _controls() {
    return ValueListenableBuilder<KState>(
      valueListenable: _st,
      builder: (context, s, _) {
        final d = s.d > 0 ? s.d : 1.0;
        return Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Row(
              children: [
                const SizedBox(width: 12),
                Text(_fmt(s.t), style: const TextStyle(color: Colors.white, fontSize: 12)),
                Expanded(
                  child: SliderTheme(
                    data: SliderTheme.of(context).copyWith(
                      trackHeight: 3,
                      thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 6),
                      overlayShape: const RoundSliderOverlayShape(overlayRadius: 12),
                    ),
                    child: ValueListenableBuilder<double?>(
                      valueListenable: _drag,
                      builder: (context, drag, _) => Slider(
                        value: (drag ?? s.t).clamp(0.0, d).toDouble(),
                        max: d,
                        onChanged: (x) => _drag.value = x,
                        onChangeEnd: (x) {
                          _drag.value = null;
                          _cmd('seek', x);
                        },
                      ),
                    ),
                  ),
                ),
                Text(_fmt(s.d), style: const TextStyle(color: Colors.white, fontSize: 12)),
                const SizedBox(width: 12),
              ],
            ),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceEvenly,
              children: [
                IconButton(
                  color: Colors.white,
                  iconSize: 28,
                  onPressed: () => _seekBy(-10),
                  icon: const LuxSkipIcon(forward: false),
                ),
                IconButton(
                  color: Colors.white,
                  iconSize: 40,
                  onPressed: () => _cmd(s.paused ? 'play' : 'pause'),
                  icon: PhosphorIcon(s.paused
                      ? PhosphorIconsDuotone.playCircle
                      : PhosphorIconsDuotone.pauseCircle),
                ),
                IconButton(
                  color: Colors.white,
                  iconSize: 28,
                  onPressed: () => _seekBy(10),
                  icon: const LuxSkipIcon(forward: true),
                ),
                TextButton(
                  onPressed: _cycleRate,
                  child: Text('${s.rate}x',
                      style: const TextStyle(color: Colors.white, fontSize: 14)),
                ),
              ],
            ),
          ],
        );
      },
    );
  }

  Widget _lyHeader() {
    final synced = _lines.isNotEmpty;
    return Padding(
      padding: const EdgeInsets.fromLTRB(14, 4, 4, 0),
      child: Row(
        children: [
          Expanded(
            child: Text(_lyTitle.isEmpty ? 'Lời bài hát' : _lyTitle,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(color: Color(0xFFAAAAAA), fontSize: 12)),
          ),
          if (synced) ...[
            IconButton(
              visualDensity: VisualDensity.compact,
              color: Colors.white,
              tooltip: 'Lời chậm lại 0,5 giây',
              onPressed: () => _shift(-500),
              icon: const PhosphorIcon(PhosphorIconsDuotone.minusCircle, size: 20),
            ),
            Text('${_offset >= 0 ? '+' : ''}${(_offset / 1000).toStringAsFixed(1)}s',
                style: const TextStyle(color: Colors.white, fontSize: 12)),
            IconButton(
              visualDensity: VisualDensity.compact,
              color: Colors.white,
              tooltip: 'Lời nhanh lên 0,5 giây',
              onPressed: () => _shift(500),
              icon: const PhosphorIcon(PhosphorIconsDuotone.plusCircle, size: 20),
            ),
          ],
          TextButton(onPressed: _pickLyrics, child: const Text('Đổi lời')),
        ],
      ),
    );
  }

  Widget _lyBody() {
    if (_lyLoading) {
      return const Center(
          key: ValueKey('ly-load'), child: CircularProgressIndicator(color: Colors.white));
    }
    if (_lines.isNotEmpty) {
      return LayoutBuilder(
        key: const ValueKey('ly-synced'),
        builder: (context, box) {
          final pad = math.max(0.0, box.maxHeight / 2 - _lineH / 2);
          return NotificationListener<ScrollStartNotification>(
            onNotification: (n) {
              if (n.dragDetails != null) {
                _manualUntil = DateTime.now().add(const Duration(seconds: 3));
              }
              return false;
            },
            child: ValueListenableBuilder<int>(
              valueListenable: _idx,
              builder: (context, cur, _) => ListView.builder(
                controller: _sc,
                itemExtent: _lineH,
                padding: EdgeInsets.symmetric(vertical: pad),
                itemCount: _lines.length,
                itemBuilder: (context, i) {
                  final on = i == cur;
                  return GestureDetector(
                    key: ValueKey('ly-$i'),
                    behavior: HitTestBehavior.opaque,
                    onTap: () => _cmd('seek', math.max(0, (_lines[i].ms - _offset) / 1000)),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 18),
                      child: Align(
                        alignment: Alignment.centerLeft,
                        child: Text(
                          _lines[i].text,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            color: on ? Colors.white : const Color(0xFF777777),
                            fontSize: on ? 19 : 16,
                            fontWeight: on ? FontWeight.w700 : FontWeight.w400,
                          ),
                        ),
                      ),
                    ),
                  );
                },
              ),
            ),
          );
        },
      );
    }
    if (_plain != null && _plain!.trim().isNotEmpty) {
      return SingleChildScrollView(
        key: const ValueKey('ly-plain'),
        padding: const EdgeInsets.fromLTRB(18, 8, 18, 24),
        child: Text(_plain!,
            style: const TextStyle(color: Color(0xFFCCCCCC), fontSize: 16, height: 1.5)),
      );
    }
    return Center(
      key: const ValueKey('ly-none'),
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(_lyErr ?? 'Chưa tìm thấy lời cho bài này.',
                textAlign: TextAlign.center, style: const TextStyle(color: Color(0xFFAAAAAA))),
            const SizedBox(height: 10),
            Wrap(
              spacing: 8,
              children: [
                FilledButton(onPressed: _loadLyrics, child: const Text('Thử lại')),
                OutlinedButton(onPressed: _pickLyrics, child: const Text('Tìm lời khác')),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _lyrics() {
    return Column(
      children: [
        _lyHeader(),
        // Dòng báo quảng cáo luôn có mặt (rỗng khi không có) để phần lời bên dưới không bị dựng lại.
        ValueListenableBuilder<KState>(
          valueListenable: _st,
          builder: (context, s, _) => s.ad
              ? const Padding(
                  padding: EdgeInsets.symmetric(vertical: 2),
                  child: Text('Đang chạy quảng cáo, lời tạm dừng.',
                      style: TextStyle(color: Color(0xFFE0A030), fontSize: 12)),
                )
              : const SizedBox.shrink(),
        ),
        Expanded(child: _lyBody()),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFF0F0F0F),
      body: SafeArea(
        child: LayoutBuilder(
          builder: (context, cs) {
            final w = cs.maxWidth, h = cs.maxHeight;
            final land = w > h;
            const topH = 48.0, ctlH = 104.0;
            final vw = land ? w * 0.55 : w;
            var vh = vw * 9 / 16;
            if (land && vh > h - topH - ctlH) vh = math.max(0.0, h - topH - ctlH);
            final lyRect = land
                ? Rect.fromLTWH(vw, 0, w - vw, h)
                : Rect.fromLTWH(0, topH + vh + ctlH, w, math.max(0.0, h - topH - vh - ctlH));
            // Mọi lớp luôn có mặt, có khóa riêng và chỉ đổi vị trí: đổi chiều máy không làm nạp lại video.
            return Stack(
              children: [
                Positioned.fromRect(
                    key: const ValueKey('kp-top'),
                    rect: Rect.fromLTWH(0, 0, vw, topH),
                    child: _topBar()),
                Positioned.fromRect(
                    key: const ValueKey('kp-web'),
                    rect: Rect.fromLTWH(0, topH, vw, vh),
                    child: _web()),
                Positioned.fromRect(
                    key: const ValueKey('kp-ctl'),
                    rect: Rect.fromLTWH(0, topH + vh, vw, ctlH),
                    child: _controls()),
                Positioned.fromRect(key: const ValueKey('kp-ly'), rect: lyRect, child: _lyrics()),
              ],
            );
          },
        ),
      ),
    );
  }
}

/// Bảng chọn lời khác: ô tìm và danh sách bản lời của lrclib.net.
class _LyricsPicker extends StatefulWidget {
  const _LyricsPicker({required this.initial, required this.seconds});
  final String initial;
  final int seconds;

  @override
  State<_LyricsPicker> createState() => _LyricsPickerState();
}

class _LyricsPickerState extends State<_LyricsPicker> {
  late final TextEditingController _q = TextEditingController(text: widget.initial);
  List<LyricsCand> _list = const [];
  bool _loading = false;
  String? _err;

  @override
  void initState() {
    super.initState();
    _go();
  }

  @override
  void dispose() {
    _q.dispose();
    super.dispose();
  }

  Future<void> _go() async {
    final t = _q.text.trim();
    if (t.isEmpty) return;
    setState(() {
      _loading = true;
      _err = null;
    });
    try {
      final r = await KaraLyrics.search(t);
      if (!mounted) return;
      setState(() {
        _list = r;
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _err = 'Không tìm được: $e';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final inset = MediaQuery.of(context).viewInsets.bottom;
    return Padding(
      padding: EdgeInsets.only(bottom: inset),
      child: SizedBox(
        height: MediaQuery.of(context).size.height * 0.7,
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(14, 14, 14, 8),
              child: TextField(
                controller: _q,
                textInputAction: TextInputAction.search,
                style: const TextStyle(color: Colors.white),
                cursorColor: Colors.white,
                onSubmitted: (_) => _go(),
                decoration: InputDecoration(
                  hintText: 'Tên bài hát, ca sĩ',
                  hintStyle: const TextStyle(color: Color(0xFF888888)),
                  filled: true,
                  fillColor: const Color(0xFF272727),
                  suffixIcon: IconButton(
                    color: Colors.white,
                    onPressed: _go,
                    icon: const PhosphorIcon(PhosphorIconsDuotone.magnifyingGlass),
                  ),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                    borderSide: BorderSide.none,
                  ),
                ),
              ),
            ),
            Expanded(
              child: _loading
                  ? const Center(child: CircularProgressIndicator(color: Colors.white))
                  : _err != null
                      ? Center(
                          child: Text(_err!, style: const TextStyle(color: Colors.white)))
                      : _list.isEmpty
                          ? const Center(
                              child: Text('Không có kết quả.',
                                  style: TextStyle(color: Color(0xFFAAAAAA))))
                          : ListView.builder(
                              itemCount: _list.length,
                              itemBuilder: (context, i) {
                                final c = _list[i];
                                final tag = c.hasSynced ? 'có thời gian' : 'không có thời gian';
                                return ListTile(
                                  key: ValueKey('lc-${c.id}'),
                                  title: Text(c.title,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: const TextStyle(color: Colors.white)),
                                  subtitle: Text(
                                      '${c.artist} · ${_fmt(c.duration.toDouble())} · $tag',
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: const TextStyle(color: Color(0xFFAAAAAA))),
                                  onTap: () => Navigator.of(context).pop(c),
                                );
                              },
                            ),
            ),
          ],
        ),
      ),
    );
  }
}
