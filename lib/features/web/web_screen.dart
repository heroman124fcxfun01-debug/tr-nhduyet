import 'dart:async';
import 'dart:collection';
import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart' show RenderRepaintBoundary;
import 'package:flutter/services.dart';
import 'package:flutter_inappwebview/flutter_inappwebview.dart';
import 'package:share_plus/share_plus.dart';
import 'package:speech_to_text/speech_to_text.dart' as stt;
import 'package:path_provider/path_provider.dart';
import 'package:phosphor_flutter/phosphor_flutter.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/secure_screen.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_theme.dart';
import '../../core/bg_audio.dart';
import '../../core/frame_meter.dart';
import '../../core/theme/lux.dart';
import '../../core/video_assist.dart';
import '../../core/widgets/lumia_dots.dart';
import '../../core/widgets/cat_route.dart';
import '../../core/widgets/search_popup.dart';
import '../../core/video_ctl.dart';
import '../../core/widgets/learn_banner.dart';
import '../../core/widgets/video_overlay.dart';
import '../../core/widgets/mini_disc.dart';
import '../../core/widgets/unzoomed.dart';
import '../../core/toast.dart';
import '../../core/widgets/floating_nav.dart';
import '../../core/widgets/glass.dart';
import '../../core/widgets/lux_widgets.dart';
import '../../core/widgets/neo_components.dart';
import '../../core/widgets/neo_controls.dart';
import '../macro/youtube/yt_account.dart';
import '../macro/youtube/yt_login_page.dart';
import '../music/ytm/ytm_session.dart';
import '../macro/library/macro_store.dart';
import '../settings/app_settings_screen.dart';
import 'adblock.dart';
import 'auto_watch.dart';
import 'freeze_core.dart';
import 'page_slide.dart';
import 'page_slide_core.dart';
import 'page_translate.dart';
import 'signin_guard.dart';
import 'start_page.dart';
import 'web_sheets.dart';
import 'web_skin.dart';
import 'web_touch.dart';
import 'backup.dart';
import '../../core/cookies.dart';
import '../../core/yt_jar.dart';
import 'userscripts.dart';
import 'web_tools.dart';
import 'package:http/http.dart' as http;
import '../../core/film_key.dart';
import 'watch_tracker.dart';
import 'web_state.dart';

/// Mục Web: trình duyệt nhiều tab có chặn quảng cáo.
class WebScreen extends StatefulWidget {
  /// Thẻ đang mở là trang chủ (không phải trang web).
  static bool Function()? atStart;

  const WebScreen({super.key, required this.nav});

  /// Trạng thái dùng chung của dock dưới cùng.
  final NavController nav;

  @override
  State<WebScreen> createState() => _WebScreenState();
}

class _WebScreenState extends State<WebScreen> {
  final web = WebState.instance;
  final List<BrowserTab> _tabs = [];
  int _current = 0;
  int _nextId = 1;
  int _appliedVersion = -1;
  final _address = TextEditingController();
  final _addressFocus = FocusNode();
  bool _searchOpen = false;
  bool _dlAsking = false;
  DateTime _dlLast = DateTime.fromMillisecondsSinceEpoch(0);
  final stt.SpeechToText _stt = stt.SpeechToText();
  bool _listening = false;

  /// Tab vừa đóng (mới nhất ở cuối) để mở lại được.
  final List<String> _closedTabs = [];
  bool _addrFocused = false;
  final _find = TextEditingController();
  bool _finding = false;

  // Gợi ý khi gõ ở thanh địa chỉ: yêu thích và lịch sử khớp, rồi gợi ý tìm kiếm.
  List<({String text, String url, bool local})> _sugg = [];
  Timer? _suggT;
  int _suggSeq = 0;

  BrowserTab get _tab => _tabs[_current];

  // ---- Trình phát nổi (thu nhỏ video để vừa xem vừa duyệt tab khác)
  static const double _mw = 224, _mh = 126;
  BrowserTab? _miniTab;
  bool _miniDisc = false;
  bool _miniRight = true;
  bool _miniCtl = true;
  Offset? _miniPos;
  final ValueNotifier<int> _dragN = ValueNotifier(0);
  double _discY = 200;
  Size _areaSize = const Size(400, 700);
  Timer? _miniT;

  /// Mỗi lần màn Web vẽ lại thì báo dock vẽ lại phần giữa (thanh địa chỉ nằm trong dock).
  @override
  void setState(VoidCallback fn) {
    super.setState(fn);
    final n = widget.nav;
    if (n.tabCount.value != _tabs.length) n.tabCount.value = _tabs.length;
    n.bump();
  }

  /// Chụp trang đang xem làm hình thu nhỏ cho màn chọn tab.
  Future<void> _snapTab() async {
    if (_tabs.isEmpty) return;
    final t = _tab;
    if (t.isStart) {
      t.thumb = null;
      return;
    }
    if (_freeze.hidden(t) || _slide.hides(t)) return; // đang ẩn thì chụp ra trắng: giữ ảnh cũ
    await _grab(t).timeout(const Duration(milliseconds: 700), onTimeout: () => null);
  }

  /// Ảnh chụp phần đang thấy của [t]; cũng dùng làm hình thu nhỏ của tab.
  /// [frame]: cho ảnh có cả khung hình video (chậm hơn vì phải hỏi trang).
  Future<Uint8List?> _grab(BrowserTab t, {bool frame = true}) async {
    final c = t.controller;
    if (c == null) return null;
    final video = frame && web.videoCtl;
    try {
      if (video) {
        // Cho trang vẽ khung hình video đang chiếu lên trên, không thì ảnh chụp ra ô đen.
        await VideoCtl.send(c, 'snap');
        await Future<void>.delayed(const Duration(milliseconds: 90));
      }
      final b = await c.takeScreenshot(
          screenshotConfiguration:
              ScreenshotConfiguration(compressFormat: CompressFormat.JPEG, quality: 80));
      if (b != null) t.thumb = b;
      return b;
    } catch (_) {
      return null;
    } finally {
      if (video) unawaited(VideoCtl.send(c, 'unsnap'));
    }
  }

  // Mở bảng đè lên trang web thì "đứng hình" trang (xem freeze_core.dart).
  final ValueNotifier<int> _freezeN = ValueNotifier<int>(0);
  late final FreezeCore _freeze = FreezeCore(
    capture: (who) async {
      // Bảng mở lúc đang trượt: hiện lại trang thật (chờ một khung hình) rồi mới chụp.
      if (_slide.phase == SlidePhase.slide) {
        _slide.cancel();
        await WidgetsBinding.instance.endOfFrame;
      } else {
        _slide.cancel();
      }
      final b = await _grab(who as BrowserTab);
      // Giải mã trước để ảnh hiện đúng khung hình trang thật biến mất.
      if (b == null || !mounted) return null;
      await precacheImage(MemoryImage(b), context);
      return b;
    },
    changed: () => _freezeN.value++,
  );

  // Chuyển trang thì trang trượt sang (xem page_slide_core.dart).
  final ValueNotifier<int> _slideN = ValueNotifier<int>(0);
  final GlobalKey _shellKey = GlobalKey(); // nền + khung trang, để chụp trang chủ
  final GlobalKey _areaKey = GlobalKey(); // khung trang web
  ScreenShotPiece? _startPiece;
  late final PageSlideCore _slide = PageSlideCore(
    shoot: (who) => _slideShot(who as BrowserTab, wait: const Duration(milliseconds: 1500)),
    changed: () {
      if (_slide.phase == SlidePhase.idle) _dropStartPiece();
      _slideN.value++;
      _freezeN.value++; // ẩn / hiện trang thật cũng nghe ở đây
    },
  );

  void _dropStartPiece() {
    final old = _startPiece;
    if (old == null) return;
    _startPiece = null;
    WidgetsBinding.instance.addPostFrameCallback((_) => old.image.dispose());
  }

  /// Chỉ trượt khi đang nhìn thẳng vào trang của [t].
  bool _slidable(BrowserTab t) =>
      mounted &&
      widget.nav.tab == AppTab.web &&
      _tabs.isNotEmpty &&
      identical(t, _tab) &&
      !identical(t, _miniTab) &&
      !widget.nav.immersive.value &&
      !_freeze.hidden(t);

  /// [wait]: trước lúc chuyển trang thì người dùng đang chờ nên chờ ngắn; trang mới thì chờ được lâu hơn.
  Future<Object?> _slideShot(BrowserTab t, {Duration wait = const Duration(milliseconds: 900)}) async {
    if (!_slidable(t) || t.isStart || t.error.isNotEmpty) return null;
    try {
      // Chụp nhanh, không hỏi trang (không lấy khung hình video).
      final b = await _grab(t, frame: false)
          .then<Uint8List?>((v) => v)
          .timeout(wait, onTimeout: () => null);
      if (b == null || !mounted) return null;
      await precacheImage(MemoryImage(b), context);
      return b;
    } catch (_) {
      return null; // không có ảnh thì chuyển trang như thường
    }
  }

  /// Ảnh trang chủ đang hiện (chụp ngay, không phải chờ).
  ScreenShotPiece? _shotStart() {
    if (widget.nav.tab != AppTab.web || widget.nav.immersive.value) return null;
    final shell = _shellKey.currentContext?.findRenderObject();
    final area = _areaKey.currentContext?.findRenderObject();
    if (shell is! RenderRepaintBoundary || area is! RenderBox || !area.attached) return null;
    try {
      final at = area.localToGlobal(Offset.zero, ancestor: shell);
      final image = shell.toImageSync(pixelRatio: MediaQuery.devicePixelRatioOf(context));
      return ScreenShotPiece(image, (-at) & shell.size);
    } catch (_) {
      return null;
    }
  }

  /// Đè ảnh trang đang xem lên rồi mới cho nó chuyển đi, để có cái mà trượt.
  Future<void> _holdSlide(BrowserTab t, {bool back = false, bool history = false}) async {
    if (_slide.covering(t)) return; // đang đè sẵn
    final shot = await _slideShot(t);
    if (shot == null) return;
    _slide.hold(t, shot, back: back, history: history);
    // Chờ ảnh đè lên màn hình đã (đè muộn thì trang mới lộ ra trước khi trượt).
    await WidgetsBinding.instance.endOfFrame
        .timeout(const Duration(milliseconds: 200), onTimeout: () {});
  }

  Future<void> _goBack(BrowserTab t) async {
    await _holdSlide(t, back: true, history: true);
    if (mounted) await t.controller?.goBack();
  }

  Future<void> _goForward(BrowserTab t) async {
    await _holdSlide(t, history: true);
    if (mounted) await t.controller?.goForward();
  }

  bool _leaving = false;

  /// Làm [act] (về trang chủ, đóng tab để lùi) rồi đẩy ảnh trang vừa rời sang phải.
  Future<void> _leaveSliding(VoidCallback act) async {
    if (_leaving) return; // bấm dồn lúc đang chụp: chỉ làm một lần
    _leaving = true;
    try {
      final from = _tab;
      final shot = await _slideShot(from);
      if (!mounted) return;
      act();
      if (shot == null || _tabs.isEmpty) return;
      if (_tab.isStart) {
        _slide.leave(_tab, shot);
      } else if (!identical(_tab, from)) {
        _slide.returnTo(_tab, shot);
      }
    } finally {
      _leaving = false;
    }
  }

  /// Chỉ cần đứng hình khi trang ghép lai đang hiện; video toàn màn hình thì không đụng tới.
  bool get _freezable {
    if (_tabs.isEmpty) return false;
    final t = _tab;
    return web.directDraw &&
        !t.isStart &&
        t.error.isEmpty &&
        t.controller != null &&
        !widget.nav.immersive.value;
  }

  void _unholdWeb(bool held) {
    if (!held) return;
    _freeze.release();
    _thawWeb();
  }

  /// Hiện lại trang thật, trừ khi vẫn còn bảng khác (vd. bảng mở ra từ menu) đang đè lên.
  void _thawWeb() {
    if (!mounted) return;
    if (ModalRoute.of(context)?.isCurrent ?? true) _freeze.thaw();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // Đăng ký theo dõi màn: bảng cuối cùng đóng lại thì bỏ băng.
    if (ModalRoute.of(context)?.isCurrent ?? true) _freeze.thaw();
  }

  bool _openingTabs = false;

  Future<void> _openTabs() async {
    if (_openingTabs) return;
    _openingTabs = true;
    final held = _freezable;
    if (held) {
      await _freeze.hold(_tab, wait: const Duration(milliseconds: 500));
    } else {
      await _snapTab();
    }
    _openingTabs = false;
    if (!mounted) return;
    await showTabSwitcher(
      context,
      tabs: _tabs,
      current: () => _current,
      onSelect: _select,
      onClose: _closeTab,
      onNew: _newTab,
      onNewPrivate: () => _newTab(incognito: true),
      onPin: _pinTab,
    );
    _unholdWeb(held);
  }

  /// Vị trí cửa sổ nổi, luôn nằm gọn trong khung hiện tại (kể cả sau khi xoay màn hình).
  Offset _miniPosFor(Size box) {
    // Mặc định nằm dưới nút cài đặt ở góc phải trên cùng, để nút đóng của cửa sổ nổi không bị che.
    final p = _miniPos ?? Offset(box.width - _mw - 12, 46);
    return Offset(
      p.dx.clamp(-_mw * 0.6, box.width - _mw * 0.4).toDouble(),
      p.dy.clamp(0.0, (box.height - _mh).clamp(0.0, 99999.0)).toDouble(),
    );
  }

  void _miniArm() {
    _miniT?.cancel();
    _miniT = Timer(const Duration(seconds: 3), () {
      if (mounted && _miniTab != null) setState(() => _miniCtl = false);
    });
  }

  /// Thu nhỏ: video thành cửa sổ nổi, tab hiện tại chuyển sang một tab mới để duyệt tiếp.
  void _miniStart() {
    final t = _tab;
    if (t.controller == null) return;
    setState(() {
      _miniPos = null;
      _miniTab = t;
      _miniDisc = false;
      _miniCtl = true;
      _current = _blankTab();
    });
    _applyFullscreen(false);
    _syncAddress();
    widget.nav.setVisible(true);
    _miniArm();
  }

  /// Chỉ số một tab trang chủ để duyệt tiếp; chưa có thì thêm (không đẻ thêm mỗi lần).
  int _blankTab() {
    final i = _tabs.lastIndexWhere((t) => t.isStart && !t.incognito && !t.temporary);
    if (i >= 0) return i;
    _tabs.add(BrowserTab(id: _nextId++));
    return _tabs.length - 1;
  }

  void _miniExpand() {
    final t = _miniTab;
    if (t == null) return;
    final i = _tabs.indexOf(t);
    _miniT?.cancel();
    setState(() {
      _miniTab = null;
      _miniDisc = false;
      if (i >= 0) _current = i;
    });
    _syncAddress();
    _applyFullscreen(true);
  }

  void _miniClose() {
    final t = _miniTab;
    _miniT?.cancel();
    if (t != null) {
      VideoCtl.send(t.controller, 'pause');
      VideoCtl.send(t.controller, 'exit');
    }
    VideoCtl.instance.reset();
    setState(() => _miniTab = null);
  }

  void _miniToDisc(bool right) {
    setState(() {
      _miniDisc = true;
      _miniRight = right;
      _discY = (_miniPosFor(_areaSize).dy + _mh / 2 - 24).clamp(0.0, _areaSize.height - 48).toDouble();
    });
  }

  void _miniOpenWindow() {
    setState(() {
      _miniDisc = false;
      _miniCtl = true;
      _miniPos = Offset(
          _miniRight ? _areaSize.width - _mw - 8 : 8,
          (_discY - 40).clamp(0.0, _areaSize.height - _mh).toDouble());
    });
    _miniArm();
  }

  /// Trang vào/ra toàn màn hình giả. Với tab đang thu nhỏ chỉ cần dọn cửa sổ nổi khi trang thoát.
  void _onFs(BrowserTab t, bool on) {
    if (identical(t, _miniTab)) {
      if (!on && mounted) setState(() => _miniTab = null);
      return;
    }
    _applyFullscreen(on);
  }

  /// Ẩn/hiện thanh điều hướng. Trang chủ, lúc nhập địa chỉ và lúc tìm trong
  /// trang thì luôn hiện.
  void _chrome(bool show) {
    if (!show && (_tab.isStart || _addressFocus.hasFocus || _finding)) return;
    widget.nav.setVisible(show);
  }

  /// Chạm vào giữa trang (không phải liên kết/nút) thì bật/tắt thanh.
  static const _tapScript = '''
(function () {
  if (window.__cubixTap) return;
  window.__cubixTap = true;
  document.addEventListener('click', function (e) {
    var t = e.target;
    if (t && t.closest && t.closest('a,button,input,textarea,select,video,audio,label,[onclick],[role=button]')) return;
    var w = window.innerWidth || 1, h = window.innerHeight || 1;
    var x = e.clientX / w, y = e.clientY / h;
    if (x > 0.25 && x < 0.75 && y > 0.25 && y < 0.75) {
      window.flutter_inappwebview.callHandler('cubixCenterTap');
    }
  }, true);
})();
''';

  @override
  void initState() {
    super.initState();
    WebScreen.atStart = () => _current < _tabs.length && _tab.isStart;
    _tabs.add(BrowserTab(id: _nextId++));
    web.addListener(_onSettings);
    web.backHandler = _onBack;
    web.openFromShelf = _openFromShelf;
    web.openSource = _openSource;
    web.openExternal = (url) => _newTab(url: url);
    final nav = widget.nav;
    nav.onBack = () {
      if (_tab.canBack) _goBack(_tab);
    };
    nav.onForward = () {
      if (_tab.canForward) _goForward(_tab);
    };
    nav.onHome = _goHome;
    nav.onBookmark = _toggleBookmark;
    nav.onSearch = _openSearch;
    nav.onMenu = _menu;
    nav.webBar = (ctx) => _addressBar(ctx);
    nav.onTabs = _openTabs;
    nav.onTranslate = _translate;
    _lastAppTab = nav.tab;
    nav.addListener(_onAppTab);
    VideoCtl.instance.addListener(_fsWatch);
    _addressFocus.addListener(() {
      _syncAddress();
      widget.nav.setTyping(_addressFocus.hasFocus);
      if (_addressFocus.hasFocus) widget.nav.setVisible(true);
      // Thanh địa chỉ chỉ hiện khi đang nhập; xong là thu về nút tìm kiếm.
      widget.nav.setAddressOpen(_addressFocus.hasFocus);
      // Gõ ở thanh địa chỉ thì KHÔNG co trang web theo bàn phím (co WebView mỗi
      // khung hình làm bàn phím hiện lên rất lag); chỉ thanh địa chỉ nhích lên.
      if (_addrFocused != _addressFocus.hasFocus && mounted) {
        setState(() => _addrFocused = _addressFocus.hasFocus);
      }
    });
    UserScriptStore.instance.load();
    PermissionMemory.load();
    _address.addListener(_onTyping);
    web.load().then((_) {
      if (!mounted) return;
      setState(() {});
      final p = web.pendingUrl;
      if (p != null) {
        web.pendingUrl = null;
        _newTab(url: p);
      }
    });
  }

  Timer? _fsDog;

  // Đang toàn màn hình mà không thấy video nào báo về quá 4 giây: thoát ra để khỏi kẹt màn trắng.
  void _fsWatch() {
    final v = VideoCtl.instance;
    if (v.fullscreen && !v.has) {
      _fsDog ??= Timer(const Duration(seconds: 4), () {
        _fsDog = null;
        final c = VideoCtl.instance;
        if (mounted && c.fullscreen && !c.has) VideoCtl.send(_tab.controller, 'exit');
      });
    } else {
      _fsDog?.cancel();
      _fsDog = null;
    }
  }

  @override
  void dispose() {
    VideoCtl.instance.removeListener(_fsWatch);
    _fsDog?.cancel();
    _miniT?.cancel();
    web.removeListener(_onSettings);
    if (web.backHandler == _onBack) web.backHandler = null;
    if (web.openFromShelf == _openFromShelf) web.openFromShelf = null;
    if (web.openSource == _openSource) web.openSource = null;
    web.openExternal = null;
    widget.nav.removeListener(_onAppTab);
    widget.nav.onBack = null;
    widget.nav.onForward = null;
    widget.nav.onHome = null;
    widget.nav.onBookmark = null;
    widget.nav.onSearch = null;
    widget.nav.onMenu = null;
    widget.nav.webBar = null;
    widget.nav.onTabs = null;
    _slide.dispose();
    _slideN.dispose();
    _startPiece?.image.dispose();
    _freeze.dispose();
    _freezeN.dispose();
    for (final t in _tabs) {
      t.translator?.dispose();
    }
    widget.nav.onTranslate = null;
    _suggT?.cancel();
    _address.removeListener(_onTyping);
    _address.dispose();
    _addressFocus.dispose();
    _find.dispose();
    super.dispose();
  }

  // ------------------------------------------------------------- cài đặt

  InAppWebViewSettings _settingsFor(BrowserTab t) =>
      YtJar.shared ? YtJar.mark(_baseSettings(t)) : _baseSettings(t);

  InAppWebViewSettings _baseSettings(BrowserTab t) => InAppWebViewSettings(
        // Vẽ trực tiếp (hybrid composition): trang cuộn bằng chính lớp view của Android, không phải qua
        // ảnh trung gian của Flutter nên không khựng. Máy nào lỗi hình thì tắt trong menu (về kiểu texture).
        useHybridComposition: web.directDraw,
        javaScriptEnabled: true,
        allowBackgroundAudioPlaying: web.bgAudio,
        javaScriptCanOpenWindowsAutomatically: !web.blockPopups,
        supportMultipleWindows: true,
        useShouldOverrideUrlLoading: true,
        useOnDownloadStart: true,
        mediaPlaybackRequiresUserGesture: false,
        allowsInlineMediaPlayback: true,
        // KHÔNG bật incognito của gói webview: trên Android nó xóa TOÀN BỘ cookie của app (mất đăng nhập
        // Google...) trong khi tab riêng tư vẫn dùng chung kho cookie. Tab riêng tư ở đây: không lưu lịch
        // sử, không dùng bộ nhớ đệm, chặn cookie bên thứ ba; đăng nhập vẫn chung với tab thường.
        cacheEnabled: !t.incognito,
        // Cứng hóa: trang web không đọc được tệp trong máy; bật cảnh báo trang lừa đảo; không lưu dữ liệu biểu mẫu.
        allowFileAccess: false,
        allowContentAccess: false,
        allowFileAccessFromFileURLs: false,
        allowUniversalAccessFromFileURLs: false,
        safeBrowsingEnabled: true,
        saveFormData: false,
        domStorageEnabled: true,
        // Như Chrome: chặn nội dung chủ động (script) lẫn http trên trang https, chỉ cho ảnh.
        mixedContentMode: MixedContentMode.MIXED_CONTENT_COMPATIBILITY_MODE,
        thirdPartyCookiesEnabled: !t.incognito && !(web.adblock && web.blockThirdPartyCookies),
        builtInZoomControls: true,
        displayZoomControls: false,
        supportZoom: true,
        preferredContentMode: web.desktop
            ? UserPreferredContentMode.DESKTOP
            : UserPreferredContentMode.MOBILE,
        textZoom: web.textZoom,
        contentBlockers: web.pageRules,
      );

  /// Cài đặt đổi (luật chặn, chế độ máy tính): áp lại cho mọi tab đang mở.
  void _onSettings() {
    if (web.ruleVersion != _appliedVersion) {
      _appliedVersion = web.ruleVersion;
      for (final t in _tabs) {
        final c = t.controller;
        if (c == null) continue;
        c.setSettings(settings: _settingsFor(t));
        c.removeUserScriptsByGroupName(groupName: WebState.cosmeticGroup).then((_) {
          final hide = web.cosmeticUserScript;
          if (hide != null) c.addUserScript(userScript: hide);
        });
        c.removeUserScriptsByGroupName(groupName: WebState.skinGroup).then((_) async {
          for (final s in web.skinUserScripts) {
            await c.addUserScript(userScript: s);
          }
        });
        c.evaluateJavascript(source: web.pageSkin && !web.darkWeb ? pageSkinOnJs : pageSkinOffJs);
      }
    }
    _syncNav();
    if (mounted) setState(() {});
  }

  // --------------------------------------------------------------- tab

  void _newTab({bool incognito = false, String url = ''}) {
    _snapTab();
    _slide.cancel();
    setState(() {
      _tabs.add(BrowserTab(id: _nextId++, url: url, incognito: incognito));
      _current = _tabs.length - 1;
    });
    _syncAddress();
    widget.nav.setVisible(true);
    if (incognito) showToast(context, 'Tab riêng tư: không lưu lịch sử (đăng nhập vẫn dùng chung)');
    if (url.isEmpty) _openSearch();
  }

  /// Mở link của một bìa trong Tủ phim: tab đó nhớ bìa, đổi tập thì cập nhật link bìa.
  void _openFromShelf(String url, String key) {
    // Đang có video thu nhỏ của phim khác: đóng lại, kẻo phim vừa chọn không phóng to được.
    final mini = _miniTab;
    if (mini != null && mini.shelfKey != key) _miniClose();
    final i = _tabs.indexWhere((t) => t.shelfKey == key);
    if (i >= 0) {
      if (identical(_tabs[i], _miniTab)) {
        _miniExpand();
        return;
      }
      setState(() => _current = i);
      _syncAddress();
      widget.nav.setVisible(true);
    } else {
      _newTab(url: url);
      _tabs.last.shelfKey = key;
      _markTemporary(_tabs.last);
    }
    final t = _tab;
    if (web.videoCtl) {
      AutoWatch.start(t,
          isCurrent: () => mounted && identical(t, _tab) && widget.nav.tab == AppTab.web);
    }
  }

  /// Mở một trang nguồn: tab này xem phim nào thì tự lưu tập và phút đang xem.
  void _openSource(String url) {
    _newTab(url: url);
    _tabs.last.fromSource = true;
    _markTemporary(_tabs.last);
  }

  // Gọi trước khi app chuyển sang mục Web, nên nav.tab vẫn là mục người dùng đang đứng.
  void _markTemporary(BrowserTab t) => t
    ..temporary = true
    ..backToHub = widget.nav.tab == AppTab.macro;

  /// Tab tạm được phép đóng: không ghim, không đang phát trong cửa sổ thu nhỏ.
  bool _droppable(BrowserTab t) => t.temporary && !t.pinned && !identical(t, _miniTab);

  AppTab _lastAppTab = AppTab.web;

  /// Rời mục Web là coi như thoát hẳn các tab mở từ mục Phim.
  void _onAppTab() {
    final now = widget.nav.tab, was = _lastAppTab;
    _lastAppTab = now;
    if (was != AppTab.web || now == AppTab.web) return;
    _slide.cancel();
    for (var i = _tabs.length - 1; i >= 0; i--) {
      if (_droppable(_tabs[i])) _closeTab(i);
    }
  }

  /// Bìa mà "Lưu vào Tủ phim" sẽ cập nhật: đúng phim đang mở, hoặc bìa của tab nếu trang đã đổi
  /// tên miền. Đang ở phim khác trên cùng trang thì null (tạo bìa mới, không đè bìa cũ).
  String? _shelfKeyFor(BrowserTab t) {
    final store = MacroStore.instance;
    final found = store.webFilm(t.title, t.url, preferKey: t.shelfKey);
    if (found != null) return found.key;
    final own = t.shelfKey == null ? null : store.shelf[t.shelfKey];
    return own != null && siteOf(own.resumeUrl) != siteOf(t.url) ? own.key : null;
  }

  /// Lưu trang phim đang xem vào Tủ phim (hoặc cập nhật link nếu đã lưu).
  Future<void> _saveToShelf(BrowserTab t) async {
    final c = t.controller;
    if (c == null) return;
    final meta = await WatchTracker.pageMeta(c, t.title);
    final store = MacroStore.instance;
    final key = _shelfKeyFor(t);
    final had = key != null && store.shelf.containsKey(key);
    final item = await store.saveWebLink(
        url: t.url, title: meta.title, cover: meta.cover, key: key);
    item.pageTitle = t.title;
    await store.saveShelf();
    t.shelfKey = item.key;
    if (mounted) {
      showToast(context, had
          ? 'Đã cập nhật link trong Tủ phim.'
          : 'Đã lưu vào Tủ phim. Mở lại từ bìa là vào thẳng link này.');
    }
  }

  Future<void> _addSource(BrowserTab t) async {
    final added = await MacroStore.instance.addWebSource(siteOf(t.url), t.url);
    t.fromSource = true;
    if (mounted) {
      showToast(context, added
          ? 'Đã thêm vào Nguồn phim (Tủ phim > biểu tượng mảnh ghép).'
          : 'Trang này đã có trong Nguồn phim.');
    }
  }

  void _pinTab(int i) {
    if (i < 0 || i >= _tabs.length) return;
    setState(() => _tabs[i].pinned = !_tabs[i].pinned);
  }

  /// Lưu trang: mở hộp in của máy, chọn "Lưu thành PDF".
  Future<void> _savePdf() async {
    try {
      await _tab.controller?.printCurrentPage();
    } catch (_) {
      if (mounted) showToast(context, 'Không mở được hộp in của máy.');
    }
  }

  /// Chụp phần đang hiện của trang, rồi chia sẻ/lưu ảnh.
  Future<void> _shot() async {
    try {
      final b = await _tab.controller?.takeScreenshot();
      if (b == null) {
        if (mounted) showToast(context, 'Không chụp được trang này.');
        return;
      }
      final dir = await getTemporaryDirectory();
      final f = File('${dir.path}/catweb_${DateTime.now().millisecondsSinceEpoch}.png');
      await f.writeAsBytes(b);
      await Share.shareXFiles([XFile(f.path)]);
    } catch (_) {
      if (mounted) showToast(context, 'Không chụp được trang này.');
    }
  }

  /// Bật / tắt dịch đè lên trang đang xem (chạy trên máy, xem page_translate.dart).
  void _translate() {
    final t = _tab;
    if (t.controller == null || t.isStart || !t.url.startsWith('http')) return;
    final tr = t.translator ??= PageTranslator(
      controller: () => t.controller,
      say: (m) {
        if (mounted) showToast(context, m);
      },
      canShoot: () =>
          mounted &&
          identical(t, _tab) &&
          !_freeze.hidden(t) &&
          !widget.nav.immersive.value &&
          widget.nav.tab == AppTab.web,
    );
    setState(() {
      if (tr.on) {
        tr.stop();
      } else {
        tr.start();
      }
    });
    if (tr.on) showToast(context, 'Đang dịch ngay trên máy. Chữ trong ảnh hiện sau khi dừng cuộn.');
  }

  /// Bấm vào nhãn "Google dịch": chọn lại thứ tiếng của trang hoặc tắt dịch.
  Future<void> _translateMenu(BrowserTab t) async {
    final tr = t.translator;
    if (tr == null || _openingMenu) return;
    final held = _freezable;
    if (held) {
      _openingMenu = true;
      await _freeze.hold(_tab);
      _openingMenu = false;
      if (!mounted) return;
    }
    NeoMenuItem pick(String? code, String name) => NeoMenuItem(
        name,
        tr.chosen == code ? PhosphorIconsDuotone.checkCircle : PhosphorIconsDuotone.circle,
        () => tr.choose(code));
    await showNeoMenu(context, [
      NeoMenuItem('Tắt dịch, xem bản gốc', PhosphorIconsDuotone.x, () => setState(tr.stop)),
      pick(null, 'Trang viết bằng: tự nhận'),
      for (final e in trSources.entries) pick(e.key, 'Trang viết bằng tiếng ${e.value}'),
    ], origin: Alignment.topCenter);
    _unholdWeb(held);
  }

  Future<void> _pip() async {
    try {
      final ok = await const MethodChannel('cubix/pip').invokeMethod<bool>('enter');
      if (ok != true && mounted) showToast(context, 'Máy chưa hỗ trợ hình trong hình.');
    } catch (_) {
      if (mounted) showToast(context, 'Máy chưa hỗ trợ hình trong hình.');
    }
  }

  void _closeTab(int index) {
    final ct = _tabs[index];
    if (identical(ct, _slide.owner) || index == _current) _slide.cancel();
    if (!ct.incognito && ct.url.startsWith('http')) {
      _closedTabs.add(ct.url);
      if (_closedTabs.length > 12) _closedTabs.removeAt(0);
    }
    if (identical(_tabs[index], _miniTab)) {
      VideoCtl.instance.reset();
      _miniT?.cancel();
      _miniTab = null;
    }
    AutoWatch.stop(ct);
    ct.translator?.dispose();
    ct.translator = null;
    BgAudio.instance.release(ct.controller);
    setState(() {
      _tabs.removeAt(index);
      if (_tabs.isEmpty) {
        _tabs.add(BrowserTab(id: _nextId++));
        _current = 0;
      } else if (_current >= _tabs.length) {
        _current = _tabs.length - 1;
      } else if (index < _current) {
        _current--;
      }
    });
    _syncAddress();
  }

  void _select(int index) {
    _slide.cancel();
    setState(() => _current = index);
    _syncAddress();
    widget.nav.setVisible(true);
  }

  // ----------------------------------------------------------- địa chỉ

  /// Đồng bộ các nút lùi/tiến/đánh dấu của dock với tab đang mở.
  void _syncNav() {
    if (_tabs.isEmpty) return;
    final t = _tab;
    final nav = widget.nav;
    nav.canBack.value = t.canBack;
    nav.canForward.value = t.canForward;
    nav.bookmarked.value = !t.isStart && web.isBookmarked(t.url);
  }

  /// Về trang chủ gốc (nút ngôi nhà ở thanh công cụ, hoặc bấm lại ngôi nhà ở dock).
  void _goHome() {
    if (_tabs.isEmpty || _tab.isStart) return;
    unawaited(_leaveSliding(_goHomeNow));
  }

  void _goHomeNow() {
    if (_tabs.isEmpty) return;
    final t = _tab;
    if (t.isStart) return;
    if (_finding) _closeFind();
    if (identical(t, _miniTab)) _miniClose();
    if (_droppable(t)) {
      _addressFocus.unfocus();
      _closeTab(_current);
      setState(() => _current = _blankTab());
      _syncAddress();
      widget.nav.setVisible(true);
      return;
    }
    _addressFocus.unfocus();
    t.chromeT?.cancel();
    AutoWatch.stop(t);
    t.translator?.dispose();
    t.translator = null;
    BgAudio.instance.release(t.controller);
    setState(() {
      t.gen++; // khung web đang mở thành khung cũ
      t.url = '';
      t.title = '';
      t.loading = false;
      t.progress = 0;
      t.canBack = false;
      t.canForward = false;
      t.controller = null;
      // Tab do trang khác mở ra cũng thành tab thường, nên hiện được trang chủ.
      t.windowId = null;
      t.error = '';
      t.sslHost = '';
      t.upgradedHost = '';
      t.shelfKey = null;
      t.fromSource = false;
      t.watchUrl = '';
      t.chrome = null;
      t.lang = '';
    });
    widget.nav.setVisible(true);
    _syncAddress();
  }

  void _toggleBookmark() {
    final t = _tab;
    if (t.isStart) {
      showToast(context, 'Hãy mở một trang rồi mới đánh dấu.');
      return;
    }
    final was = web.isBookmarked(t.url);
    web.toggleBookmark(t.label, t.url);
    _syncNav();
    showToast(context, was ? 'Đã bỏ đánh dấu trang.' : 'Đã đánh dấu trang.');
  }

  bool _openingSearch = false;
  bool _searchHeld = false;

  Future<void> _openSearch() async {
    if (!mounted || _searchOpen || _openingSearch) return;
    widget.nav.setVisible(true);
    if (_freezable) {
      _openingSearch = true;
      _searchHeld = true;
      await _freeze.hold(_tab, wait: const Duration(milliseconds: 350));
      _openingSearch = false;
      if (!mounted) return;
    }
    _address.selection =
        TextSelection(baseOffset: 0, extentOffset: _address.text.length);
    setState(() => _searchOpen = true);
  }

  void _closeSearch() {
    if (!mounted) return;
    setState(() => _searchOpen = false);
    _unholdWeb(_searchHeld);
    _searchHeld = false;
  }

  Future<void> _voice() async {
    if (_listening) {
      await _stt.stop();
      if (mounted) setState(() => _listening = false);
      return;
    }
    var ok = false;
    try {
      ok = await _stt.initialize(
        onError: (_) {
          if (mounted) setState(() => _listening = false);
        },
        onStatus: (s) {
          if ((s == 'done' || s == 'notListening') && mounted) {
            setState(() => _listening = false);
          }
        },
      );
    } catch (_) {}
    if (!ok) {
      if (mounted) {
        showToast(context, 'Máy chưa dùng được nhận giọng nói (cần quyền micro và dịch vụ giọng nói của Google).');
      }
      return;
    }
    _addressFocus.unfocus();
    setState(() => _listening = true);
    await _stt.listen(
      localeId: 'vi_VN',
      onResult: (r) {
        _address.text = r.recognizedWords;
        _address.selection = TextSelection.collapsed(offset: _address.text.length);
        if (r.finalResult && r.recognizedWords.trim().isNotEmpty) {
          if (mounted) setState(() => _listening = false);
          _go(r.recognizedWords);
          _closeSearch();
        }
      },
    );
  }

  void _syncAddress() {
    _syncNav();
    if (_tabs.isEmpty) return;
    if (_addressFocus.hasFocus) {
      _address.selection =
          TextSelection(baseOffset: 0, extentOffset: _address.text.length);
      return;
    }
    final t = _tab;
    _address.text = t.isStart ? '' : t.url;
    // Thanh địa chỉ nằm trong dock: báo vẽ lại khi địa chỉ đổi.
    widget.nav.bump();
  }

  void _onTyping() {
    if (!_addressFocus.hasFocus) return;
    final q = _address.text.trim();
    _suggT?.cancel();
    if (q.isEmpty || q == _tab.url || q.startsWith('http')) {
      if (_sugg.isNotEmpty) setState(() => _sugg = []);
      return;
    }
    _suggT = Timer(const Duration(milliseconds: 200), () => _loadSugg(q));
  }

  Future<void> _loadSugg(String q) async {
    final seq = ++_suggSeq;
    final lower = q.toLowerCase();
    final local = <({String text, String url, bool local})>[];
    for (final b in web.bookmarks) {
      if (local.length >= 3) break;
      if (b.title.toLowerCase().contains(lower) || b.url.toLowerCase().contains(lower)) {
        local.add((text: b.title.isEmpty ? b.url : b.title, url: b.url, local: true));
      }
    }
    for (final h in web.history) {
      if (local.length >= 5) break;
      if ((h.title.toLowerCase().contains(lower) || h.url.toLowerCase().contains(lower)) &&
          !local.any((e) => e.url == h.url)) {
        local.add((text: h.title.isEmpty ? h.url : h.title, url: h.url, local: true));
      }
    }
    if (mounted) setState(() => _sugg = local);
    try {
      final google = web.engine == 'google';
      final res = await http
          .get(Uri.parse(google
              ? 'https://suggestqueries.google.com/complete/search?client=firefox&q=${Uri.encodeQueryComponent(q)}'
              : 'https://duckduckgo.com/ac/?q=${Uri.encodeQueryComponent(q)}'))
          .timeout(const Duration(seconds: 4));
      if (res.statusCode != 200 || seq != _suggSeq || !mounted) return;
      final decoded = jsonDecode(res.body);
      final remote = google
          ? [
              for (final e in ((decoded as List)[1] as List).take(5))
                (text: '$e', url: '', local: false)
            ]
          : [
              for (final e in (decoded as List).take(5))
                (text: '${(e as Map)['phrase']}', url: '', local: false)
            ];
      setState(() => _sugg = [...local, ...remote]);
    } catch (_) {}
  }

  void _pickSugg(({String text, String url, bool local}) s) {
    setState(() => _sugg = []);
    _go(s.local ? s.url : s.text);
  }

  Widget _suggestions(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final mq = MediaQuery.of(context);
    // Thanh địa chỉ ở đầu màn hình khi gõ; gợi ý xổ ngay bên dưới, trên bàn phím chứ không bị che.
    final top = mq.padding.top + 8 + kSearchPopupHeight + 8;
    final maxH = (mq.size.height - mq.viewInsets.bottom - top - 8).clamp(80.0, 2000.0).toDouble();
    return Positioned(
      left: 12,
      right: 12,
      top: top,
      child: TweenAnimationBuilder<double>(
        tween: Tween(begin: 0, end: 1),
        duration: const Duration(milliseconds: 200),
        curve: Curves.easeOutCubic,
        builder: (_, v, ch) => Opacity(
          opacity: v,
          child: Transform.translate(offset: Offset(0, (1 - v) * -10), child: ch),
        ),
        child: Material(
        elevation: 6,
        color: cs.surface,
        borderRadius: BorderRadius.circular(18),
        clipBehavior: Clip.antiAlias,
        child: ConstrainedBox(
          constraints: BoxConstraints(maxHeight: maxH),
          child: SingleChildScrollView(
            child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            for (final s in _sugg.take(8))
              InkWell(
                onTap: () => _pickSugg(s),
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                  child: Row(
                    children: [
                      PhosphorIcon(s.local ? PhosphorIconsDuotone.clockCounterClockwise : PhosphorIconsDuotone.magnifyingGlass,
                          size: 18, color: cs.onSurfaceVariant),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text(s.text,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(fontSize: 14)),
                      ),
                    ],
                  ),
                ),
              ),
          ],
        ),
          ),
        ),
      ),
      ),
    );
  }

  void _go(String input) {
    final url = web.resolve(input);
    if (url.isEmpty) return;
    // Tự gõ địa chỉ khác: thôi coi là đang xem trong trang nguồn.
    _tab.fromSource = false;
    _addressFocus.unfocus();
    widget.nav.setAddressOpen(false);
    if (_sugg.isNotEmpty) setState(() => _sugg = []);
    _openInCurrent(url);
  }

  void _openInCurrent(String url) {
    final t = _tab;
    if (t.isStart || t.controller == null) {
      final piece = t.isStart ? _shotStart() : null;
      if (piece != null) {
        _slide.cancel();
        _startPiece = piece;
        _slide.enter(t, piece, wait: const Duration(milliseconds: 1500));
      }
      setState(() {
        t.url = url;
        t.title = '';
      });
    } else {
      unawaited(_holdSlide(t).whenComplete(
          () => t.controller?.loadUrl(urlRequest: URLRequest(url: WebUri(url)))));
    }
    _syncAddress();
  }

  bool _onBack() {
    if (widget.nav.immersive.value && VideoCtl.instance.fullscreen) {
      VideoCtl.send(_tab.controller, 'exit');
      return true;
    }
    if (_finding) {
      _closeFind();
      return true;
    }
    if (_addressFocus.hasFocus) {
      _addressFocus.unfocus();
      return true;
    }
    final t = _tab;
    if (t.canBack && t.controller != null) {
      unawaited(_goBack(t));
      return true;
    }
    if (_tabs.length > 1 || !t.isStart) {
      final toHub = t.backToHub;
      if (toHub) {
        _closeTab(_current);
        widget.nav.select(AppTab.macro);
      } else {
        unawaited(_leaveSliding(() => _closeTab(_current)));
      }
      return true;
    }
    return false;
  }

  // ---------------------------------------------------------- tìm trong trang

  void _openFind() {
    if (_tab.isStart) return;
    setState(() => _finding = true);
  }

  void _closeFind() {
    _tab.controller?.clearMatches();
    _find.clear();
    setState(() => _finding = false);
  }

  // --------------------------------------------------------------- menu

  String _siteOf(String host) {
    final parts = host.split('.');
    if (parts.length <= 2) return host;
    const second = {'co', 'com', 'net', 'org', 'gov', 'edu'};
    final n = parts[parts.length - 2].length <= 3 &&
            second.contains(parts[parts.length - 2])
        ? 3
        : 2;
    return parts.sublist(parts.length - n).join('.');
  }

  Future<void> _clearData() async {
    final ok = await showNeoFloatingDialog<bool>(
      context: context,
      builder: (ctx) => Padding(
        padding: const EdgeInsets.all(18),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Text('Xóa dữ liệu duyệt web?',
                style: TextStyle(fontSize: 17, fontWeight: FontWeight.w900)),
            const SizedBox(height: 8),
            Text(
                'Xóa cookie, bộ nhớ đệm và lịch sử. Bạn sẽ bị đăng xuất khỏi các trang. Yêu thích được giữ lại.'
                '${YtJar.separate && !YtJar.webShare ? ' Đăng nhập YouTube và YouTube Music không bị ảnh hưởng.' : ''}',
                style: const TextStyle(fontSize: 13.5, height: 1.4)),
            const SizedBox(height: 16),
            Row(
              children: [
                Expanded(
                  child: NeoBlockButton(
                      text: 'Hủy', onTap: () => Navigator.of(ctx).pop(false)),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: NeoBlockButton(
                    text: 'Xóa',
                    fill: AppColors.coralRed,
                    foreground: Colors.white,
                    onTap: () => Navigator.of(ctx).pop(true),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
    if (ok != true) return;
    await CookieManager.instance().deleteAllCookies();
    await InAppWebViewController.clearAllCache();
    // YouTube và YouTube Music có kho riêng, giữ nguyên. Đang dùng chung (hoặc máy chưa tách được) thì
    // xoá dữ liệu lướt web cũng đăng xuất YouTube.
    if (YtJar.shared) await YtJar.clear();
    if (!YtJar.separate || YtJar.webShare) {
      await YtmSession.i.clear();
      YtAccount.i.changed();
    }
    web.clearHistory();
    if (mounted) showToast(context, 'Đã xóa dữ liệu duyệt web.');
  }

  /// Vào trang có chứng chỉ sai: phải đồng ý 2 lần, chỉ nhớ tới khi đóng app.
  Future<void> _proceedInsecure(BrowserTab t) async {
    final host = t.sslHost;
    if (!await _ask('Kết nối không an toàn',
        'Chứng chỉ của $host không hợp lệ. Người khác có thể xem được những gì bạn gửi và nhận ở trang này.',
        'Tiếp tục', 'Quay lại')) {
      return;
    }
    if (!await _ask('Bạn chắc chắn muốn vào $host?',
        'Đừng nhập mật khẩu, số thẻ hay thông tin riêng ở trang này.', 'Vẫn vào', 'Hủy')) {
      return;
    }
    if (!mounted || t.sslHost != host) return;
    web.sslAllowed.add(host);
    setState(() => t.error = '');
    t.controller?.reload();
  }

  // --------------------------------------------- đăng nhập cùng YouTube

  bool _askedShare = false;

  /// Vừa vào trang đăng nhập Google: hỏi có dùng luôn tài khoản YouTube không (mỗi lần mở app hỏi một lần).
  Future<void> _offerShare(BrowserTab t, Uri? url) async {
    if (!YtJar.separate || YtJar.webShare || _askedShare || t.incognito || !identical(t, _tab)) return;
    if (url == null || url.host != 'accounts.google.com') return;
    if (!RegExp('signin|ServiceLogin|oauth|AccountChooser', caseSensitive: false).hasMatch(url.path)) return;
    _askedShare = true;
    await _enableShare(back: _backFrom(url));
  }

  /// Trang cần quay lại sau khi đăng nhập (tham số continue của Google), không có thì Google.
  String _backFrom(Uri? url) {
    final next = Uri.tryParse(url?.queryParameters['continue'] ?? '');
    return next != null && next.scheme == 'https' && isAccountSite(next.toString())
        ? next.toString()
        : 'https://www.google.com';
  }

  Future<bool> _ask(String title, String body, String yes, String? no) async =>
      mounted &&
      await showDialog<bool>(
            context: context,
            builder: (ctx) => AlertDialog(
              title: Text(title),
              content: Text(body),
              actions: [
                if (no != null) TextButton(onPressed: () => Navigator.of(ctx).pop(false), child: Text(no)),
                TextButton(onPressed: () => Navigator.of(ctx).pop(true), child: Text(yes)),
              ],
            ),
          ) ==
          true;

  Future<bool> _hasGoogle() async =>
      (await YtJar.cookies('https://www.google.com')).any((c) => c.name == 'SID' || c.name == 'SAPISID');

  Future<void> _enableShare({String? back}) async {
    final ok = await _ask(
        'Đồng bộ với tài khoản YouTube?',
        'Lướt web sẽ đăng nhập bằng đúng tài khoản Google đang dùng ở YouTube. Trong lúc bật, các trang khác '
            'bạn đã đăng nhập riêng khi lướt web sẽ tạm ở trạng thái chưa đăng nhập; tắt đi là có lại.',
        'Đăng nhập với YouTube',
        'Đăng nhập thủ công');
    if (!ok || !mounted) return;
    if (!await _hasGoogle()) {
      if (!mounted) return;
      await Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => const YtLoginPage()));
      YtAccount.i.changed();
      if (!await _hasGoogle()) {
        if (mounted) showToast(context, 'Chưa đăng nhập YouTube nên chưa đồng bộ.');
        return;
      }
    }
    await _applyShare(true, back: back);
    if (!mounted) return;
    var who = '';
    try {
      final me = await YtAccount.i.me().timeout(const Duration(seconds: 15));
      who = [me.name, me.handle].where((e) => e.isNotEmpty).join(' · ');
    } catch (_) {}
    await _ask(
        'Đã đăng nhập trên lướt web',
        '${who.isEmpty ? 'Đang dùng tài khoản Google của YouTube.' : 'Tài khoản: $who'}\n\n'
            'Tắt trong menu lướt web: "Tắt đăng nhập cùng YouTube".',
        'Xong',
        null);
  }

  /// Đổi kho đăng nhập: khung web chỉ chọn được kho lúc tạo nên phải tạo lại các tab.
  Future<void> _applyShare(bool v, {String? back}) async {
    final current = _tab;
    await YtJar.setWebShare(v);
    if (!mounted) return;
    VideoCtl.instance.reset();
    setState(() {
      _miniTab = null;
      for (final t in _tabs) {
        if (identical(t, current) && back != null) t.url = back;
        if (t.controller == null) continue;
        BgAudio.instance.release(t.controller);
        t.gen++;
        t.controller = null;
        t.windowId = null;
        t.loading = false;
        t.canBack = false;
        t.canForward = false;
      }
    });
  }

  bool _openingMenu = false;

  Future<void> _menu() async {
    if (_openingMenu) return;
    final held = _freezable;
    if (held) {
      _openingMenu = true;
      await _freeze.hold(_tab, wait: const Duration(milliseconds: 350));
      _openingMenu = false;
      if (!mounted) return;
    }
    final t = _tab;
    final marked = web.isBookmarked(t.url);
    final page = !t.isStart && t.url.startsWith('http');
    await showNeoMenu(context, [
      if (page) ...[
        NeoMenuItem(
            (t.translator?.on ?? false) ? 'Xem bản gốc (tắt dịch)' : 'Dịch trang sang tiếng Việt',
            PhosphorIconsDuotone.translate,
            _translate),
        NeoMenuItem('Tìm trong trang', PhosphorIconsDuotone.fileMagnifyingGlass, _openFind),
        NeoMenuItem('Chia sẻ trang', PhosphorIconsDuotone.shareNetwork,
            () => Share.share(t.url, subject: t.label)),
      ],
      NeoMenuItem(
          'Các tab (${_tabs.length})',
          PhosphorIconsDuotone.tabs,
          _openTabs),
      if (t.canForward)
        NeoMenuItem('Trang sau', PhosphorIconsDuotone.arrowRight,
            () => _goForward(t)),
      NeoMenuItem('Tab mới', PhosphorIconsDuotone.plusSquare, _newTab),
      if (YtJar.separate)
        NeoMenuItem(
            YtJar.webShare ? 'Tắt đăng nhập cùng YouTube' : 'Bật đăng nhập cùng YouTube',
            PhosphorIconsDuotone.userCircle,
            () => YtJar.webShare ? _applyShare(false) : _enableShare()),
      NeoMenuItem('Tab riêng tư', PhosphorIconsDuotone.eyeSlash,
          () => _newTab(incognito: true)),
      if (!t.isStart)
        NeoMenuItem(marked ? 'Bỏ yêu thích' : 'Thêm vào yêu thích',
            PhosphorIconsDuotone.star, () {
          web.toggleBookmark(t.label, t.url);
          setState(() {});
        }, filled: marked),
      if (!t.isStart && t.url.startsWith('http'))
        NeoMenuItem(
            _shelfKeyFor(t) != null
                ? 'Cập nhật link trong Tủ phim'
                : 'Lưu vào Tủ phim',
            PhosphorIconsDuotone.filmReel,
            () => _saveToShelf(t)),
      if (!t.isStart && t.url.startsWith('http'))
        NeoMenuItem('Thêm trang này vào Nguồn phim', PhosphorIconsDuotone.globeSimple,
            () => _addSource(t)),
      if (_closedTabs.isNotEmpty)
        NeoMenuItem('Mở lại tab vừa đóng (${_closedTabs.length})', PhosphorIconsDuotone.clockCounterClockwise, () {
          final u = _closedTabs.removeLast();
          _newTab(url: u);
        }),
      NeoMenuItem('Yêu thích và lịch sử', PhosphorIconsDuotone.bookmarksSimple, () {
        showBookmarksAndHistory(context, onOpen: _openInCurrent);
      }),
      NeoMenuItem(
          web.desktop ? 'Tắt trang web máy tính' : 'Bật trang web máy tính',
          PhosphorIconsDuotone.desktop,
          () {
        web.setDesktop(!web.desktop);
        for (final tab in _tabs) {
          tab.controller?.reload();
        }
      }),
      NeoMenuItem(web.pageSkin ? 'Tắt nền theo giao diện app' : 'Bật nền theo giao diện app',
          PhosphorIconsDuotone.swatches, () => web.setPageSkin(!web.pageSkin)),
      NeoMenuItem(
          web.darkWeb ? 'Tắt chế độ tối cho trang web' : 'Bật chế độ tối cho trang web',
          web.darkWeb ? PhosphorIconsDuotone.sun : PhosphorIconsDuotone.moon, () {
        web.setDarkWeb(!web.darkWeb);
        for (final tab in _tabs) {
          tab.controller?.evaluateJavascript(
              source: web.darkWeb ? darkWebOnJs : darkWebOffJs);
        }
      }),
      if (!t.isStart && t.url.startsWith('http')) ...[
        NeoMenuItem(t.pinned ? 'Bỏ ghim tab' : 'Ghim tab',
            PhosphorIconsDuotone.pushPin,
            () => _pinTab(_current), filled: t.pinned),
        NeoMenuItem('Lưu trang thành PDF', PhosphorIconsDuotone.filePdf, _savePdf),
        NeoMenuItem('Chụp màn hình trang', PhosphorIconsDuotone.camera, _shot),
      ],
      NeoMenuItem('Hình trong hình', PhosphorIconsDuotone.pictureInpicture, _pip),
      NeoMenuItem('Quyền của trang', PhosphorIconsDuotone.lockKey,
          () => showSitePermissions(context)),
      NeoMenuItem(
          web.bgAudio ? 'Tắt nghe nền' : 'Bật nghe nền',
          web.bgAudio
              ? PhosphorIconsDuotone.speakerSimpleSlash
              : PhosphorIconsDuotone.headphones, () {
        web.bgAudio = !web.bgAudio;
        BgAudio.instance.enabled = web.bgAudio;
        web.save();
        showToast(
            context,
            web.bgAudio
                ? 'Nghe nền bật: tắt màn hình hay thoát app vẫn nghe tiếp, có nút trên thông báo.'
                : 'Đã tắt nghe nền.');
      }),
      if (!t.isStart && t.url.startsWith('http'))
        NeoMenuItem('Chế độ đọc', PhosphorIconsDuotone.bookOpenText, () async {
          final r = await t.controller?.evaluateJavascript(source: readerJs);
          if (r == 'none' && mounted) {
            showToast(context, 'Trang này không có bài viết để đọc.');
          }
        }),
      NeoMenuItem(
          web.antiTrack ? 'Tắt chống theo dõi nâng cao' : 'Bật chống theo dõi nâng cao',
          PhosphorIconsDuotone.shieldCheck, () {
        web.setAntiTrack(!web.antiTrack);
        showToast(context, 'Mở lại trang để áp dụng.');
      }),
      NeoMenuItem(
          web.httpsUpgrade ? 'Tắt tự nâng lên HTTPS' : 'Bật tự nâng lên HTTPS',
          PhosphorIconsDuotone.lockSimple,
          () => web.setHttpsUpgrade(!web.httpsUpgrade)),
      NeoMenuItem(
          web.videoCtl ? 'Tắt điều khiển video của app' : 'Bật điều khiển video của app',
          PhosphorIconsDuotone.youtubeLogo, () {
        web.setVideoCtl(!web.videoCtl);
        showToast(context, 'Mở lại trang để áp dụng.');
      }),
      NeoMenuItem(
          VideoCtl.auto ? 'Tắt tự phóng to khi phát video' : 'Bật tự phóng to khi phát video',
          PhosphorIconsDuotone.cornersOut, () {
        VideoCtl.setAuto(!VideoCtl.auto);
        showToast(context, 'Mở lại trang để áp dụng.');
      }),
      NeoMenuItem('Dạy nút phóng to cho trình phát', PhosphorIconsDuotone.cursorClick, () {
        VideoCtl.startLearn(_tab.controller);
      }),
      NeoMenuItem('Quên các nút đã dạy', PhosphorIconsDuotone.arrowCounterClockwise, () {
        VideoCtl.forget();
        showToast(context, 'Đã xóa. Mở lại trang để áp dụng.');
      }),
      NeoMenuItem('Script của bạn', PhosphorIconsDuotone.code,
          () => showUserScripts(context)),
      NeoMenuItem('Sao lưu và khôi phục', PhosphorIconsDuotone.cloudArrowUp,
          () => showBackup(context)),
      NeoMenuItem('Tải xuống', PhosphorIconsDuotone.downloadSimple,
          () => showDownloads(context)),
      NeoMenuItem(FrameMeter.on.value ? 'Tắt đo khung hình' : 'Bật đo khung hình', PhosphorIconsDuotone.gauge,
          FrameMeter.toggle),
      NeoMenuItem('Cỡ chữ: ${web.textZoom}%', PhosphorIconsDuotone.textT, () {
        const steps = [80, 100, 120, 150, 180];
        final i = steps.indexWhere((v) => v > web.textZoom);
        web.setTextZoom(i < 0 ? steps.first : steps[i]);
      }),
      NeoMenuItem(
          web.pullRefresh ? 'Tắt kéo trang xuống để tải lại' : 'Bật kéo trang xuống để tải lại',
          PhosphorIconsDuotone.arrowLineDown,
          () => web.setPullRefresh(!web.pullRefresh)),
      NeoMenuItem(
          web.directDraw ? 'Cuộn mượt: đang bật' : 'Cuộn mượt: đang tắt',
          PhosphorIconsDuotone.lightning, () {
        web.setDirectDraw(!web.directDraw);
        showToast(context, 'Áp dụng khi mở tab mới hoặc mở lại ứng dụng.');
      }),
      NeoMenuItem('Chặn quảng cáo', PhosphorIconsDuotone.shield, _shield),
      NeoMenuItem('Cài đặt giao diện chung', PhosphorIconsDuotone.slidersHorizontal, () {
        Navigator.of(context).push(lumiaRoute<void>((_) => const AppSettingsScreen()));
      }),
      if (!t.isStart)
        NeoMenuItem('Sao chép địa chỉ', PhosphorIconsDuotone.copy, () {
          Clipboard.setData(ClipboardData(text: t.url));
          showToast(context, 'Đã sao chép địa chỉ.');
        }),
      NeoMenuItem('Xóa dữ liệu duyệt web', PhosphorIconsDuotone.broom,
          _clearData,
          color: AppColors.coralRed),
    ]);
    _unholdWeb(held);
  }

  void _shield() => showShieldSheet(context, host: _tab.host);

  // ---------------------------------------------------------- thanh trên

  /// Thanh tìm trong trang (kính lỏng), hiện phía trên nội dung.
  Widget _findBar(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(10, 0, 10, 6),
      child: GlassBox(
        blur: 0,
        height: 40,
        padding: const EdgeInsets.only(left: 14, right: 4),
        child: Row(
          children: [
            Expanded(
              child: TextField(
                controller: _find,
                autofocus: true,
                textInputAction: TextInputAction.search,
                style: const TextStyle(fontSize: 13.5),
                decoration: const InputDecoration(
                  isDense: true,
                  filled: false,
                  border: InputBorder.none,
                  enabledBorder: InputBorder.none,
                  focusedBorder: InputBorder.none,
                  contentPadding: EdgeInsets.zero,
                  hintText: 'Tìm trong trang',
                ),
                onChanged: (v) => _tab.controller?.findAllAsync(find: v),
                onSubmitted: (_) => _tab.controller?.findNext(forward: true),
              ),
            ),
            IconButton(
              iconSize: 20,
              visualDensity: VisualDensity.compact,
              onPressed: () => _tab.controller?.findNext(forward: false),
              icon: const PhosphorIcon(PhosphorIconsDuotone.caretUp),
            ),
            IconButton(
              iconSize: 20,
              visualDensity: VisualDensity.compact,
              onPressed: () => _tab.controller?.findNext(forward: true),
              icon: const PhosphorIcon(PhosphorIconsDuotone.caretDown),
            ),
            IconButton(
              iconSize: 18,
              visualDensity: VisualDensity.compact,
              onPressed: _closeFind,
              icon: const PhosphorIcon(PhosphorIconsDuotone.x),
            ),
          ],
        ),
      ),
    );
  }

  /// Ô địa chỉ phía trên hàng nút: bấm để gõ địa chỉ hoặc từ khóa, có nút sao chép và tải lại.
  Widget _addressBar(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final t = _tab;
    Widget tap(PhosphorDuotoneIconData icon, String tip, VoidCallback onTap) => Tooltip(
          message: tip,
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: onTap,
            child: SizedBox(
              width: 36,
              height: kWebAddressH,
              child: Center(child: PhosphorIcon(icon, size: 18, color: cs.onSurface)),
            ),
          ),
        );
    void copy() {
      Clipboard.setData(ClipboardData(text: t.url));
      showToast(context, 'Đã sao chép địa chỉ.');
    }

    // Tên trang đậm, phần đường dẫn phía sau mờ hơn.
    final uri = Uri.tryParse(t.url);
    final host = t.host.isNotEmpty ? t.host : t.url;
    var rest = '';
    if (uri != null && t.host.isNotEmpty) {
      rest = '${uri.path == '/' ? '' : uri.path}${uri.hasQuery ? '?${uri.query}' : ''}';
      try {
        rest = Uri.decodeFull(rest);
      } catch (_) {}
    }
    return Row(
      children: [
        Expanded(
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: _openSearch,
            onLongPress: copy,
            child: SizedBox(
              height: kWebAddressH,
              child: Row(
                children: [
                  const SizedBox(width: 8),
                  PhosphorIcon(PhosphorIconsDuotone.magnifyingGlass, size: 17, color: cs.onSurfaceVariant),
                  const SizedBox(width: 9),
                  // Trang không mã hoá thì báo rõ.
                  if (t.url.startsWith('http://'))
                    Padding(
                      padding: const EdgeInsets.only(right: 4),
                      child: PhosphorIcon(PhosphorIconsDuotone.warning, size: 15, color: cs.error),
                    ),
                  Expanded(
                    child: Text.rich(
                      TextSpan(children: [
                        TextSpan(
                            text: host,
                            style: TextStyle(fontWeight: FontWeight.w700, color: cs.onSurface)),
                        TextSpan(
                            text: rest,
                            style: TextStyle(fontWeight: FontWeight.w500, color: cs.onSurfaceVariant)),
                      ]),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontSize: 13.5),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
        tap(PhosphorIconsDuotone.copy, 'Sao chép địa chỉ', copy),
        tap(t.loading ? PhosphorIconsDuotone.x : PhosphorIconsDuotone.arrowClockwise,
            t.loading ? 'Dừng tải' : 'Tải lại', () {
          if (t.loading) {
            t.controller?.stopLoading();
            setState(() => t.loading = false);
          } else {
            t.controller?.reload();
          }
          widget.nav.bump();
        }),
      ],
    );
  }

  // ------------------------------------------------------------- WebView

  Future<NavigationActionPolicy> _onNavigate(
      BrowserTab t, NavigationAction action) async {
    final uri = action.request.url;
    if (uri == null) return NavigationActionPolicy.ALLOW;
    if (action.isForMainFrame && _closeAdWindow(t, uri.toString())) return NavigationActionPolicy.CANCEL;
    final scheme = uri.scheme;
    if (scheme == 'tel' || scheme == 'mailto' || scheme == 'sms') {
      // Chỉ mở ứng dụng gọi/thư khi người dùng tự bấm; trang tự động bật thì bỏ qua.
      if (action.hasGesture == true) {
        launchUrl(Uri.parse(uri.toString()), mode: LaunchMode.externalApplication);
      }
      return NavigationActionPolicy.CANCEL;
    }
    // Trang tự chuyển cả màn sang data: là chiêu giả mạo trang; chỉ cho khi người dùng tự bấm.
    if (scheme == 'data' && action.isForMainFrame && action.hasGesture != true) {
      return NavigationActionPolicy.CANCEL;
    }
    const allowed = {'http', 'https', 'about', 'data', 'blob', 'javascript'};
    if (!allowed.contains(scheme)) {
      // Chỉ xử lý khi người dùng tự bấm; trang tự bật ứng dụng khác thường là quảng cáo.
      if (action.hasGesture == true) _openOutside(t, uri.toString());
      return NavigationActionPolicy.CANCEL;
    }
    // Đặt trước các bước tự tải lại bên dưới, vì link tải bằng loadUrl không qua đây nữa.
    if (web.adblock && action.isForMainFrame && (scheme == 'http' || scheme == 'https')) {
      final from = Uri.tryParse(t.url)?.host ?? '';
      final to = uri.host;
      if (from.isNotEmpty &&
          to.isNotEmpty &&
          _siteOf(from) != _siteOf(to) &&
          !web.isExcepted(from) &&
          DateTime.now().isAfter(t.trustUntil) &&
          !_tappedTo(t, uri) &&
          !_redirector(t.url, to) &&
          !isSignInPage(uri.toString())) {
        // Bộ chặn không còn trả trang trắng cho trang chính, nên chặn ở đây và báo rõ.
        var adPage = web.isAdHost(to) && !(action.isRedirect == true && _justTapped(t));
        // Người dùng vừa tự chạm: đợi tin báo link để không chặn nhầm link thật.
        if (adPage && action.hasGesture == true) {
          await _awaitTapReport();
          adPage = !_tappedTo(t, uri);
        }
        if (adPage) {
          _blocked(t, uri.toString(), 'Đã chặn trang quảng cáo: $to');
          return NavigationActionPolicy.CANCEL;
        }
        if (web.blockRedirects && action.hasGesture == false && action.isRedirect != true) {
          _blocked(t, uri.toString(), 'Đã chặn trang tự chuyển sang $to');
          return NavigationActionPolicy.CANCEL;
        }
      }
    }
    // Tự nâng http lên https; nếu trang không có https thì quay lại http (xem onReceivedError).
    if (scheme == 'http' && action.isForMainFrame && web.httpsUpgrade) {
      final host = uri.host;
      final local = host == 'localhost' ||
          host.endsWith('.local') ||
          RegExp(r'^\d{1,3}(\.\d{1,3}){3}$').hasMatch(host);
      if (host.isNotEmpty && !local && !web.httpFallback.contains(host)) {
        t.upgradedHost = host;
        t.controller?.loadUrl(
            urlRequest: URLRequest(
                url: WebUri(uri.toString().replaceFirst('http://', 'https://'))));
        return NavigationActionPolicy.CANCEL;
      }
    }
    // Bỏ tham số theo dõi (utm_, fbclid, gclid...) rồi mở lại link sạch.
    if (web.antiTrack && action.isForMainFrame && (scheme == 'http' || scheme == 'https')) {
      final clean = AdBlock.stripTracking(Uri.parse(uri.toString()));
      if (clean != null) {
        t.controller?.loadUrl(urlRequest: URLRequest(url: WebUri(clean.toString())));
        return NavigationActionPolicy.CANCEL;
      }
    }
    return NavigationActionPolicy.ALLOW;
  }

  /// Khung xác minh "bạn là con người" của Cloudflare phải thấy trình duyệt nguyên bản, chèn mã vào đó
  /// thì tích xong cứ quay lại từ đầu.
  static String _outsideChallenge(String js) =>
      "if (location.hostname !== 'challenges.cloudflare.com') {\n$js\n}";

  /// Cửa sổ mới dẫn sang trang khác hẳn trang đang xem thường là quảng cáo. Trang đăng nhập thì cho qua.
  bool _isAdWindow(BrowserTab from, String link) {
    final here = Uri.tryParse(from.url)?.host ?? '';
    final to = Uri.tryParse(link);
    if (!web.blockPopups || here.isEmpty || web.isExcepted(here)) return false;
    if (to == null || !to.scheme.startsWith('http') || to.host.isEmpty) return false;
    // Người dùng tự chạm đúng link đó thì mở, trừ khi là tên miền quảng cáo.
    if (_tappedTo(from, to) && !web.isAdHost(to.host)) return false;
    return _siteOf(here) != _siteOf(to.host) && !isSignInPage(link);
  }

  /// Cửa sổ mở trống rồi mới chuyển tới quảng cáo: đóng lại và quay về tab đang lướt.
  bool _closeAdWindow(BrowserTab t, String link) {
    final from = t.opener;
    if (from == null || !link.startsWith('http')) return false;
    t.opener = null;
    if (!_isAdWindow(from, link)) return false;
    // Đợi xong lượt gọi của WebView rồi mới gỡ nó đi.
    scheduleMicrotask(() {
      final i = _tabs.indexOf(t);
      if (!mounted || i < 0) return;
      _closeTab(i);
      final back = _tabs.indexOf(from);
      if (back >= 0) setState(() => _current = back);
      _syncAddress();
      _adBlocked(link);
    });
    return true;
  }

  /// Tin "vừa chạm link" từ trang đến sau yêu cầu mở trang một chút: đợi nó rồi mới quyết định chặn.
  static Future<void> _awaitTapReport() => Future<void>.delayed(const Duration(milliseconds: 250));

  bool _justTapped(BrowserTab t) =>
      DateTime.now().difference(t.tappedAt) < const Duration(seconds: 10);

  /// Người dùng vừa tự chạm một link thật dẫn tới [to].
  bool _tappedTo(BrowserTab t, Uri to) {
    if (!_justTapped(t) || to.host.isEmpty) return false;
    final link = Uri.tryParse(t.tapped);
    if (link == null || link.host.isEmpty) return false;
    return _siteOf(link.host) == _siteOf(to.host) || _redirector(t.tapped, to.host);
  }

  /// [via] là địa chỉ trung gian có ghi sẵn trang đích [host] (kiểu google.com/url?q=…).
  bool _redirector(String via, String host) {
    final u = Uri.tryParse(via);
    if (u == null) return false;
    if (u.host == 't.co') return true;
    try {
      return u.queryParameters.values.any((v) => Uri.tryParse(v)?.host == host);
    } catch (_) {
      return false;
    }
  }

  void _snack(String message, String label, VoidCallback onPressed) {
    ScaffoldMessenger.maybeOf(context)
      ?..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(
        content: Text(message),
        behavior: SnackBarBehavior.floating,
        // Nằm trên ô địa chỉ và hàng nút, không che gì.
        margin: const EdgeInsets.fromLTRB(
            12, 0, 12, kDockBottom + kDockHeight + kDockGap + kWebAddressH + 10),
        duration: const Duration(seconds: 5),
        persist: false,
        action: SnackBarAction(label: label, onPressed: onPressed),
      ));
  }

  static DateTime _trustFrom() => DateTime.now().add(const Duration(seconds: 10));

  void _openTrusted(String link) {
    _newTab(url: link);
    _tabs.last.trustUntil = _trustFrom();
  }

  /// Báo đã chặn, kèm nút mở nếu đó là link người dùng thật sự muốn.
  void _adBlocked(String link) {
    if (!mounted) return;
    _snack('Đã chặn tab quảng cáo: ${Uri.tryParse(link)?.host ?? ''}', 'Vẫn mở', () {
      if (mounted) _openTrusted(link);
    });
  }

  /// Báo rõ vừa chặn một lần chuyển trang, kèm nút vào thẳng trang đó.
  void _blocked(BrowserTab t, String link, String message) {
    if (!mounted) return;
    _snack(message, 'Vẫn mở', () {
      if (!mounted) return;
      if (!_tabs.contains(t)) return _openTrusted(link);
      t.trustUntil = _trustFrom();
      t.controller?.loadUrl(urlRequest: URLRequest(url: WebUri(link)));
    });
  }

  /// Link mở ứng dụng khác (intent://, market://, zalo://…) do người dùng bấm: có trang web
  /// dự phòng thì vào luôn trang đó, không thì hỏi có mở ứng dụng không.
  void _openOutside(BrowserTab t, String link) {
    if (!mounted) return;
    var target = link;
    if (link.startsWith('intent:')) {
      final back = RegExp(r'S\.browser_fallback_url=([^;]+)').firstMatch(link)?.group(1);
      if (back != null) {
        try {
          final url = Uri.decodeComponent(back);
          if (url.startsWith('http')) {
            t.controller?.loadUrl(urlRequest: URLRequest(url: WebUri(url)));
            return;
          }
        } catch (_) {}
      }
      final scheme = RegExp(r';scheme=([^;]+)').firstMatch(link)?.group(1);
      final end = link.indexOf('#Intent');
      // intent://may-chu/duong#Intent;scheme=abc;… nghĩa là abc://may-chu/duong
      if (scheme != null && end > 6) target = '$scheme${link.substring(6, end)}';
    }
    _snack('Trang muốn mở một ứng dụng khác', 'Mở', () async {
      var ok = false;
      try {
        ok = await launchUrl(Uri.parse(target), mode: LaunchMode.externalApplication);
      } catch (_) {}
      if (!ok && mounted) showToast(context, 'Máy không có ứng dụng mở được link này.');
    });
  }

  Widget _webView(BrowserTab t) {
    final scripts = UnmodifiableListView<UserScript>([
      if (web.darkWeb)
        UserScript(
          source: _outsideChallenge(darkWebOnJs),
          injectionTime: UserScriptInjectionTime.AT_DOCUMENT_START,
          forMainFrameOnly: true,
        ),
      UserScript(
        source: _tapScript,
        injectionTime: UserScriptInjectionTime.AT_DOCUMENT_END,
        forMainFrameOnly: true,
      ),
      UserScript(
        source: linkTapJs,
        injectionTime: UserScriptInjectionTime.AT_DOCUMENT_START,
        forMainFrameOnly: true,
      ),
      UserScript(
        source: _outsideChallenge(pressJs),
        injectionTime: UserScriptInjectionTime.AT_DOCUMENT_START,
        forMainFrameOnly: false,
      ),
      if (web.cosmeticUserScript case final hide?) hide,
      ...web.skinUserScripts,
      UserScript(
        source: _outsideChallenge(BgAudio.js),
        injectionTime: UserScriptInjectionTime.AT_DOCUMENT_START,
        forMainFrameOnly: false,
      ),
      if (web.videoCtl)
        UserScript(
          source: _outsideChallenge(VideoCtl.source),
          injectionTime: UserScriptInjectionTime.AT_DOCUMENT_START,
          forMainFrameOnly: false,
        ),
      if (web.antiTrack)
        UserScript(
          source: _outsideChallenge(AdBlock.privacyScript),
          injectionTime: UserScriptInjectionTime.AT_DOCUMENT_START,
          forMainFrameOnly: false,
        ),
      if (web.adblock && web.cosmetic)
        UserScript(
          source: cookieBannerJs,
          injectionTime: UserScriptInjectionTime.AT_DOCUMENT_END,
          forMainFrameOnly: true,
        ),
      if (web.adblock && web.youtubeAds)
        UserScript(
          source: AdBlock.youtubeScript,
          injectionTime: UserScriptInjectionTime.AT_DOCUMENT_START,
          forMainFrameOnly: true,
        ),
    ]);
    final gen = t.gen;
    bool stale() => gen != t.gen; // đã về trang chủ, khung này không còn thuộc tab
    return InAppWebView(
      key: ValueKey('tab${t.id}.$gen'),
      windowId: t.windowId,
      initialUrlRequest:
          t.windowId == null ? URLRequest(url: WebUri(t.url)) : null,
      initialSettings: _settingsFor(t),
      initialUserScripts: scripts,
      onWebViewCreated: (c) {
        if (stale()) return;
        t.controller = c;
        c.addJavaScriptHandler(
          handlerName: 'cubixTapLink',
          callback: (args) {
            if (args.isNotEmpty) {
              t.tapped = '${args.first}';
              t.tappedAt = DateTime.now();
            }
            return null;
          },
        );
        c.addJavaScriptHandler(
          handlerName: 'cwTr',
          callback: (args) => t.translator?.handle(args),
        );
        c.addJavaScriptHandler(
          handlerName: 'cubixCenterTap',
          callback: (_) {
            if (identical(t, _tab)) {
              final nav = widget.nav;
              if (nav.visible) {
                _chrome(false);
              } else {
                nav.setVisible(true);
              }
            }
            return null;
          },
        );
      },
      onScrollChanged: (c, x, y) {
        if (stale() || !identical(t, _tab)) return;
        final d = y - t.lastScrollY;
        t.lastScrollY = y;
        _sampleChrome(t, const Duration(milliseconds: 300));
        // Lướt lên (nội dung cuộn xuống) thì ẩn; lướt xuống thì hiện lại.
        if (d > 8) {
          // Vuốt lên: thanh địa chỉ thu lại thành nút tìm kiếm.
          if (widget.nav.addressOpen) {
            _addressFocus.unfocus();
            widget.nav.setAddressOpen(false);
          }
          _chrome(false);
        } else if (d < -8) {
          widget.nav.setVisible(true);
        }
      },
      onLoadStart: (c, url) {
        if (!mounted || stale()) return;
        if (_closeAdWindow(t, url?.toString() ?? '')) return;
        _slide.begin(t);
        BgAudio.instance.pageGone(c);
        t.translator?.pageStarted();
        setState(() {
          t.loading = true;
          t.progress = 0;
          t.error = '';
          t.sslHost = '';
          if (url != null) t.url = url.toString();
        });
        if (identical(t, _miniTab)) {
          VideoCtl.instance.reset();
          setState(() => _miniTab = null);
        } else if (identical(t, _tab) && VideoCtl.instance.fullscreen) {
          VideoCtl.instance.reset();
          _applyFullscreen(false);
        }
        if (identical(t, _tab)) _syncAddress();
        _offerShare(t, url);
      },
      onPageCommitVisible: (c, url) {
        if (!stale() && url?.toString() != 'about:blank') _slide.arrived(t);
      },
      onUpdateVisitedHistory: (c, url, isReload) {
        if (!mounted || url == null || stale()) return;
        if (!t.loading) _slide.moved(t);
        t.url = url.toString();
        if (identical(t, _tab)) _syncAddress();
        _sampleChrome(t, const Duration(milliseconds: 700));
      },
      onOverScrolled: (c, x, y, clampedX, clampedY) {
        if (!stale() && clampedY && y <= 0) t.overTop = true;
      },
      onProgressChanged: (c, p) {
        if (!mounted || stale()) return;
        // Tiến độ không hiện ở đâu trên màn hình nên chỉ ghi nhận, không dựng lại giao diện.
        t.progress = p / 100;
      },
      onTitleChanged: (c, title) {
        if (!mounted || stale() || t.title == (title ?? '')) return;
        setState(() => t.title = title ?? '');
      },
      onLoadStop: (c, url) async {
        if (stale()) return;
        if (url?.toString() != 'about:blank') _slide.arrived(t, done: true);
        if (web.darkWeb) c.evaluateJavascript(source: darkWebOnJs);
        // Cửa sổ do trang mở không nhận script gắn sẵn: chạy lại ở đây (chạy hai lần cũng không sao).
        if (web.pageSkin && !web.darkWeb) c.evaluateJavascript(source: pageSkinOnJs);
        if (web.adblock && web.cosmetic) {
          c.evaluateJavascript(source: floatingAdScript(web.exceptHosts));
        }
        t.translator?.pageLoaded();
        _sampleChrome(t, const Duration(milliseconds: 80));
        final back = await c.canGoBack();
        final fwd = await c.canGoForward();
        if (!mounted || stale()) return;
        setState(() {
          t.loading = false;
          t.progress = 1;
          t.canBack = back;
          t.canForward = fwd;
          if (url != null) t.url = url.toString();
        });
        if (!t.incognito) web.addHistory(t.title, t.url);
        // Script người dùng thêm không chạy ở trang đăng nhập và trang giữ tài khoản (đọc được cookie).
        if (t.url.startsWith('http') && !isSignInPage(t.url) && !isAccountSite(t.url)) {
          for (final s in UserScriptStore.instance.forUrl(t.url)) {
            c.evaluateJavascript(source: s.wrapped);
          }
        }
        // Tắt điều khiển video thì không biết đang xem gì: sang tập khác cùng trang web thì lưu link mới.
        // (Đang bật thì WatchTracker lo, để xem phim khác không đè lên bìa cũ.)
        final sk = t.shelfKey;
        if (sk != null && !web.videoCtl) {
          final it = MacroStore.instance.shelf[sk];
          if (it != null) {
            String h(String u) {
              final x = Uri.tryParse(u)?.host ?? '';
              return x.startsWith('www.') ? x.substring(4) : x;
            }
            if (h(it.url) == h(t.url)) {
              MacroStore.instance.updateWebResume(sk, t.url);
            }
          }
        }
        if (identical(t, _tab)) {
          _syncAddress();
        }
      },
      shouldOverrideUrlLoading: (c, action) async {
        if (stale()) return NavigationActionPolicy.CANCEL;
        // Người dùng tự bấm link: đè ảnh trang đang xem trước khi cho nó chuyển đi.
        if (action.isForMainFrame &&
            action.hasGesture == true &&
            action.isRedirect != true &&
            (action.request.url?.scheme.startsWith('http') ?? false)) {
          await _holdSlide(t);
        }
        return _onNavigate(t, action);
      },
      onCreateWindow: (c, action) async {
        if (!mounted || stale()) return false;
        final link = action.request.url?.toString() ?? '';
        var ad = _isAdWindow(t, link);
        if (ad && action.hasGesture == true) {
          await _awaitTapReport();
          if (!mounted || stale()) return false;
          ad = _isAdWindow(t, link);
        }
        if (ad) {
          _adBlocked(link);
          return false;
        }
        // Giới hạn số tab để trang không mở tràn làm treo máy: đầy thì mở ngay tại tab này.
        if (_tabs.length >= 40) {
          if (action.hasGesture == true && link.startsWith('http')) {
            showToast(context, 'Đã mở quá nhiều tab nên mở ngay tại tab này.');
            c.loadUrl(urlRequest: URLRequest(url: WebUri(link)));
          }
          return false;
        }
        // Link mở sang tab mới: cũng trượt, từ trang đang xem sang tab đó.
        final shot = action.hasGesture == true && link.startsWith('http') ? await _slideShot(t) : null;
        if (!mounted || stale()) return false;
        setState(() {
          _tabs.add(BrowserTab(
              id: _nextId++,
              windowId: action.windowId,
              incognito: t.incognito)
            // Link chưa rõ (about:blank): đợi trang đầu tiên rồi mới biết có phải quảng cáo.
            ..opener = link.startsWith('http') ? null : t
            ..fromSource = t.fromSource
            ..temporary = t.temporary
            ..backToHub = t.backToHub
            ..shelfKey = t.shelfKey);
          _current = _tabs.length - 1;
        });
        // Cửa sổ mới đi qua trang trống trước: chờ trang thật lâu hơn chút.
        if (shot != null) _slide.enter(_tab, shot, wait: const Duration(milliseconds: 3000));
        return true;
      },
      onCloseWindow: (c) {
        final i = _tabs.indexOf(t);
        if (i >= 0 && mounted && !stale()) _closeTab(i);
      },
      onDownloadStartRequest: (c, req) async {
        // Chống tải ngầm: hỏi trước, và bỏ qua yêu cầu lặp liên tiếp.
        final now = DateTime.now();
        _slide.cancel(); // link tải về: trang không chuyển
        if (stale() || _dlAsking || now.difference(_dlLast).inSeconds < 3) return;
        _dlAsking = true;
        final ok = await confirmDownload(
            context, req.suggestedFilename ?? '', t.host);
        _dlAsking = false;
        _dlLast = DateTime.now();
        if (!ok || !mounted) return;
        _download(req.url.toString(),
            name: req.suggestedFilename, ua: req.userAgent ?? '', referer: t.url);
      },
      // Quyền được hỏi theo trang thật sự đang xin (khung quảng cáo lồng bên trong không dùng ké quyền của trang chính).
      onPermissionRequest: (c, req) => handleWebPermission(
          context, req.origin.host.isNotEmpty ? req.origin.host : t.host, req,
          incognito: t.incognito),
      onGeolocationPermissionsShowPrompt: (c, origin) =>
          handleWebGeolocation(context, origin, incognito: t.incognito),
      onReceivedError: (c, request, error) async {
        if (request.isForMainFrame != true || stale()) return;
        final raw = '${error.description}';
        if (raw.toUpperCase().contains('ERR_ABORTED')) return;
        _slide.cancel();
        final failHost = request.url.host;
        if (t.upgradedHost.isNotEmpty && failHost == t.upgradedHost) {
          // Trang không có https: hỏi trước khi quay lại http cho host này.
          t.upgradedHost = '';
          final httpUrl = request.url.toString().replaceFirst('https://', 'http://');
          final ok = mounted && await confirmHttp(context, failHost);
          if (stale()) return;
          if (ok) {
            web.httpFallback.add(failHost);
            t.controller?.loadUrl(urlRequest: URLRequest(url: WebUri(httpUrl)));
          } else if (mounted) {
            setState(() {
              t.loading = false;
              t.error = '$failHost không hỗ trợ https nên mình không mở để bảo vệ dữ liệu của bạn.';
            });
          }
          return;
        }
        if (!mounted) return;
        setState(() {
          t.loading = false;
          t.error = friendlyWebError(raw);
        });
      },
      onReceivedServerTrustAuthRequest: (c, challenge) async {
        final host = challenge.protectionSpace.host;
        // Chứng chỉ sai thì huỷ, trừ host người dùng đã tự xác nhận 2 lần (không áp dụng cho trang đăng nhập).
        if (web.sslAllowed.contains(host) && !isSignInPage(host)) {
          return ServerTrustAuthResponse(
              action: ServerTrustAuthResponseAction.PROCEED);
        }
        if (mounted && !stale()) {
          setState(() {
            t.loading = false;
            t.sslHost = host;
            t.error = friendlyWebError('SSL');
          });
        }
        return ServerTrustAuthResponse(
            action: ServerTrustAuthResponseAction.CANCEL);
      },
      onLongPressHitTestResult: (c, hit) => _onLongPress(t, c, hit),
      onConsoleMessage: (c, m) {
        if (!stale()) {
          unawaited(WatchTracker.onConsole(t, c, m.message, toast: (s) {
            if (mounted) showToast(context, s);
          }));
          AutoWatch.onConsole(t, c, m.message);
        }
        final mini = _miniTab;
        if (mini != null && !identical(t, mini)) {
          // Đang có video thu nhỏ: tab khác không được tự phóng to đè lên.
          if (m.message == '${VideoCtl.fsPrefix}1') VideoCtl.send(c, 'exit');
          if (m.message.startsWith('__cw:') && !m.message.startsWith(BgAudio.prefix)) return;
        } else if (identical(t, mini ?? _tab) &&
            VideoCtl.instance.handle(m.message, (on) => _onFs(t, on),
                controller: c,
                onLearned: (host, sel) {
                  if (mounted) showToast(context, 'Đã nhớ nút phóng to của $host. Lần sau tự bấm.');
                })) {
          return;
        }
        if (m.message.startsWith(BgAudio.prefix)) {
          BgAudio.instance.onMessage(c, m.message);
        }
      },
      onEnterFullscreen: (c) async {
        // Trang vào toàn màn hình gốc (hay bị trắng xóa): thoát ra và dùng toàn màn hình giả của app.
        if (web.videoCtl) {
          try {
            final r = await c.evaluateJavascript(
                source: 'window.__cwNative ? window.__cwNative() : false');
            if ('$r' == 'true') return;
          } catch (_) {}
        }
        widget.nav.immersive.value = true;
        SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky);
        VideoAssist.setLandscape(true);
      },
      onExitFullscreen: (c) {
        widget.nav.immersive.value = false;
        SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
        VideoAssist.reset();
      },
    );
  }

  Widget _body(BrowserTab t) {
    if (t.isStart) {
      return StartPage(
        onOpen: (url) => _openInCurrent(url),
        onFocusAddress: _openSearch,
        onSubmit: _go,
        onTabs: _openTabs,
        onMenu: _menu,
        tabCount: _tabs.length,
        onYouTube: () {
          widget.nav.goDock(DockId.youtube);
          widget.nav.setYtDock(false);
        },
        onMusic: () => widget.nav.goDock(DockId.music),
      );
    }
    // Luôn giữ cùng cấu trúc: hiện trang lỗi không làm dựng lại (tải lại) trang web.
    return Stack(
      fit: StackFit.expand,
      children: [
        _PullRefresh(
          tab: t,
          enabled: web.pullRefresh && t.error.isEmpty,
          onRefresh: () => t.controller?.reload(),
          child: Unzoomed(child: _webView(t)),
        ),
        if (t.error.isNotEmpty) WebErrorPage(
          message: t.error,
          url: t.url,
          onRetry: () {
            setState(() => t.error = '');
            t.controller?.reload();
          },
          insecure: t.sslHost.isNotEmpty,
          onProceed: t.sslHost.isEmpty || isSignInPage(t.sslHost) ? null : () => _proceedInsecure(t),
        ),
      ],
    );
  }

  // ---- Màu phần trên cùng của trang, tô cho dải thanh trạng thái

  /// Đo màu nền ở mép trên của trang (không có thì theo theme-color) và ngôn ngữ của trang.
  static const _probeJs = r'''(function(){try{
  var v=document.createElement('canvas');v.width=v.height=1;var x=v.getContext('2d',{willReadFrequently:true});
  function px(c){if(!c||c==='transparent')return null;x.fillStyle='#010203';x.fillStyle=c;
    if(x.fillStyle==='#010203')return null;x.clearRect(0,0,1,1);x.fillRect(0,0,1,1);
    var d=x.getImageData(0,0,1,1).data;return d[3]<200?null:d[0]+','+d[1]+','+d[2];}
  var c=null,el=document.elementFromPoint(window.innerWidth/2,1);
  while(el&&!c){c=px(getComputedStyle(el).backgroundColor);el=el.parentElement;}
  if(!c){var m=document.querySelector('meta[name="theme-color"]');if(m)c=px(m.getAttribute('content'));}
  return JSON.stringify({c:c||'255,255,255',l:(document.documentElement.lang||'').toLowerCase()});
}catch(e){return '';}})()''';

  void _sampleChrome(BrowserTab t, [Duration delay = Duration.zero]) {
    t.chromeT?.cancel();
    t.chromeT = Timer(delay, () async {
      final c = t.controller;
      if (c == null || !mounted || t.isStart) return;
      try {
        final r = await c.evaluateJavascript(source: _probeJs);
        if (r is! String || r.isEmpty || !mounted || t.isStart) return;
        final j = jsonDecode(r) as Map<String, dynamic>;
        final rgb = [for (final s in '${j['c']}'.split(',')) int.tryParse(s) ?? 255];
        if (rgb.length != 3) return;
        // Chế độ tối cho web đảo màu trang: đảo theo.
        final color = web.darkWeb
            ? Color.fromARGB(255, 255 - rgb[0], 255 - rgb[1], 255 - rgb[2])
            : Color.fromARGB(255, rgb[0], rgb[1], rgb[2]);
        final lang = '${j['l'] ?? ''}';
        if (t.chrome != color || t.lang != lang) {
          setState(() {
            t.chrome = color;
            t.lang = lang;
          });
        }
      } catch (_) {}
    });
  }

  /// Trang vào/ra toàn màn hình giả: ẩn thanh hệ thống, xoay ngang, hiện điều khiển của app.
  void _applyFullscreen(bool on) {
    widget.nav.immersive.value = on;
    SystemChrome.setEnabledSystemUIMode(
        on ? SystemUiMode.immersiveSticky : SystemUiMode.edgeToEdge);
    if (on) {
      VideoAssist.setLandscape(true);
    } else {
      VideoAssist.reset();
    }
  }

  // ------------------------------------------------- tải xuống, giữ lâu

  Future<void> _download(String url,
      {String? name, String ua = '', String referer = ''}) async {
    final item = await DownloadCenter.instance
        .start(url, suggested: name, userAgent: ua, referer: referer);
    if (!mounted) return;
    showToast(
        context,
        item == null
            ? 'Không tải được link này.'
            : 'Đang tải: ${item.name} (xem ở menu, mục Tải xuống)');
  }

  Future<void> _onLongPress(BrowserTab t, InAppWebViewController c,
      InAppWebViewHitTestResult hit) async {
    final type = hit.type;
    final extra = hit.extra ?? '';
    var link = '', image = '';
    if (type == InAppWebViewHitTestResultType.SRC_ANCHOR_TYPE) {
      link = extra;
    } else if (type == InAppWebViewHitTestResultType.IMAGE_TYPE) {
      image = extra;
    } else if (type == InAppWebViewHitTestResultType.SRC_IMAGE_ANCHOR_TYPE) {
      image = extra;
      try {
        final r = await c.requestFocusNodeHref();
        link = r?.url?.toString() ?? '';
      } catch (_) {}
    } else {
      return;
    }
    final okLink = link.startsWith('http');
    final okImage = image.startsWith('http') || image.startsWith('data:');
    if (!okLink && !okImage) return;
    if (!mounted) return;
    String ua = '';
    try {
      final r = await c.evaluateJavascript(source: 'navigator.userAgent');
      if (r is String) ua = r;
    } catch (_) {}
    if (!mounted) return;
    showNeoMenu(
      context,
      [
        if (okLink) ...[
          NeoMenuItem('Mở trong tab mới', PhosphorIconsDuotone.arrowSquareOut,
              () => _newTab(url: link)),
          NeoMenuItem('Mở trong tab riêng tư', PhosphorIconsDuotone.eyeSlash,
              () => _newTab(url: link, incognito: true)),
          NeoMenuItem('Sao chép link', PhosphorIconsDuotone.link, () {
            Clipboard.setData(ClipboardData(text: link));
            showToast(context, 'Đã sao chép link.');
          }),
          NeoMenuItem('Chia sẻ link', PhosphorIconsDuotone.shareNetwork,
              () => Share.share(link)),
        ],
        if (okImage) ...[
          NeoMenuItem('Tải ảnh về', PhosphorIconsDuotone.downloadSimple,
              () => _download(image, ua: ua, referer: t.url)),
          if (image.startsWith('http'))
            NeoMenuItem('Mở ảnh trong tab mới', PhosphorIconsDuotone.image,
                () => _newTab(url: image)),
          if (image.startsWith('http'))
            NeoMenuItem('Sao chép link ảnh', PhosphorIconsDuotone.copy, () {
              Clipboard.setData(ClipboardData(text: image));
              showToast(context, 'Đã sao chép link ảnh.');
            }),
        ],
      ],
      origin: Alignment.center,
    );
  }

  /// Một tab trong khung nội dung. Tab đang thu nhỏ nằm trên cùng, thu thành cửa sổ nổi hoặc đĩa nhạc.
  /// Kéo cửa sổ nổi chỉ vẽ lại phần Positioned (qua [_dragN]), không dựng lại cả màn hình.
  Widget _slot(BrowserTab tab, Size box, BrowserTab? mini) {
    final isMini = identical(tab, mini);
    final visible = isMini || identical(tab, _tab);
    final body = Offstage(
      offstage: !visible,
      child: ValueListenableBuilder<int>(
        valueListenable: _freezeN,
        child: _body(tab),
        builder: (context, _, child) {
          final off = widget.nav.immersive.value;
          // Cấu trúc luôn giữ nguyên (chỉ thêm / bỏ ảnh đè) để trang web không bị dựng lại.
          return Stack(
            fit: StackFit.expand,
            children: [
              Visibility(
                visible: off || (!_freeze.hidden(tab) && !_slide.hides(tab)),
                maintainSize: true,
                maintainAnimation: true,
                maintainState: true,
                child: child!,
              ),
              if (!off && _freeze.isFrozen(tab))
                IgnorePointer(
                  child: Image.memory(_freeze.image!, fit: BoxFit.fill, gaplessPlayback: true),
                ),
            ],
          );
        },
      ),
    );
    return ListenableBuilder(
      key: ObjectKey(tab),
      listenable: _dragN,
      child: body,
      builder: (context, child) {
        if (!isMini) return Positioned.fill(child: child!);
        if (_miniDisc) {
          return Positioned(
            left: _miniRight ? box.width - 24 : 0,
            top: _discY + 17,
            width: 24,
            height: 14,
            child: child!,
          );
        }
        final mp = _miniPosFor(box);
        return Positioned(
          left: mp.dx,
          top: mp.dy,
          width: _mw,
          height: _mh,
          child: child!,
        );
      },
    );
  }

  /// Lớp điều khiển của trình phát nổi: kéo để di chuyển, kéo sát mép để thu thành đĩa nhạc.
  Widget _miniLayer(Size box) {
    final mt = _miniTab!;
    return ListenableBuilder(
      listenable: Listenable.merge([VideoCtl.instance, _dragN]),
      builder: (context, _) {
        final ctl = VideoCtl.instance;
        if (_miniDisc) {
          final right = _miniRight;
          return Positioned(
            top: _discY.clamp(0.0, box.height - 48).toDouble(),
            left: right ? null : -24,
            right: right ? -24 : null,
            width: 48,
            height: 48,
            child: Listener(
              behavior: HitTestBehavior.opaque,
              onPointerMove: (e) {
                _discY = (_discY + e.delta.dy).clamp(0.0, box.height - 48).toDouble();
                _dragN.value++;
              },
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: _miniOpenWindow,
                child: MiniDisc(playing: ctl.playing),
              ),
            ),
          );
        }
        final prog = ctl.dur > 0 ? (ctl.pos / ctl.dur).clamp(0.0, 1.0).toDouble() : 0.0;
        final mp = _miniPosFor(box);
        return Positioned(
          left: mp.dx,
          top: mp.dy,
          width: _mw,
          height: _mh,
          child: Listener(
            behavior: HitTestBehavior.opaque,
            // Bám ngón tay ngay từ pixel đầu tiên (không chờ vượt ngưỡng vuốt như GestureDetector).
            onPointerMove: (e) {
              final cur = _miniPosFor(box);
              _miniPos = Offset(
                (cur.dx + e.delta.dx).clamp(-_mw * 0.6, box.width - _mw * 0.4).toDouble(),
                (cur.dy + e.delta.dy).clamp(0.0, box.height - _mh).toDouble(),
              );
              if (_miniCtl) _miniCtl = false;
              _dragN.value++;
            },
            onPointerUp: (_) {
              final x = _miniPosFor(box).dx;
              if (x < -_mw * 0.35) {
                _miniToDisc(false);
              } else if (x > box.width - _mw * 0.65) {
                _miniToDisc(true);
              }
            },
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: () {
                setState(() => _miniCtl = !_miniCtl);
                if (_miniCtl) _miniArm();
              },
              onDoubleTap: _miniExpand,
              child: Container(
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: Colors.white30),
                  boxShadow: const [BoxShadow(color: Colors.black54, blurRadius: 10)],
                ),
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(9),
                  child: Stack(
                    children: [
                      Positioned(
                        left: 0,
                        right: 0,
                        bottom: 0,
                        child: LinearProgressIndicator(
                          value: prog,
                          minHeight: 2.5,
                          color: Lux.thread,
                          backgroundColor: Colors.white24,
                        ),
                      ),
                      if (_miniCtl) ...[
                        // Lớp phủ rất nhẹ để nút nổi lên mà video vẫn sáng rõ.
                        Positioned.fill(
                          child: ColoredBox(color: Colors.black.withValues(alpha: 0.12)),
                        ),
                        Center(
                          child: VideoRoundButton(
                            icon: ctl.playing
                                ? PhosphorIconsDuotone.pause
                                : PhosphorIconsDuotone.play,
                            size: 28,
                            pad: 8,
                            onTap: () {
                              VideoCtl.send(mt.controller, 'toggle');
                              _miniArm();
                            },
                          ),
                        ),
                        Positioned(
                          top: 4,
                          left: 4,
                          child: VideoRoundButton(
                              icon: PhosphorIconsDuotone.arrowsOut,
                              size: 15,
                              pad: 5,
                              onTap: _miniExpand),
                        ),
                        Positioned(
                          top: 4,
                          right: 4,
                          child: VideoRoundButton(
                              icon: PhosphorIconsDuotone.x,
                              size: 15,
                              pad: 5,
                              onTap: _miniClose),
                        ),
                        Positioned(
                          bottom: 8,
                          right: 4,
                          child: VideoRoundButton(
                              icon: PhosphorIconsDuotone.caretDoubleRight,
                              size: 15,
                              pad: 5,
                              onTap: () => _miniToDisc(true)),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
            ),
          ),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final t = _tab;
    // Đang mở một trang web: dock chính thu sang phải, thanh công cụ web nằm chỗ của nó.
    if (widget.nav.webPage != !t.isStart) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) widget.nav.setWebPage(!_tab.isStart);
      });
    }
    if (widget.nav.private.value != t.incognito) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) {
          widget.nav.private.value = _tab.incognito;
          SecureScreen.set(_tab.incognito);
        }
      });
    }
    return ValueListenableBuilder<bool>(
      valueListenable: widget.nav.immersive,
      builder: (context, immersive, _) {
        // Đang xem trang: dải thanh trạng thái lấy màu phần trên cùng của trang, liền một khối tới mép.
        final chrome = !immersive && !t.isStart && t.error.isEmpty ? t.chrome : null;
        final lightTop = chrome != null
            ? chrome.computeLuminance() > 0.4
            : Theme.of(context).brightness == Brightness.light;
        return AnnotatedRegion<SystemUiOverlayStyle>(
          value: AppTheme.bars(lightTop && !immersive),
          child: Scaffold(
        backgroundColor: immersive ? Colors.black : chrome,
        resizeToAvoidBottomInset: !_addrFocused,
        body: Stack(
          children: [
            Positioned.fill(
              key: const ValueKey('shell'),
              child: RepaintBoundary(
                key: _shellKey,
                child: Stack(children: [
            // Trang chủ: hình nền phủ kín cả màn, kể cả phần trên cùng.
            if (t.isStart && !immersive)
              const Positioned.fill(key: ValueKey('start-bg'), child: GlassBackdrop()),
            Positioned.fill(
              key: const ValueKey('page'),
              child: SafeArea(
                bottom: false,
                top: !immersive,
                left: !immersive,
                right: !immersive,
                child: Column(
                  children: [
                    if (!immersive && _finding) _findBar(context),
                    Expanded(
                      child: LayoutBuilder(builder: (context, box) {
                        _areaSize = box.biggest;
                        final mini = _miniTab != null && _tabs.contains(_miniTab)
                            ? _miniTab
                            : null;
                        final order = [
                          ..._tabs.where((x) => !identical(x, mini)),
                          if (mini != null) mini,
                        ];
                        return Stack(
                          key: _areaKey,
                          children: [
                            for (final tab in order)
                              if (!identical(tab, mini)) _slot(tab, box.biggest, mini),
                            Positioned.fill(
                              key: const ValueKey('page-slide'),
                              child: PageSlideLayer(
                                core: _slide,
                                tick: _slideN,
                                plain: web.darkWeb ? Colors.black : Colors.white,
                              ),
                            ),
                            if (mini != null) _slot(mini, box.biggest, mini),
                            if (mini != null) _miniLayer(box.biggest),
                            // Đang dịch đè: nhãn nhỏ cho biết thứ tiếng, bấm để đổi hoặc tắt.
                            if (!immersive && !t.isStart && t.translator != null)
                              Positioned(
                                key: const ValueKey('translate-chip'),
                                top: 8,
                                left: 0,
                                right: 0,
                                child: ListenableBuilder(
                                  listenable: t.translator!,
                                  builder: (context, _) {
                                    final tr = t.translator;
                                    if (tr == null || !tr.on) return const SizedBox.shrink();
                                    return Center(
                                      child: GestureDetector(
                                        onTap: () => _translateMenu(t),
                                        child: GlassBox(
                                          shrink: true,
                                          height: 30,
                                          padding: const EdgeInsets.symmetric(horizontal: 12),
                                          child: Row(
                                            mainAxisSize: MainAxisSize.min,
                                            children: [
                                              const PhosphorIcon(PhosphorIconsDuotone.translate, size: 15),
                                              const SizedBox(width: 6),
                                              Text(tr.label,
                                                  style: const TextStyle(
                                                      fontSize: 12, fontWeight: FontWeight.w600)),
                                              const SizedBox(width: 4),
                                              const PhosphorIcon(PhosphorIconsDuotone.caretDown, size: 13),
                                            ],
                                          ),
                                        ),
                                      ),
                                    );
                                  },
                                ),
                              ),
                            // Đang tải trang: bốn chấm chạy kiểu Lumia, đè lên mép trên (không chừa dải trống).
                            if (!immersive && t.loading)
                              Positioned(
                                key: const ValueKey('loading'),
                                top: 0,
                                left: 0,
                                right: 0,
                                height: 6,
                                child: IgnorePointer(
                                  child: Center(
                                    child: LumiaDots(
                                      color: Lux.thread,
                                      dot: 5,
                                      width: box.maxWidth * 0.7,
                                    ),
                                  ),
                                ),
                              ),
                          ],
                        );
                      }),
                    ),
                  ],
                ),
              ),
            ),
                ]),
              ),
            ),
            if (immersive && web.videoCtl)
              ListenableBuilder(
                key: const ValueKey('video-overlay'),
                listenable: VideoCtl.instance,
                builder: (context, _) => VideoCtl.instance.fullscreen
                    ? VideoOverlay(
                        ctl: VideoCtl.instance,
                        onCommand: (op, [v]) =>
                            VideoCtl.send(_tab.controller, op, v),
                        onExit: () => VideoCtl.send(_tab.controller, 'exit'),
                        onRotate: VideoAssist.toggleRotate,
                        onMini: _miniStart,
                        topActions: [
                          VideoRoundButton(
                              icon: PhosphorIconsDuotone.cursorClick,
                              onTap: () {
                                VideoCtl.send(_tab.controller, 'exit');
                                VideoCtl.startLearn(_tab.controller);
                              }),
                        ],
                      )
                    : const SizedBox.shrink(),
              ),
            Positioned(
              key: const ValueKey('learn-banner'),
              top: 0,
              left: 0,
              right: 0,
              child: LearnBanner(onClose: () => VideoCtl.stopLearn(_tab.controller)),
            ),
            if (!immersive && _searchOpen)
              SearchPopup(
                key: const ValueKey('search'),
                controller: _address,
                focusNode: _addressFocus,
                hint: 'Tìm kiếm hoặc nhập địa chỉ',
                keyboardType: TextInputType.url,
                textInputAction: TextInputAction.go,
                onVoice: _voice,
                listening: _listening,
                onSubmit: _go,
                onClose: _closeSearch,
              ),
            if (!immersive && _searchOpen && _addrFocused && _sugg.isNotEmpty)
              _suggestions(context),
            // Cài đặt riêng của Web: nút nhỏ ở góc phải trên cùng, chỉ ở trang chủ. Trên trang web thì
            // không đặt nút đè lên trang (che nút của trang): menu nằm trong nút công cụ cạnh thanh địa chỉ.
            if (!immersive && !_searchOpen && t.isStart)
              Positioned(
                key: const ValueKey('web-gear'),
                // Nằm gọn trong góc khung đồng hồ.
                top: MediaQuery.paddingOf(context).top + 16,
                right: 24,
                child: ListenableBuilder(
                  listenable: widget.nav,
                  builder: (context, _) {
                    final show = widget.nav.visible && widget.nav.tab == AppTab.web;
                    return IgnorePointer(
                      ignoring: !show,
                      child: AnimatedSlide(
                        duration: const Duration(milliseconds: 220),
                        curve: Curves.easeOutCubic,
                        offset: show ? Offset.zero : const Offset(0, 0.8),
                        child: AnimatedOpacity(
                          duration: const Duration(milliseconds: 180),
                          opacity: show ? 1 : 0,
                          child: LuxRoundButton(PhosphorIconsDuotone.gearSix, size: 36, onTap: _menu),
                        ),
                      ),
                    );
                  },
                ),
              ),
            // Đang ở trang đăng nhập Google (kể cả trang báo bị chặn): luôn còn nút dùng tài khoản YouTube.
            if (!immersive && !_searchOpen && !t.incognito && YtJar.separate && !YtJar.webShare &&
                Uri.tryParse(t.url)?.host == 'accounts.google.com')
              Positioned(
                key: const ValueKey('yt-login'),
                top: MediaQuery.paddingOf(context).top + 6,
                right: 10,
                child: LuxButton(
                    label: 'Đăng nhập với YouTube',
                    icon: PhosphorIconsDuotone.youtubeLogo,
                    height: 34,
                    fontSize: 12,
                    onTap: () => _enableShare(back: _backFrom(Uri.tryParse(t.url)))),
              ),
            // Tab riêng tư: nhãn nhỏ ở đầu màn hình để biết đang bật.
            if (!immersive && t.incognito)
              Positioned(
                key: const ValueKey('incognito'),
                top: MediaQuery.paddingOf(context).top + 2,
                left: 0,
                right: 0,
                child: IgnorePointer(
                  child: Center(
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
                      decoration: BoxDecoration(
                        color: const Color(0xFF7C4DFF).withValues(alpha: 0.85),
                        borderRadius: BorderRadius.circular(99),
                      ),
                      child: const Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          PhosphorIcon(PhosphorIconsDuotone.eyeSlash, size: 12, color: Colors.white),
                          SizedBox(width: 5),
                          Text('Riêng tư',
                              style: TextStyle(
                                  color: Colors.white,
                                  fontSize: 10.5,
                                  fontWeight: FontWeight.w800)),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
          ],
        ),
          ),
        );
      },
    );
  }
}

/// Kéo trang từ trên đầu xuống để tải lại. Chỉ nhận khi chính trang đang ở đầu và bị kéo quá đầu,
/// nên trang bản đồ hay trang tự xử lý cử chỉ không bị tải lại nhầm.
class _PullRefresh extends StatefulWidget {
  const _PullRefresh(
      {required this.tab, required this.enabled, required this.onRefresh, required this.child});

  final BrowserTab tab;
  final bool enabled;
  final VoidCallback onRefresh;
  final Widget child;

  @override
  State<_PullRefresh> createState() => _PullRefreshState();
}

class _PullRefreshState extends State<_PullRefresh> {
  static const double _need = 130;
  final ValueNotifier<double> _pull = ValueNotifier(0);
  int? _pointer;
  Offset? _from;

  @override
  void dispose() {
    _pull.dispose();
    super.dispose();
  }

  void _down(PointerDownEvent e) {
    // Hai ngón (thu phóng) thì bỏ qua cả lượt chạm.
    if (_pointer != null) {
      _from = null;
      _pull.value = 0;
      return;
    }
    _pointer = e.pointer;
    widget.tab.overTop = false;
    _from = widget.enabled && widget.tab.lastScrollY <= 0 ? e.position : null;
  }

  void _move(PointerMoveEvent e) {
    final from = _from;
    if (from == null || e.pointer != _pointer) return;
    if (widget.tab.lastScrollY > 0) {
      _from = null;
      _pull.value = 0;
      return;
    }
    final d = e.position - from;
    _pull.value = widget.tab.overTop && d.dy > 0 && d.dx.abs() < d.dy * 0.6 ? d.dy : 0;
  }

  void _end(int pointer, bool lifted) {
    if (pointer != _pointer) return;
    final go = lifted && _from != null && _pull.value >= _need;
    _pointer = null;
    _from = null;
    _pull.value = 0;
    if (go) widget.onRefresh();
  }

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    return Listener(
      behavior: HitTestBehavior.translucent,
      onPointerDown: _down,
      onPointerMove: _move,
      onPointerUp: (e) => _end(e.pointer, true),
      onPointerCancel: (e) => _end(e.pointer, false),
      child: Stack(
        fit: StackFit.expand,
        children: [
          widget.child,
          Positioned(
            top: 0,
            left: 0,
            right: 0,
            child: IgnorePointer(
              child: ValueListenableBuilder<double>(
                valueListenable: _pull,
                builder: (context, v, _) {
                  if (v <= 10) return const SizedBox.shrink();
                  final p = (v / _need).clamp(0.0, 1.0).toDouble();
                  return Center(
                    child: Transform.translate(
                      offset: Offset(0, 56 * p - 40),
                      child: Opacity(
                        opacity: p,
                        child: Container(
                          width: 38,
                          height: 38,
                          alignment: Alignment.center,
                          decoration: LuxDecoration(black: p >= 1, dark: dark),
                          child: Transform.rotate(
                            angle: p * math.pi * 1.6,
                            child: PhosphorIcon(PhosphorIconsDuotone.arrowClockwise,
                                size: 20, color: p >= 1 ? Lux.goldOnBlack : Lux.icon(dark)),
                          ),
                        ),
                      ),
                    ),
                  );
                },
              ),
            ),
          ),
        ],
      ),
    );
  }
}
