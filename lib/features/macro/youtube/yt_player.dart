import 'dart:async';
import 'dart:collection';

import 'package:flutter/material.dart';
import 'package:flutter_inappwebview/flutter_inappwebview.dart';
import 'package:phosphor_flutter/phosphor_flutter.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../../core/bg_audio.dart';
import '../../../core/widgets/floating_nav.dart' show NavController;
import '../../../core/widgets/mini_disc.dart';
import '../../web/adblock.dart';
import '../../web/web_state.dart';
import '../macro_mini.dart';
import 'yt_fast.dart';
import 'yt_tools.dart';
import 'youtube_view.dart' show YouTubeView;

/// Video YouTube xem gần nhất (hiện ở trang chủ).
class YtLast {
  static final ValueNotifier<({String id, String title})?> v =
      ValueNotifier<({String id, String title})?>(null);

  static Future<void> load() async {
    try {
      final p = await SharedPreferences.getInstance();
      final id = p.getString('yt_last_id') ?? '';
      if (id.isNotEmpty) v.value = (id: id, title: p.getString('yt_last_t') ?? '');
    } catch (_) {}
  }

  static Future<void> save(String id, String title) async {
    if (id.isEmpty) return;
    final keep = v.value;
    final t = title.isNotEmpty ? title : (keep != null && keep.id == id ? keep.title : '');
    v.value = (id: id, title: t);
    try {
      final p = await SharedPreferences.getInstance();
      await p.setString('yt_last_id', id);
      await p.setString('yt_last_t', t);
    } catch (_) {}
  }
}

/// Tình trạng video báo về từ trang (khoảng 3 lần mỗi giây).
class YtSt {
  const YtSt(this.t, this.d, this.paused, this.ad);
  final double t;
  final double d;
  final bool paused;
  final bool ad;
}

/// Trình phát YouTube riêng: trang xem video nằm trong một WebView riêng, nổi trên cả app.
/// Mở lớn thì xem như YouTube thường; kéo xuống thì thu nhỏ đi theo ngón tay, video vẫn phát liền,
/// còn trang YouTube phía sau tiếp tục lướt được.
class YtPlayer extends ChangeNotifier {
  YtPlayer._() {
    full.addListener(_syncDock);
  }

  void _syncDock() => NavController.playerFull.value = active && full.value;

  /// Khoảng trống (px) giữa mép trên trang và hình video thật, đo trong trang; xích trang lên đúng chừng đó.
  final ValueNotifier<double> gap = ValueNotifier<double>(0);
  static final YtPlayer instance = YtPlayer._();

  /// UA điện thoại theo đúng phiên bản WebView của máy (xem YtFast).
  static String get ua => YtFast.mobileUa;

  bool active = false;
  String id = '';
  String startUrl = '';
  InAppWebViewController? ctrl;
  bool miniCss = false;
  final ValueNotifier<String> title = ValueNotifier<String>('');
  final ValueNotifier<bool> full = ValueNotifier<bool>(true);
  final ValueNotifier<YtSt> st = ValueNotifier<YtSt>(const YtSt(0, 0, true, false));
  final ValueNotifier<String> note = ValueNotifier<String>('');
  Timer? _noteT;

  /// Mở video [vid]. Đang có video nào đó thì đổi sang video mới và mở lớn.
  void open(String vid, String t) {
    if (vid.isEmpty) return;
    YtLast.save(vid, t);
    if (MacroMini.instance.active) MacroMini.instance.close();
    final url = 'https://m.youtube.com/watch?v=$vid';
    if (active) {
      if (vid != id) {
        id = vid;
        if (t.isNotEmpty) title.value = t;
        YtDub.i.stop();
        // Mở lớn xong rồi mới tải video mới, để hiệu ứng không bị giật vì trang đang tải.
        Timer(const Duration(milliseconds: 320), () {
          if (active && id == vid) {
            ctrl?.loadUrl(urlRequest: URLRequest(url: WebUri(url)));
          }
        });
      }
      full.value = true;
      return;
    }
    id = vid;
    title.value = t;
    startUrl = url;
    miniCss = false;
    full.value = true;
    st.value = const YtSt(0, 0, true, false);
    active = true;
    _syncDock();
    notifyListeners();
  }

  void collapse() {
    if (active) full.value = false;
  }

  /// Nút Back của máy: đang mở lớn thì thu nhỏ. true nếu đã xử lý.
  bool onBack() {
    if (active && full.value) {
      full.value = false;
      return true;
    }
    return false;
  }

  Future<void> close() async {
    if (!active) return;
    final c = ctrl;
    active = false;
    ctrl = null;
    id = '';
    full.value = true;
    _syncDock();
    miniCss = false;
    await YtDub.i.stop();
    BgAudio.instance.release(c);
    try {
      await c?.evaluateJavascript(
          source:
              "window.__ytpAllow=Date.now();document.querySelectorAll('video,audio').forEach(function(v){try{v.pause();}catch(e){}})");
    } catch (_) {}
    notifyListeners();
  }

  void cmd(String op) {
    ctrl?.evaluateJavascript(source: "window.__ytp&&window.__ytp.cmd('$op')");
  }

  void setMiniCss(bool on) {
    miniCss = on;
    ctrl?.evaluateJavascript(source: 'window.__ytp&&window.__ytp.mini($on)');
  }

  /// Dòng báo ngắn hiện ngay trong khung trình phát (thanh thông báo của app nằm dưới khung này).
  void say(String m) {
    note.value = m;
    _noteT?.cancel();
    _noteT = Timer(const Duration(seconds: 4), () => note.value = '');
  }

  // Cô lập khung video khi thu nhỏ; báo tình trạng về app; chặn trang cuộn khi kéo xuống trên video.
  static const String js = r'''
(function () {
  if (window.__ytp) return;
  document.documentElement.classList.add('cw-yt');
  var st = document.createElement('style');
  st.textContent =
    'html.cw-yt ytm-mobile-topbar-renderer,html.cw-yt ytm-pivot-bar-renderer,html.cw-yt .pivot-bar,html.cw-yt #masthead-container{display:none !important}' +
    'html.cw-yt body{padding-top:0 !important}' +
    '*{-webkit-tap-highlight-color:transparent !important}';
  (document.head || document.documentElement).appendChild(st);
  function vid() { return document.querySelector('video'); }
  function mini() { return document.documentElement.classList.contains('cw-mini'); }
  // Khi đang thu nhỏ, mọi lệnh dừng không phải do bạn bấm nút của app đều bị chặn (và cho phát lại).
  function allowed() { return Date.now() - (window.__ytpAllow || 0) < 1500; }
  var blocked = 0, lastRep = 0;
  function report(why) {
    blocked++;
    var h = window.flutter_inappwebview, n = Date.now();
    if (!h || !h.callHandler || n - lastRep < 3000) return;
    lastRep = n;
    h.callHandler('ytw', 'Bị dừng ngoài ý muốn (lần ' + blocked + '): ' + why);
  }
  try {
    var mp = HTMLMediaElement.prototype, np = mp.pause;
    mp.pause = function () {
      if (mini() && !allowed() && !this.ended) {
        var st = '';
        try { st = String(new Error().stack || '').split('\n').slice(2, 4).join(' ').replace(/https?:\/\/[^ )]*\//g, '').slice(0, 110); } catch (e) {}
        report('trang gọi pause ' + st);
        return;
      }
      return np.apply(this, arguments);
    };
  } catch (e) {}
  document.addEventListener('pause', function (e) {
    var v = e.target;
    if (!v || v.tagName !== 'VIDEO' || !mini() || allowed() || v.ended) return;
    report('hệ thống tự dừng');
    setTimeout(function () { try { var p = v.play(); if (p && p.catch) p.catch(function () {}); } catch (x) {} }, 50);
  }, true);
  var tries = 0;
  var starter = setInterval(function () {
    var v = vid();
    if (v && v.paused && !v.ended && tries < 8) { try { v.play(); } catch (e) {} }
    if (++tries > 40) clearInterval(starter);
  }, 500);
  setInterval(function () {
    var v = vid();
    var h = window.flutter_inappwebview;
    if (!v || !h || !h.callHandler) return;
    var ad = !!document.querySelector('.ad-showing,.ad-interrupting');
    // Khoảng trống phía trên hình thật của video (trang có đệm/viền đen): để app xích trang lên cho khớp.
    var g = -1;
    try {
      if ((window.scrollY || 0) < 2 && v.videoWidth > 0) {
        if (v.videoHeight > v.videoWidth) g = 0;
        else {
          var r = v.getBoundingClientRect();
          var dh = Math.min(r.height, r.width * v.videoHeight / v.videoWidth);
          g = r.top + (r.height - dh) / 2;
        }
      }
    } catch (e) {}
    h.callHandler('yts', { t: v.currentTime || 0, d: isFinite(v.duration) ? v.duration : 0, p: v.paused, a: ad, g: g });
  }, 300);
  var zone = false, dec = 0, sx = 0, sy = 0;
  document.addEventListener('touchstart', function (e) {
    zone = false; dec = 0;
    if (document.documentElement.classList.contains('cw-mini') || e.touches.length !== 1) return;
    var v = vid();
    if (!v) return;
    var r = v.getBoundingClientRect(), t = e.touches[0];
    if (t.clientY >= r.top && t.clientY <= r.bottom) { zone = true; sx = t.clientX; sy = t.clientY; }
  }, { passive: true, capture: true });
  document.addEventListener('touchmove', function (e) {
    if (!zone) return;
    var t = e.touches[0], dx = t.clientX - sx, dy = t.clientY - sy;
    if (!dec) {
      if (Math.abs(dy) < 6 && Math.abs(dx) < 6) return;
      dec = (dy > 0 && dy > Math.abs(dx) * 1.2) ? 1 : 2;
    }
    if (dec === 1 && e.cancelable) e.preventDefault();
  }, { passive: false, capture: true });
  window.__ytp = {
    cmd: function (op) {
      var v = vid();
      if (!v) return;
      if (op === 'toggle') { window.__ytpAllow = Date.now(); if (v.paused) { try { v.play(); } catch (e) {} } else v.pause(); }
    },
    mini: function (on) {
      document.documentElement.classList.toggle('cw-mini', !!on);
      if (on) { try { window.scrollTo(0, 0); } catch (e) {} }
    }
  };
})();
''';

  /// Luôn bật tiếng khi mở video xem/Shorts: YouTube bản điện thoại hay tự phát tắt tiếng
  /// hoặc nhớ mức âm lượng thấp (do lồng tiếng đặt 12%). Chỉ sửa trong 8 giây đầu của mỗi video.
  static const String unmuteJs = r'''
(function(){
  if (window.__ytUnm) return; window.__ytUnm = 1;
  try {
    var o = JSON.stringify({volume: 100, muted: false});
    var now = Date.now();
    localStorage.setItem('yt-player-volume',
      JSON.stringify({data: o, expiration: now + 2592000000, creation: now}));
  } catch (e) {}
  var until = 0;
  function watching() {
    var p = location.pathname || '';
    return p.indexOf('/watch') === 0 || p.indexOf('/shorts') === 0;
  }
  function fix(v) {
    if (!v || v.tagName !== 'VIDEO' || !watching() || Date.now() > until) return;
    if (v.muted) v.muted = false;
    if (v.volume < 0.2 && v.volume !== 0.12) v.volume = 1;
  }
  function arm(e) {
    var v = e.target;
    if (!v || v.tagName !== 'VIDEO' || !watching()) return;
    until = Date.now() + 8000;
    fix(v);
  }
  document.addEventListener('loadstart', arm, true);
  document.addEventListener('playing', function (e) { fix(e.target); }, true);
  document.addEventListener('volumechange', function (e) { fix(e.target); }, true);
})();
''';

  // Trang YouTube (danh sách): bấm vào video thì mở trình phát riêng thay vì mở ngay trong trang.
  static const String openJs = r'''
(function () {
  if (window.__ytOpen) return;
  window.__ytOpen = 1;
  function idOf(h) {
    try {
      var u = new URL(h, location.href);
      if (u.pathname === '/watch') return u.searchParams.get('v') || '';
      var m = u.pathname.match(/^\/shorts\/([A-Za-z0-9_-]{11})\/?$/);
      if (m) return m[1];
      if (u.hostname === 'youtu.be') return u.pathname.slice(1);
    } catch (e) {}
    return '';
  }
  document.addEventListener('click', function (e) {
    var a = e.target && e.target.closest ? e.target.closest('a[href]') : null;
    if (!a) return;
    var id = idOf(a.href);
    if (!id) return;
    e.preventDefault(); e.stopPropagation(); e.stopImmediatePropagation();
    var t = (a.getAttribute('aria-label') || a.title || '').trim().slice(0, 150);
    var h = window.flutter_inappwebview;
    if (h && h.callHandler) h.callHandler('ytOpen', id, t);
  }, true);
})();
''';
}

/// Đặt trong builder của MaterialApp, trên mọi màn hình.
class YtPlayerHost extends StatelessWidget {
  const YtPlayerHost({super.key});

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: YtPlayer.instance,
      builder: (context, _) => YtPlayer.instance.active
          // Navigator riêng nằm cùng lớp với trình phát: bảng chọn (lưu, tải) hiện đè lên video mà không cần thu nhỏ.
          ? Navigator(onGenerateRoute: (_) => _StageRoute())
          : const SizedBox.shrink(),
    );
  }
}

/// Tuyến không có lớp chắn chạm: trình phát vẫn cho chạm xuyên xuống app phía dưới, còn bảng chọn đẩy lên sẽ nằm trên cùng.
class _StageRoute extends OverlayRoute<void> {
  @override
  Iterable<OverlayEntry> createOverlayEntries() =>
      [OverlayEntry(builder: (_) => const _YtStage(), opaque: false)];
}

class _YtStage extends StatefulWidget {
  const _YtStage();

  @override
  State<_YtStage> createState() => _YtStageState();
}

class _YtStageState extends State<_YtStage> with TickerProviderStateMixin {
  static const double _mw = 200, _mh = 113, _bar = 48;
  final YtPlayer _p = YtPlayer.instance;
  late final AnimationController _a;
  // Cất vào cạnh màn hình: 0 = đang hiện, 1 = đã cất, chỉ còn mũi tên.
  late final AnimationController _d;
  int _dockSide = 0;
  Offset _mini = Offset.zero;
  bool _init = false;
  // Kéo xuống để thu nhỏ (khi đang mở lớn).
  int? _pid;
  Offset _sum = Offset.zero;
  bool _dragging = false;
  double _lastDy = 0;

  // Thanh YouTube ở đáy khi xem lớn: lướt xuống thì ẩn, lướt lên thì hiện lại.
  final ValueNotifier<bool> _barOn = ValueNotifier<bool>(true);
  double _lastScrollY = 0;

  void _onScroll(int y) {
    final d = y - _lastScrollY;
    _lastScrollY = y.toDouble();
    if (d > 8 && y > 60) {
      if (_barOn.value) _barOn.value = false;
    } else if (d < -8 || y <= 60) {
      if (!_barOn.value) _barOn.value = true;
    }
  }

  void _onGap() {
    if (mounted) setState(() {});
  }

  @override
  void initState() {
    _p.gap.addListener(_onGap);
    super.initState();
    _a = AnimationController(
        vsync: this, duration: const Duration(milliseconds: 260), value: 0.0);
    _a.addListener(_cssCheck);
    _d = AnimationController(
        vsync: this, duration: const Duration(milliseconds: 220));
    _d.addStatusListener((st) {
      if (st == AnimationStatus.dismissed && _dockSide != 0 && mounted) {
        setState(() => _dockSide = 0);
      }
    });
    _p.full.addListener(_onFull);
    // Mở lên có chuyển động thay vì hiện phụp; tấm ảnh bìa che tới khi video sẵn sàng.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _a.animateTo(1.0, curve: Curves.easeOutCubic);
    });
    _coverT = Timer(const Duration(seconds: 6), () {
      if (mounted) setState(() => _coverOff = true);
    });
  }

  Timer? _coverT;
  bool _coverOff = false;
  // Tạo khung trang một lần: kéo thu nhỏ / phóng to chỉ dịch và co nó, không dựng lại mỗi khung hình.
  Widget? _webW;

  @override
  void dispose() {
    _coverT?.cancel();
    _p.gap.removeListener(_onGap);
    _barOn.dispose();
    _p.full.removeListener(_onFull);
    _a.dispose();
    _d.dispose();
    super.dispose();
  }

  void _cssCheck() {
    final mini = _a.value < 0.999;
    if (mini != _p.miniCss) _p.setMiniCss(mini);
  }

  void _onFull() {
    if (_p.full.value && _dockSide != 0) {
      // Mở lớn (bấm video khác, v.v.) thì đưa cửa sổ ra khỏi cạnh ngay.
      _d.value = 0;
      _dockSide = 0;
    }
    if (_dragging) return;
    _a.animateTo(_p.full.value ? 1.0 : 0.0, curve: Curves.easeOutCubic);
  }

  void _settle(bool full) {
    _p.full.value = full;
    _a.animateTo(full ? 1.0 : 0.0, curve: Curves.easeOutCubic);
  }

  void _down(PointerDownEvent e) {
    _pid = e.pointer;
    _sum = Offset.zero;
    _dragging = false;
    _lastDy = 0;
  }

  void _moveFull(PointerMoveEvent e, double h) {
    if (e.pointer != _pid) return;
    _sum += e.delta;
    _lastDy = e.delta.dy;
    if (!_dragging) {
      if (_sum.dy > 14 && _sum.dy > _sum.dx.abs() * 1.2) {
        _dragging = true;
        _a.stop();
      } else if (_sum.dx.abs() > 18 || _sum.dy < -14) {
        _pid = null;
        return;
      } else {
        return;
      }
    }
    _a.value = (1 - _sum.dy / (h * 0.5)).clamp(0.0, 1.0).toDouble();
  }

  void _upFull() {
    final was = _dragging;
    _dragging = false;
    _pid = null;
    if (!was) return;
    _settle(!(_a.value < 0.72 || _lastDy > 8));
  }

  void _moveMini(PointerMoveEvent e, Size size, EdgeInsets pad) {
    if (_a.value > 0.05) return;
    setState(() {
      _mini = Offset(
        (_mini.dx + e.delta.dx)
            .clamp(-_mw * 0.7, size.width - _mw * 0.3)
            .toDouble(),
        (_mini.dy + e.delta.dy).clamp(pad.top, size.height - _mh - 8).toDouble(),
      );
    });
  }

  // Thả tay: kéo ra quá nửa cạnh trái/phải thì cất lại, chỉ còn mũi tên; không thì nằm gọn trong màn hình.
  void _endMini(Size size) {
    if (_a.value > 0.05 || _dockSide != 0) return;
    if (_mini.dx < -_mw * 0.4) {
      setState(() => _dockSide = -1);
      _d.forward();
    } else if (_mini.dx > size.width - _mw * 0.6) {
      setState(() => _dockSide = 1);
      _d.forward();
    } else {
      setState(() {
        _mini = Offset(
            _mini.dx.clamp(0.0, size.width - _mw).toDouble(), _mini.dy);
      });
    }
  }

  void _undock(Size size) {
    if (_dockSide == 0) return;
    setState(() {
      _mini = Offset(
          _dockSide < 0 ? 12.0 : size.width - _mw - 12.0, _mini.dy);
    });
    _d.reverse();
  }

  Future<void> _save() async {
    if (!mounted) return;
    await YtTools.saveSheet(context, _p.id, _p.title.value);
  }

  Future<void> _download() async {
    if (!mounted) return;
    await YtTools.download(context, _p.id, _p.title.value);
  }

  Widget _web() {
    final web = WebState.instance;
    return InAppWebView(
      key: const ValueKey('ytp-webview'),
      initialUrlRequest: URLRequest(url: WebUri(_p.startUrl)),
      initialSettings: InAppWebViewSettings(
        javaScriptEnabled: true,
        useHybridComposition: false,
        transparentBackground: true,
        userAgent: YtPlayer.ua,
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
      ),
      initialUserScripts: UnmodifiableListView([
        // Phải chạy trước mã của trang: YouTube chỉ chọn luồng H.264 (giải mã bằng phần cứng, mượt hơn VP9/AV1).
        if (YtFast.h264)
          UserScript(
            source: YtFast.h264Js,
            injectionTime: UserScriptInjectionTime.AT_DOCUMENT_START,
            forMainFrameOnly: true,
          ),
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
          source: YtPlayer.js,
          injectionTime: UserScriptInjectionTime.AT_DOCUMENT_START,
          forMainFrameOnly: true,
        ),
        UserScript(
          source: YtPlayer.unmuteJs,
          injectionTime: UserScriptInjectionTime.AT_DOCUMENT_START,
          forMainFrameOnly: true,
        ),
      ]),
      onWebViewCreated: (c) {
        _p.ctrl = c;
        BgAudio.instance.adopt(c);
        c.addJavaScriptHandler(
          handlerName: 'ytw',
          callback: (args) {
            if (args.isNotEmpty) _p.say('${args.first}');
            return null;
          },
        );
        c.addJavaScriptHandler(
          handlerName: 'yts',
          callback: (args) {
            if (args.isNotEmpty && args.first is Map) {
              final m = args.first as Map;
              final n = YtSt(
                (m['t'] as num?)?.toDouble() ?? 0,
                (m['d'] as num?)?.toDouble() ?? 0,
                m['p'] != false,
                m['a'] == true,
              );
              final gv = (m['g'] as num?)?.toDouble();
              if (gv != null && gv >= 0 && gv <= 220) {
                final rg = gv < 1 ? 0.0 : gv.roundToDouble();
                if ((rg - _p.gap.value).abs() >= 1) _p.gap.value = rg;
              }
              final o = _p.st.value;
              if ((n.t - o.t).abs() >= 0.25 ||
                  n.paused != o.paused ||
                  n.d != o.d ||
                  n.ad != o.ad) {
                _p.st.value = n;
              }
            }
            return null;
          },
        );
      },
      onScrollChanged: (c, x, y) => _onScroll(y),
      onLoadStop: (c, u) async {
        _p.setMiniCss(_p.miniCss);
        try {
          final t = (await c.getTitle() ?? '')
              .replaceAll(RegExp(r'\s*-\s*YouTube\s*$'), '')
              .trim();
          if (t.isNotEmpty && t != 'YouTube') {
            _p.title.value = t;
            YtLast.save(_p.id, t);
          }
        } catch (_) {}
      },
      onUpdateVisitedHistory: (c, url, _) {
        final u = Uri.tryParse('${url ?? ''}');
        final v = u?.queryParameters['v'];
        if (u != null && u.path == '/watch' && v != null && v != _p.id) {
          _p.id = v;
          if (YtDub.i.on && v != YtDub.i.videoId) YtDub.i.stop();
        }
      },
      onConsoleMessage: (c, m) {
        if (m.message.startsWith(BgAudio.prefix)) {
          BgAudio.instance.onMessage(c, m.message);
        }
      },
      shouldOverrideUrlLoading: (c, a) async {
        final u = a.request.url;
        final h = u?.host ?? '';
        final ok = (u?.scheme == 'https' || u?.scheme == 'http' || u?.scheme == 'about') &&
            (h.endsWith('youtube.com') ||
                h.endsWith('google.com') ||
                h.endsWith('gstatic.com') ||
                h.endsWith('googlevideo.com') ||
                h.isEmpty);
        return ok ? NavigationActionPolicy.ALLOW : NavigationActionPolicy.CANCEL;
      },
      onCreateWindow: (c, a) async => false,
      onPermissionRequest: (c, r) async =>
          PermissionResponse(resources: r.resources, action: PermissionResponseAction.DENY),
    );
  }

  Widget _topBar() {
    // Không dùng IconButton: giao diện chung tô nền kính cho nó nên ra vòng tròn trắng.
    Widget ib(PhosphorDuotoneIconData ic, VoidCallback f, {Color? color}) => GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: f,
          child: SizedBox(
            width: 42,
            height: 42,
            child: PhosphorIcon(ic, size: 24, color: color ?? Colors.white),
          ),
        );
    return Row(
      children: [
        ib(PhosphorIconsDuotone.caretDown, () => _settle(false)),
        Expanded(
          child: ValueListenableBuilder<String>(
            valueListenable: _p.title,
            builder: (context, t, _) => Text(
              t.isEmpty ? 'YouTube' : t,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(color: Colors.white, fontSize: 13),
            ),
          ),
        ),
        ListenableBuilder(
          listenable: YtDub.i,
          builder: (context, _) => YtDub.i.busy
              ? const SizedBox(
                  width: 40,
                  height: 40,
                  child: Padding(
                    padding: EdgeInsets.all(11),
                    child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                  ),
                )
              : ib(PhosphorIconsDuotone.userSound,
                  () => YtTools.toggleDub(context, _p.ctrl, _p.id, say: _p.say),
                  color: YtDub.i.on ? const Color(0xFF6EA8FF) : null),
        ),
        ib(PhosphorIconsDuotone.bookmarkSimple, _save),
        ib(PhosphorIconsDuotone.downloadSimple, _download),
        ib(PhosphorIconsDuotone.x, () => _p.close()),
      ],
    );
  }

  /// Thanh YouTube nằm đáy cửa sổ xem lớn: bấm một mục thì thu video nhỏ lại và mở mục đó.
  Widget _dock() {
    const icons = [
      PhosphorIconsDuotone.house,
      PhosphorIconsDuotone.gauge,
      PhosphorIconsDuotone.monitorPlay,
      PhosphorIconsDuotone.userCircle,
      PhosphorIconsDuotone.filmReel,
    ];
    return Container(
      height: 46,
      decoration: BoxDecoration(
        color: const Color(0xEE1C1C1C),
        borderRadius: BorderRadius.circular(23),
        border: Border.all(color: Colors.white24),
        boxShadow: const [BoxShadow(color: Colors.black54, blurRadius: 12)],
      ),
      child: Row(
        children: [
          for (var i = 0; i < icons.length; i++)
            Expanded(
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: () {
                  _settle(false);
                  YouTubeView.goTab(i);
                },
                child: Center(child: Icon(icons[i], size: 24, color: Colors.white)),
              ),
            ),
        ],
      ),
    );
  }

  Widget _miniUi(Size size, EdgeInsets pad) {
    return Listener(
      onPointerMove: (e) => _moveMini(e, size, pad),
      onPointerUp: (_) => _endMini(size),
      onPointerCancel: (_) => _endMini(size),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () => _settle(true),
        child: Stack(
          children: [
            Positioned(
              left: 4,
              top: 4,
              child: ValueListenableBuilder<YtSt>(
                valueListenable: _p.st,
                builder: (context, s, _) => VideoRoundButton(
                  icon: s.paused ? PhosphorIconsDuotone.play : PhosphorIconsDuotone.pause,
                  size: 18,
                  pad: 6,
                  onTap: () => _p.cmd('toggle'),
                ),
              ),
            ),
            Positioned(
              top: 4,
              right: 4,
              child: VideoRoundButton(
                icon: PhosphorIconsDuotone.x,
                size: 18,
                pad: 6,
                onTap: () => _p.close(),
              ),
            ),
            Positioned(
              left: 0,
              right: 0,
              bottom: 0,
              child: ValueListenableBuilder<YtSt>(
                valueListenable: _p.st,
                builder: (context, s, _) => LinearProgressIndicator(
                  value: s.d > 0 ? (s.t / s.d).clamp(0.0, 1.0).toDouble() : 0.0,
                  minHeight: 2.5,
                  color: const Color(0xFFFF3B30),
                  backgroundColor: Colors.white24,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    // Lớp phủ nằm ngoài Navigator nên không có Material phía trên: thiếu nó chữ bị
    // gạch chân vàng. Bọc Material trong suốt để có kiểu chữ chuẩn.
    return Material(type: MaterialType.transparency, child: _stage(context));
  }

  Widget _stage(BuildContext context) {
    final pad = MediaQuery.paddingOf(context);
    return LayoutBuilder(builder: (context, cs) {
      final size = Size(cs.maxWidth, cs.maxHeight);
      if (!_init) {
        _init = true;
        _mini = Offset(size.width - _mw - 12, size.height - _mh - 112 - pad.bottom);
      }
      return AnimatedBuilder(
        animation: Listenable.merge([_a, _d]),
        builder: (context, _) {
          final e = _a.value;
          final dk = _d.value;
          final hiddenX = _dockSide < 0 ? -_mw + 2 : size.width - 2;
          final mx = _dockSide == 0 ? _mini.dx : _mini.dx + (hiddenX - _mini.dx) * dk;
          final miniR = Rect.fromLTWH(mx, _mini.dy, _mw, _mh);
          final fullR = Rect.fromLTWH(0, 0, size.width, size.height);
          final r = Rect.lerp(miniR, fullR, e)!;
          final fullTop = pad.top + _bar;
          final zoneH = fullTop + size.width * 9 / 16;
          // Trang không bao giờ đổi cỡ: chỉ phóng/thu cả khối bằng phép biến đổi (mượt, không dựng lại trang).
          final sc = r.width / size.width;
          final oy = -fullTop * sc * (1 - e);
          final content = SizedBox(
            width: size.width,
            height: size.height,
            child: Stack(
              children: [
                Positioned(
                  key: const ValueKey('ytp-web'),
                  left: 0,
                  right: 0,
                  top: fullTop - _p.gap.value,
                  bottom: 0,
                  child: ColoredBox(color: Colors.black, child: _webW ??= _web()),
                ),
                Positioned(
                  key: const ValueKey('ytp-cover'),
                  left: 0,
                  right: 0,
                  top: fullTop,
                  bottom: 0,
                  child: IgnorePointer(
                    child: ValueListenableBuilder<YtSt>(
                      valueListenable: _p.st,
                      builder: (context, s, _) => AnimatedSwitcher(
                        duration: const Duration(milliseconds: 260),
                        child: s.d > 0 || _coverOff
                            ? const SizedBox.shrink()
                            : ColoredBox(
                                color: Colors.black,
                                child: Align(
                                  alignment: Alignment.topCenter,
                                  child: AspectRatio(
                                    aspectRatio: 16 / 9,
                                    child: Stack(
                                      fit: StackFit.expand,
                                      children: [
                                        Image.network(
                                          'https://i.ytimg.com/vi/${_p.id}/hqdefault.jpg',
                                          fit: BoxFit.cover,
                                          errorBuilder: (_, __, ___) => const SizedBox.shrink(),
                                        ),
                                        const Center(
                                          child: CircularProgressIndicator(
                                              strokeWidth: 2.4, color: Colors.white),
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                              ),
                      ),
                    ),
                  ),
                ),
                Positioned(
                  key: const ValueKey('ytp-bar'),
                  left: 0,
                  right: 0,
                  top: 0,
                  height: fullTop,
                  child: IgnorePointer(
                    ignoring: e < 0.95,
                    child: Opacity(
                      opacity: e.clamp(0.0, 1.0).toDouble(),
                      child: ColoredBox(
                        color: Colors.black,
                        child: Padding(
                          padding: EdgeInsets.only(top: pad.top),
                          child: _topBar(),
                        ),
                      ),
                    ),
                  ),
                ),
                Positioned(
                  key: const ValueKey('ytp-dock'),
                  left: 12,
                  right: 12,
                  bottom: pad.bottom + 10,
                  child: IgnorePointer(
                    ignoring: e < 0.95,
                    child: Opacity(
                      opacity: e.clamp(0.0, 1.0).toDouble(),
                      child: ValueListenableBuilder<bool>(
                        valueListenable: _barOn,
                        builder: (context, on, _) => AnimatedSlide(
                          duration: const Duration(milliseconds: 220),
                          curve: Curves.easeOutCubic,
                          offset: on ? Offset.zero : const Offset(0, 1.4),
                          child: _dock(),
                        ),
                      ),
                    ),
                  ),
                ),
                Positioned(
                  key: const ValueKey('ytp-note'),
                  left: 8,
                  right: 8,
                  top: fullTop + 6,
                  child: IgnorePointer(
                    child: ValueListenableBuilder<String>(
                      valueListenable: _p.note,
                      builder: (context, t, _) => t.isEmpty
                          ? const SizedBox.shrink()
                          : Container(
                              padding: const EdgeInsets.symmetric(
                                  horizontal: 10, vertical: 6),
                              decoration: BoxDecoration(
                                color: const Color(0xDD000000),
                                borderRadius: BorderRadius.circular(8),
                              ),
                              child: Text(t,
                                  style: const TextStyle(
                                      color: Colors.white, fontSize: 12)),
                            ),
                    ),
                  ),
                ),
                Positioned(
                  key: const ValueKey('ytp-zone'),
                  left: 0,
                  right: 0,
                  top: 0,
                  height: zoneH,
                  child: IgnorePointer(
                    ignoring: e < 0.95,
                    child: Listener(
                      behavior: HitTestBehavior.translucent,
                      onPointerDown: _down,
                      onPointerMove: (ev) => _moveFull(ev, size.height),
                      onPointerUp: (_) => _upFull(),
                      onPointerCancel: (_) => _upFull(),
                    ),
                  ),
                ),
              ],
            ),
          );
          return Stack(
            children: [
              Positioned.fromRect(
                key: const ValueKey('ytp-box'),
                rect: r,
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    color: Colors.black,
                    boxShadow: e > 0.99
                        ? null
                        : const [
                            BoxShadow(color: Color(0x99000000), blurRadius: 10)
                          ],
                  ),
                  child: ClipRect(
                    child: Stack(
                      children: [
                        Positioned(
                          key: const ValueKey('ytp-scaled'),
                          left: 0,
                          top: 0,
                          width: size.width,
                          height: size.height,
                          child: Transform(
                            alignment: Alignment.topLeft,
                            transform: Matrix4.identity()
                              ..translate(0.0, oy)
                              ..scale(sc, sc),
                            child: content,
                          ),
                        ),
                        Positioned.fill(
                          key: const ValueKey('ytp-mini'),
                          child: IgnorePointer(
                            ignoring: e > 0.05,
                            child: Opacity(
                              opacity: (1 - e * 4).clamp(0.0, 1.0).toDouble(),
                              child: _miniUi(size, pad),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
              Positioned(
                key: const ValueKey('ytp-tab'),
                left: _dockSide < 0 ? 0 : null,
                right: _dockSide > 0 ? 0 : null,
                top: _mini.dy + _mh / 2 - 36,
                width: (_dockSide != 0 && e < 0.05) ? 32 : 0,
                height: (_dockSide != 0 && e < 0.05) ? 72 : 0,
                child: Opacity(
                  opacity: dk.clamp(0.0, 1.0).toDouble(),
                  child: GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTap: () => _undock(size),
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        color: const Color(0xE6202020),
                        borderRadius: BorderRadius.horizontal(
                          left: Radius.circular(_dockSide > 0 ? 16 : 0),
                          right: Radius.circular(_dockSide < 0 ? 16 : 0),
                        ),
                      ),
                      child: Center(
                        child: PhosphorIcon(
                          _dockSide < 0
                              ? PhosphorIconsDuotone.caretRight
                              : PhosphorIconsDuotone.caretLeft,
                          color: Colors.white,
                          size: 30,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ],
          );
        },
      );
    });
  }
}
