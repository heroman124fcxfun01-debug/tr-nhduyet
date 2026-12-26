import 'dart:async';
import 'dart:collection';
import 'dart:convert';
import 'dart:io' show File, FileSystemEntity, HttpClient, Directory;

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_inappwebview/flutter_inappwebview.dart';
import 'package:open_filex/open_filex.dart';
import 'package:path_provider/path_provider.dart';
import 'package:phosphor_flutter/phosphor_flutter.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:speech_to_text/speech_to_text.dart' as stt;

import '../../../core/app_settings.dart';
import '../../../core/bg_audio.dart';
import '../../../core/text_utils.dart';
import '../../../core/theme/lux.dart';
import '../../../core/widgets/lumia_dots.dart';
import '../../../core/toast.dart';
import '../../../core/widgets/cat_route.dart';
import '../../../core/widgets/floating_nav.dart';
import '../../../core/widgets/glass.dart';
import '../../../core/widgets/neo_controls.dart';
import '../../web/adblock.dart';
import '../../../core/widgets/cover_art.dart';
import '../../web/web_state.dart';
import '../../web/web_tools.dart' show DownloadCenter, DlState;
import '../macro_mini.dart';
import '../youtube_kara/kara_screen.dart';
import 'yt_bg.dart';
import 'yt_fast.dart';
import 'yt_player.dart';
import 'yt_sync.dart';
import 'yt_tools.dart';

/// Một video YouTube đã lưu vào thư viện riêng.
class YtItem {
  YtItem(this.id, this.title);
  final String id;
  String title;

  String get thumb => 'https://i.ytimg.com/vi/$id/mqdefault.jpg';
  String get url => 'https://m.youtube.com/watch?v=$id';

  Map<String, dynamic> toJson() => {'id': id, 'title': title};
  factory YtItem.fromJson(Map<String, dynamic> j) =>
      YtItem('${j['id'] ?? ''}', '${j['title'] ?? ''}');
}

/// Bộ sưu tập (danh sách) của thư viện YouTube riêng.
class YtColl {
  YtColl(this.name, [List<YtItem>? items, this.plId = '', this.snap])
      : items = items ?? [];
  String name;
  final List<YtItem> items;

  /// Ảnh bìa riêng: rỗng = video đầu tiên; 'v:<id>' = ảnh của một video; 'f:<đường dẫn>' = ảnh từ máy.
  String cover = '';

  /// Danh sách phát YouTube đang liên kết (rỗng nếu chưa) và các video ở lần đồng bộ trước.
  String plId;
  List<String>? snap;

  /// Tên ở lần đồng bộ trước, để biết bên nào vừa đổi tên.
  String? snapName;

  Map<String, dynamic> toJson() => {
        'name': name,
        'items': [for (final i in items) i.toJson()],
        'pl': plId,
        if (cover.isNotEmpty) 'cv': cover,
        if (snap != null) 'snap': snap,
        if (snapName != null) 'sn': snapName,
      };
  factory YtColl.fromJson(Map<String, dynamic> j) => YtColl(
        '${j['name'] ?? ''}',
        [
          for (final e in (j['items'] as List? ?? []))
            YtItem.fromJson(Map<String, dynamic>.from(e as Map))
        ],
        '${j['pl'] ?? ''}',
        j['snap'] is List ? [for (final e in (j['snap'] as List)) '$e'] : null,
      )
    ..snapName = j['sn'] == null ? null : '${j['sn']}'
    ..cover = '${j['cv'] ?? ''}';
}

/// Thư viện YouTube riêng: nhiều bộ sưu tập, lưu trong máy.
class YtLibrary extends ChangeNotifier {
  YtLibrary._();
  static final YtLibrary instance = YtLibrary._();
  static const _key = 'yt_lib_v1';

  final List<YtColl> colls = [];
  bool loaded = false;

  Future<void> load() async {
    if (loaded) return;
    loaded = true;
    try {
      final p = await SharedPreferences.getInstance();
      final raw = p.getString(_key);
      if (raw != null) {
        for (final e in (jsonDecode(raw) as List)) {
          colls.add(YtColl.fromJson(Map<String, dynamic>.from(e as Map)));
        }
      }
    } catch (_) {}
    if (colls.isEmpty) colls.add(YtColl('Xem sau'));
    notifyListeners();
  }

  Future<void> _save() async {
    final p = await SharedPreferences.getInstance();
    await p.setString(_key, jsonEncode([for (final c in colls) c.toJson()]));
  }

  void changed() {
    notifyListeners();
    _save();
  }

  YtColl add(String name) {
    final c = YtColl(name);
    colls.add(c);
    changed();
    return c;
  }

  bool has(YtColl c, String id) => c.items.any((i) => i.id == id);

  void toggle(YtColl c, String id, String title) {
    final i = c.items.indexWhere((x) => x.id == id);
    if (i >= 0) {
      c.items.removeAt(i);
    } else {
      c.items.insert(0, YtItem(id, title));
    }
    changed();
  }
}

/// Mục YouTube: xem như trình duyệt (bản điện thoại hoặc máy tính), gọn giao diện,
/// lưu video vào thư viện riêng theo bộ sưu tập, mở cửa sổ phát nhỏ.
class YouTubeView extends StatefulWidget {
  const YouTubeView({super.key, required this.bottomPad, this.nav});
  final double bottomPad;

  /// Để ẩn / hiện thanh dock khi lướt trang như mục Web.
  final NavController? nav;

  /// Lùi một bước trong mục YouTube (true nếu đã lùi).
  static bool handleBack() => _YouTubeViewState.handleBack();

  /// Mở menu công cụ YouTube (nút ⋯ trên dock).
  static void openMenu() => _YouTubeViewState.openMenu();
  static void goTab(int i) => _YouTubeViewState.goTab(i);
  static Color get bgColor => _YouTubeViewState.bgColor;

  /// Nạp sẵn trang YouTube ở nền để lúc mở mục này không phải đợi (gọi sau khi app mở).
  static Future<void> preheat(double bottomPad) => _YouTubeViewState.preheat(bottomPad);

  @override
  State<YouTubeView> createState() => _YouTubeViewState();
}

class _YouTubeViewState extends State<YouTubeView> with SingleTickerProviderStateMixin {
  // Giữ trạng thái khi chuyển qua lại giữa các mục.
  static final InAppWebViewKeepAlive _keep = InAppWebViewKeepAlive();
  static InAppWebViewController? _c;
  static int _sub = 0; // 0 xem, 1 thư viện
  static bool _desktop = false; // YouTube điện thoại (m.youtube.com); tính năng máy tính do app làm
  static bool _clean = true;
  // Nền YouTube trong suốt để thấy nền của app; khung video và chữ vẫn có nền trắng/tối mờ.
  static bool _glass = false;
  // Khung nhìn cố định: bề ngang dựng của trang (px CSS) và có cho véo phóng hay không.
  static double _vw = 480;
  static bool _zoomOk = false;
  static bool _ytDark = true;
  // Nền riêng của mục YouTube: 0 tối (mặc định), 1 sáng.
  static int _ytTheme = 0;

  /// Màu nền YouTube hiện tại, để các màn bao quanh (dải trạng thái) cùng màu.
  static Color get bgColor => _ytDark ? const Color(0xFF0F0F0F) : Colors.white;
  static PullToRefreshController? _ptr;
  static int _lastY = 0;
  int _barAcc = 0;
  DateTime _barLock = DateTime(2000);
  // Một nhịp chung cho cả thanh tìm kiếm trên, khung trang và dock dưới: 0 = hiện, 1 = ẩn.
  late final AnimationController _barCtl = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 300),
  )..addStatusListener((st) {
      // Ẩn xong mới đổi cỡ khung trang (một lần), trong lúc chạy chỉ dịch chuyển nên không giật.
      if (st == AnimationStatus.completed && _barWas && !_barLay && mounted) {
        setState(() => _barLay = true);
      }
    });
  bool _barWas = false; // đích hiện tại của _barCtl (true = đang/đã ẩn)
  bool _barLay = false; // khung trang đã co về cỡ "thanh ẩn"
  static String _start = 'https://m.youtube.com';
  // Trang YouTube đã nạp xong ít nhất một lần (WebView giữ sống nên vào lại không có sự kiện nạp xong nữa).
  static bool _everLoaded = false;
  static bool _usedMarked = false;
  // WebView nạp sẵn ở nền: vào mục YouTube lần đầu thì gắn thẳng vào, không phải nạp lại từ đầu.
  static HeadlessInAppWebView? _pre;
  static Timer? _preT;
  static String _preUrl = '';
  static String _curId = '';
  static String _curTitle = '';
  static int _collIdx = 0;
  // Thư viện: false = danh sách bộ sưu tập, true = đang xem video trong một bộ.
  static bool _inColl = false;
  static bool _canBack = false;
  // Kiểu hiện thư viện (giống Tủ phim): 0 danh sách gọn, 1 bìa vuốt ngang, 2 lưới bìa.
  static int _mode = 0;
  static int _cols = 2; // số cột của lưới bìa: 2 đến 5
  static int _csort = 0; // 0 thứ tự đã lưu, 1 tên A-Z
  final PageController _cpage = PageController(viewportFraction: 0.74);
  // Màn phủ khi mới vào / nạp lại: nền YouTube kín cùng chấm chạy kiểu Lumia, xong một lượt thì hiện cả trang.
  bool _cover = true;
  DateTime _coverAt = DateTime.now();
  Timer? _coverT;

  int _coverMin = 450;
  // Đang lùi ra khỏi Shorts: phủ chấm Lumia che đoạn trang giật, hết khi trang trước hiện lại.
  bool _coverBack = false;

  void _coverShow({int min = 450}) {
    _coverMin = min;
    _coverAt = DateTime.now();
    _coverT?.cancel();
    _coverT = Timer(const Duration(seconds: 7), _coverHide);
    if (!_cover && mounted) setState(() => _cover = true);
  }

  void _coverHide() {
    _coverT?.cancel();
    if (mounted && _cover) setState(() => _cover = false);
  }

  /// Trang đã lên hình: mở màn phủ ngay (chỉ giữ cho đủ thời gian tối thiểu để không chớp).
  void _coverLoaded() {
    final left = _coverMin - DateTime.now().difference(_coverAt).inMilliseconds;
    _coverT?.cancel();
    _coverT = Timer(Duration(milliseconds: left > 0 ? left : 0), _coverHide);
  }
  // Thư viện có hai mục: 0 = bộ sưu tập, 1 = video đã tải về.
  static int _libTab = 0;
  static bool _syncing = false;
  static bool _autoDone = false;
  // Đang xem video hoặc Shorts: dock và thanh phụ ẩn hẳn, trang dùng hết chiều cao.
  static bool _focusMode = false;
  Timer? _autoT;

  /// Lùi một bước trong mục YouTube: về từ Thư viện, rồi lùi trang. true nếu đã lùi.
  static bool handleBack() {
    final st = _active;
    if (st == null) return false;
    if (_sub == 1 && _libTab == 1 && !_inColl) {
      st.setState(() => _libTab = 0);
      return true;
    }
    if (_sub == 1) {
      st.setState(() {
        if (_inColl) {
          _inColl = false;
        } else {
          _sub = 0;
        }
      });
      return true;
    }
    final c = _c;
    if (c == null) return false;
    // Đang xem video: nếu đang phát thì lùi = thu thành cửa sổ nhỏ (vẫn phát tiếng) rồi về trang trước.
    if (_isWatch()) {
      _backFromWatch();
      return true;
    }
    // Đang ở trang chủ YouTube thì hết bước lùi; ở trang khác (đăng nhập Google, video...) luôn lùi trong mục này.
    if (_atHome()) return false;
    if (YtUi.shorts) {
      st._coverBack = true;
      st._coverShow(min: 400);
    }
    c.canGoBack().then((ok) {
      if (ok) {
        c.goBack();
      } else {
        c.loadUrl(urlRequest: URLRequest(url: WebUri('https://m.youtube.com')));
      }
    });
    return true;
  }

  static String _cur = '';

  double get _pad => _focusMode ? 8 : widget.bottomPad;

  /// Bật/tắt chế độ xem tập trung theo trang đang mở; báo cho dock ẩn hoặc hiện lại.
  void _applyFocus(InAppWebViewController? c) {
    final on = _sub == 0 && (_isWatch() || YtUi.shorts);
    if (on == _focusMode) return;
    _focusMode = on;
    widget.nav?.setWatching(on);
    c?.evaluateJavascript(source: _fixLite(_pad));
  }

  /// Menu công cụ YouTube (gọi từ nút ⋯ trên dock).
  static void openMenu() => _active?._moreMenu();
  static bool _atHome() {
    final u = Uri.tryParse(_cur);
    if (u == null) return false;
    return u.host.endsWith('youtube.com') && (u.path == '/' || u.path.isEmpty);
  }

  final lib = YtLibrary.instance;

  static _YouTubeViewState? _active;

  @override
  void setState(VoidCallback fn) {
    super.setState(fn);
    YtUi.i.bump();
    // Đổi giữa Xem và Thư viện thì cập nhật chế độ tập trung sau khung hình.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _applyFocus(_c);
    });
  }

  @override
  void initState() {
    super.initState();
    _active = this;
    // Trang đã nạp sẵn (WebView giữ sống hoặc nạp trước ở nền): chỉ che thoáng qua cho khỏi chớp lúc gắn lại,
    // không bắt đợi như lúc nạp trang mới.
    _coverMin = _everLoaded ? 200 : 450;
    _coverT = Timer(
        _everLoaded ? const Duration(milliseconds: 260) : const Duration(seconds: 7), _coverHide);
    YtUi.i.bump();
    _qf.addListener(_onFocus);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        _focusMode = false;
        _applyFocus(_c);
      }
    });
    lib.addListener(_r);
    lib.load();
    _loadPrefs();
    if (!YtFast.ready) {
      YtFast.init().then((_) {
        if (mounted) setState(() {});
      });
    }
  }

  @override
  void dispose() {
    if (identical(_active, this)) _active = null;
    if (_focusMode) {
      _focusMode = false;
      final nav = widget.nav;
      WidgetsBinding.instance.addPostFrameCallback((_) => nav?.setWatching(false));
    }
    YtUi.i.bump();
    _autoT?.cancel();
    _barCtl.dispose();
    _cpage.dispose();
    _coverT?.cancel();
    _sugT?.cancel();
    _qf.removeListener(_onFocus);
    lib.removeListener(_r);
    super.dispose();
  }

  void _r() {
    if (mounted) setState(() {});
    // Tự đồng bộ: thư viện đổi (lưu, xóa...) thì chờ vài giây rồi đẩy lên YouTube.
    if (YtBg.auto && !YtSync.busy) {
      _autoT?.cancel();
      _autoT = Timer(const Duration(seconds: 4), () => _runSync(silent: true));
    }
  }

  Future<void> _runSync({bool silent = false}) async {
    final c = _c;
    if (c == null || YtSync.busy) {
      if (!silent && mounted) showToast(context, 'Mở màn Xem YouTube trước.');
      return;
    }
    if (mounted) setState(() => _syncing = true);
    _syncing = true;
    final msg = await YtBg.runOnce();
    _syncing = false;
    if (!mounted) return;
    setState(() {});
    // Chạy ngầm thì chỉ báo khi có thay đổi hoặc lỗi thật (chưa đăng nhập, chưa mở YouTube thì im lặng).
    final quiet = msg.contains('đã khớp') ||
        msg.contains('Chưa đăng nhập') ||
        msg.contains('Mở YouTube') ||
        msg.contains('chưa sẵn sàng') ||
        msg.contains('Đang đồng bộ');
    if (!silent || !quiet) showToast(context, msg);
  }

  static Future<void>? _prefsF;

  /// Đọc cài đặt mục YouTube một lần cho cả app (kể cả khi nạp sẵn ở nền chưa có màn hình nào).
  static Future<void> _loadPrefsStatic() => _prefsF ??= _doLoadPrefs();

  Future<void> _loadPrefs() async {
    await _loadPrefsStatic();
    if (mounted) setState(() {});
  }

  static Future<void> _doLoadPrefs() async {
    final p = await SharedPreferences.getInstance();
    _desktop = false; // luôn bản điện thoại
    _clean = true; // Giao diện gọn luôn bật, không còn nút tắt.
    _glass = false; // YouTube luôn nền đặc
    _vw = (p.getDouble('yt_vw2') ?? 480).clamp(380, 1100).toDouble();
    _zoomOk = p.getBool('yt_zoomok') ?? false;
    _ytTheme = (p.getInt('yt_theme') ?? 0).clamp(0, 1);
    _mode = (p.getInt('yt_vmode') ?? 0).clamp(0, 2);
    _cols = (p.getInt('yt_cols') ?? 2).clamp(2, 5);
    _csort = (p.getInt('yt_csort') ?? 0).clamp(0, 1);
    await YtBg.load();
    _ytDark = _ytTheme == 0;
    if (await _writeThemeCookie()) _c?.reload();
  }

  Future<void> _savePrefs() async {
    final p = await SharedPreferences.getInstance();
    await p.setBool('yt_desktop', _desktop);
    await p.setBool('yt_clean', _clean);
    await p.setDouble('yt_vw2', _vw);
    await p.setBool('yt_zoomok', _zoomOk);
    await p.setInt('yt_theme', _ytTheme);
    await p.setInt('yt_vmode', _mode);
    await p.setInt('yt_cols', _cols);
    await p.setInt('yt_csort', _csort);
    await p.setBool('yt_auto', YtBg.auto);
  }

  static InAppWebViewSettings _settings() => InAppWebViewSettings(
        useHybridComposition: false,
        // Chỗ trang chưa vẽ kịp thì lộ màu nền của app phía sau, không chớp trắng.
        transparentBackground: true,
        javaScriptEnabled: true,
        allowBackgroundAudioPlaying: true,
        mediaPlaybackRequiresUserGesture: false,
        allowsInlineMediaPlayback: true,
        useShouldOverrideUrlLoading: true,
        allowFileAccess: false,
        allowContentAccess: false,
        saveFormData: false,
        safeBrowsingEnabled: true,
        builtInZoomControls: _zoomOk,
        displayZoomControls: false,
        supportZoom: _zoomOk,
        // Bản máy tính nhưng khung nhìn đúng cỡ điện thoại (không thu nhỏ cả trang như chế độ máy tính thường).
        userAgent: _desktop ? _uaDesktop : YtFast.mobileUa,
        preferredContentMode: UserPreferredContentMode.RECOMMENDED,
        // Như "Trang web cho máy tính" của Chrome: bố cục rộng ~980 px thu vừa khít chiều ngang màn hình, không bị cắt mép.
        useWideViewPort: true,
        loadWithOverviewMode: false,
      );

  static const _uaDesktop =
      'Mozilla/5.0 (X11; Linux x86_64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/124.0.0.0 Safari/537.36';

  // Gọn giao diện: ẩn Shorts, ô quảng cáo, thanh mời dùng thử.
  static const _cleanJs = r'''
(function () {
  if (window.__cwYtClean) return;
  window.__cwYtClean = true;
  var css = [
    'ytm-reel-shelf-renderer', 'ytd-reel-shelf-renderer', 'ytm-shorts-lockup-view-model',
    'ytm-shorts-lockup-view-model-v2', 'ytd-rich-shelf-renderer[is-shorts]',
    'ytm-promoted-sparkles-web-renderer', 'ytd-promoted-sparkles-web-renderer',
    'ytd-ad-slot-renderer', 'ytm-companion-slot', '#masthead-ad', 'ytm-mealbar-promo-renderer',
    'ytd-statement-banner-renderer', 'ytm-statement-banner-renderer', 'ytd-banner-promo-renderer-background'
  ].join(',') + '{display:none !important}';
  function add() {
    var s = document.createElement('style');
    s.textContent = css;
    (document.head || document.documentElement).appendChild(s);
  }
  add();
})();
''';

  // Nền trong suốt: bỏ nền trắng của trang, chỉ giữ nền mờ sau chữ và thẻ video để vẫn dễ đọc.
  static const _glassJs = r'''
(function () {
  if (window.__cwYtGlass) return;
  window.__cwYtGlass = true;
  var css = [
    'html,body,ytd-app,ytm-app,#content,ytd-page-manager,ytd-browse,ytd-watch-flexy,ytd-two-column-browse-results-renderer,',
    'ytm-browse,ytm-single-column-browse-results-renderer,ytm-watch,.page-container,#page-manager,#columns,#primary,#secondary,',
    'ytd-rich-grid-renderer,ytd-search,ytd-two-column-search-results-renderer,ytm-search,ytm-mobile-topbar-renderer-background',
    '{background:transparent !important;background-color:transparent !important}',
    'html{--yt-spec-base-background:transparent !important;--yt-spec-general-background-a:transparent !important;',
    '--yt-spec-general-background-b:transparent !important;--yt-spec-general-background-c:transparent !important}',
    'ytd-rich-item-renderer #content,ytd-video-renderer,ytd-compact-video-renderer,ytd-grid-video-renderer,ytd-playlist-renderer,',
    'ytd-watch-metadata,ytd-comments,ytd-comments-header-renderer,ytd-rich-section-renderer #content,ytd-guide-renderer,',
    'ytm-rich-item-renderer,ytm-video-with-context-renderer,ytm-compact-video-renderer,ytm-slim-video-metadata-section-renderer,',
    'ytm-comment-section-renderer,#related ytd-item-section-renderer,ytd-mini-guide-renderer',
    '{background:rgba(255,255,255,.88) !important;border-radius:12px;box-sizing:border-box}',
    'html[dark] ytd-rich-item-renderer #content,html[dark] ytd-video-renderer,html[dark] ytd-compact-video-renderer,',
    'html[dark] ytd-grid-video-renderer,html[dark] ytd-playlist-renderer,html[dark] ytd-watch-metadata,html[dark] ytd-comments,',
    'html[dark] ytd-comments-header-renderer,html[dark] ytd-guide-renderer,html[dark] ytd-mini-guide-renderer,',
    'html[dark] ytm-rich-item-renderer,html[dark] ytm-video-with-context-renderer,html[dark] ytm-compact-video-renderer,',
    'html[dark] ytm-slim-video-metadata-section-renderer,html[dark] ytm-comment-section-renderer',
    '{background:rgba(15,15,15,.82) !important}',
    '#masthead-container,ytd-masthead,#background.ytd-masthead{background:rgba(255,255,255,.9) !important}',
    'html[dark] #masthead-container,html[dark] ytd-masthead,html[dark] #background.ytd-masthead{background:rgba(15,15,15,.88) !important}',
    '#player,#movie_player,.html5-video-player,ytd-player{background:#000 !important}'
  ].join('');
  var s = document.createElement('style');
  s.textContent = css;
  (document.head || document.documentElement).appendChild(s);

  // Mảng nền đặc lớn nào còn sót (trắng / đen của YouTube, tên thẻ đổi liên tục) thì cho trong suốt.
  var SKIP = /^(YTD-POPUP-CONTAINER|TP-YT-IRON-DROPDOWN|TP-YT-PAPER-DIALOG|YTD-MASTHEAD|YT-SHEET-VIEW-MODEL|YTD-MINIPLAYER|YTD-PLAYER|VIDEO|IMG|SCRIPT|STYLE|YT-IMG-SHADOW|YT-IMAGE)$/;
  function solid(c) {
    var m = /^rgba?\((\d+),\s*(\d+),\s*(\d+)(?:,\s*([\d.]+))?\)$/.exec(c);
    if (!m) return false;
    if (m[4] !== undefined && parseFloat(m[4]) < 0.95) return false;
    var r = +m[1], g = +m[2], b = +m[3];
    var hi = r > 235 && g > 235 && b > 235;
    var lo = r < 45 && g < 45 && b < 45 && r > 0;
    return hi || lo;
  }
  function pass() {
    var w = window.innerWidth * 0.6;
    var walk = function (el, d) {
      if (d > 9 || SKIP.test(el.tagName)) return;
      if (el.id === 'movie_player' || el.classList.contains('html5-video-player')) return;
      var r = el.getBoundingClientRect();
      if (r.width >= w && r.height > 90) {
        var c = getComputedStyle(el).backgroundColor;
        if (solid(c)) el.style.setProperty('background-color', 'transparent', 'important');
      }
      var k = el.children;
      for (var i = 0; i < k.length; i++) walk(k[i], d + 1);
    };
    if (document.body) walk(document.body, 0);
  }
  // Quét cả cây trang rất nặng: không quét lúc đang lướt (gây giật), đợi tay dừng rồi mới quét.
  var lastScroll = 0;
  window.addEventListener('scroll', function () { lastScroll = Date.now(); }, { passive: true, capture: true });
  window.addEventListener('touchmove', function () { lastScroll = Date.now(); }, { passive: true, capture: true });
  var t = null;
  function run() {
    t = null;
    if (Date.now() - lastScroll < 600) { t = setTimeout(run, 700); return; }
    try { pass(); } catch (e) {}
  }
  function later() { if (t) return; t = setTimeout(run, 900); }
  new MutationObserver(later).observe(document.documentElement, { childList: true, subtree: true });
  window.addEventListener('load', later);
  setInterval(function () { if (Date.now() - lastScroll >= 600) { try { pass(); } catch (e) {} } }, 5000);
})();
''';

  // Trang kéo xuống sát đáy; chừa [pad] px ở cuối để dòng cuối cuộn lên khỏi thanh dock.
  static String _fixLite(double pad) => '''
(function () {
  var s = document.getElementById('__cwYtFix');
  if (!s) {
    s = document.createElement('style');
    s.id = '__cwYtFix';
    (document.head || document.documentElement).appendChild(s);
  }
  s.textContent = 'html,body{overflow-x:hidden !important}' +
    'ytm-pivot-bar-renderer,.pivot-bar-wrapper,ytm-pivot-bar-item-renderer{display:none !important}' +
    'ytm-mobile-topbar-renderer{visibility:hidden !important}' +
    'ytm-app,body{margin-bottom:0 !important}' +
    'ytm-app{padding-bottom:${pad.round()}px !important}';
})();
''';

  // Khóa khung nhìn: trang dựng ở bề ngang cố định rồi thu vừa khít màn hình, không đổi mức phóng
  // khi YouTube mở trình thu nhỏ; kèm chỉnh riêng từng vùng cho vừa điện thoại.
  static String _fixJs(double w, bool zoom) {
    final perRow = w >= 900 ? 3 : (w >= 560 ? 2 : 1);
    return '''
(function () {
  var W = ${w.round()}, ZOOM = $zoom, ROW = $perRow;
  function meta() {
    var m = document.querySelector('meta[name=viewport]');
    if (!m) {
      m = document.createElement('meta');
      m.name = 'viewport';
      (document.head || document.documentElement).appendChild(m);
    }
    var c = 'width=' + W + (ZOOM ? ', user-scalable=yes' : ', user-scalable=no');
    if (m.getAttribute('content') !== c) m.setAttribute('content', c);
  }
  window.__cwSetW = function (w) { W = w; meta(); window.dispatchEvent(new Event('resize')); };
  meta();
  if (!window.__cwYtFix) {
    window.__cwYtFix = true;
    // Gom các lần đổi DOM (cuộn thêm video) thành một lần mỗi khung hình thay vì chạy từng lần.
    var mq = false;
    new MutationObserver(function () {
      if (mq) return;
      mq = true;
      requestAnimationFrame(function () { mq = false; meta(); });
    }).observe(document.documentElement, { childList: true, subtree: true });
  }
  var st = document.getElementById('__cwYtCss');
  if (!st) {
    st = document.createElement('style');
    st.id = '__cwYtCss';
    (document.head || document.documentElement).appendChild(st);
  }
  st.textContent = [
    'html,body{overflow-x:hidden !important;min-width:0 !important;max-width:100vw}',
    'ytd-app{min-width:0 !important}',
    'ytd-masthead #container{min-width:0 !important;padding:0 6px !important}',
    'ytd-masthead #start{min-width:0 !important;flex:0 0 auto !important}',
    'ytd-masthead #center{min-width:0 !important;flex:1 1 auto !important;margin:0 6px !important;padding:0 !important}',
    'ytd-masthead #end{min-width:0 !important;flex:0 0 auto !important}',
    'ytd-masthead #voice-search-button{display:none !important}',
    'ytd-masthead ytd-topbar-logo-renderer{margin:0 !important}',
    'ytd-masthead #buttons{min-width:0 !important}',
    'ytd-feed-filter-chip-bar-renderer,ytd-feed-filter-chip-bar-renderer #chips-wrapper{max-width:100vw !important}',
    'ytd-rich-grid-renderer{--ytd-rich-grid-items-per-row:' + ROW + ' !important;--ytd-rich-grid-posts-per-row:' + ROW + ' !important}',
    'ytd-rich-grid-renderer #contents{width:100% !important;max-width:100vw !important;padding-left:6px !important;padding-right:6px !important}',
    'ytd-rich-item-renderer{margin-left:4px !important;margin-right:4px !important}',
    'ytd-watch-flexy #primary,ytd-watch-flexy #secondary{min-width:0 !important;max-width:100% !important;width:100% !important}',
    'ytd-watch-flexy #columns{max-width:100vw !important;padding:0 !important}',
    'ytd-page-manager{margin-left:0 !important}',
    'ytd-rich-item-renderer:has(ytd-ad-slot-renderer),ytd-rich-item-renderer:has(ytd-display-ad-renderer),ytd-rich-item-renderer:has(ytd-in-feed-ad-layout-renderer),ytd-rich-item-renderer:has(ytd-statement-banner-renderer),ytd-rich-item-renderer:has(ytd-banner-promo-renderer){display:none !important}',
    'ytd-rich-section-renderer:not(:has(ytd-rich-item-renderer)):not(:has(ytd-rich-shelf-renderer)){display:none !important}'
  ].join('');
  // Đầu trang: bỏ nút kính lúp thừa nằm ngoài ô tìm kiếm và biểu tượng bàn phím.
  function tidy() {
    var mh = document.querySelector('ytd-masthead');
    if (!mh) return;
    var box = mh.querySelector('ytd-searchbox');
    var re = /t[iì]m|search|bàn phím|keyboard/i;
    mh.querySelectorAll('button,yt-icon-button,ytd-button-renderer').forEach(function (e) {
      var l = (e.getAttribute('aria-label') || e.getAttribute('title') || '');
      if (!l || !re.test(l)) return;
      var inBox = box && box.contains(e);
      if (/bàn phím|keyboard/i.test(l)) { e.style.display = 'none'; return; }
      if (!inBox && box) e.style.display = 'none';
    });
  }
  tidy();
  if (!window.__cwTidy) { window.__cwTidy = setInterval(tidy, 4000); }
})();
''';
  }

  // Thu nhỏ trình phát về góc (miniplayer của chính YouTube): vẫn phát tiếng để tìm video khác.
  static const _miniJs = r'''
(function () {
  var b = document.querySelector('.ytp-miniplayer-button');
  if (b) { b.click(); return '1'; }
  var e = { key: 'i', code: 'KeyI', keyCode: 73, which: 73, bubbles: true, cancelable: true };
  document.dispatchEvent(new KeyboardEvent('keydown', e));
  document.dispatchEvent(new KeyboardEvent('keyup', e));
  return '0';
})()
''';

  /// Vuốt xuống trên khung video (trang xem) = thu nhỏ thành cửa sổ nổi.
  static const _swipeJs = r'''
(function () {
  if (window.__ytSwipe) return;
  window.__ytSwipe = 1;
  var sx = 0, sy = 0, st = 0, on = false;
  function inPlayer(t) {
    return !!(t && t.closest && t.closest('#player, #player-container-id, ytm-player, .player-container, .html5-video-player, #movie_player, video'));
  }
  document.addEventListener('touchstart', function (e) {
    on = false;
    if (location.pathname !== '/watch' || e.touches.length !== 1) return;
    if (document.fullscreenElement || document.webkitFullscreenElement) return;
    if (!inPlayer(e.target)) return;
    sx = e.touches[0].clientX; sy = e.touches[0].clientY; st = Date.now(); on = true;
  }, { passive: true, capture: true });
  document.addEventListener('touchend', function (e) {
    if (!on) return;
    on = false;
    var t = e.changedTouches[0];
    var dx = t.clientX - sx, dy = t.clientY - sy;
    if (dy > 110 && Math.abs(dx) < dy * 0.5 && Date.now() - st < 900) {
      var h = window.flutter_inappwebview;
      if (h && h.callHandler) h.callHandler('ytMin');
    }
  }, { passive: true, capture: true });
})();
''';

  /// Đang xem một video thì thu nhỏ vào góc, nhạc vẫn phát. true nếu đã thu nhỏ.
  static bool _isWatch() {
    final u = Uri.tryParse(_cur);
    return u != null && u.host.endsWith('youtube.com') && u.path == '/watch';
  }

  /// Thu nhỏ: mở cửa sổ nhỏ nổi ở đúng giây đang xem rồi lùi trang chính để tìm video khác.
  static Future<void> _minimize() => _backFromWatch(force: true);

  static Future<void> _backFromWatch({bool force = false}) async {
    final c = _c;
    final st = _active;
    if (c == null || st == null) return;
    var playing = false;
    var t = 0;
    var id = _curId;
    try {
      final i = st._idOf((await c.getUrl())?.toString() ?? '');
      if (i.isNotEmpty) id = i;
    } catch (_) {}
    try {
      final r = await c.evaluateJavascript(
          source:
              "(function(){var v=document.querySelector('video');return v?(v.paused?'p':'y')+Math.floor(v.currentTime):'n0'})()");
      final s = '$r'.replaceAll('"', '');
      if (s.length > 1) {
        playing = s.startsWith('y');
        t = int.tryParse(s.substring(1)) ?? 0;
      }
    } catch (_) {}
    if (id.isNotEmpty && (playing || force)) {
      await st._popup(id, _curTitle, start: t);
    }
    try {
      if (await c.canGoBack()) {
        await c.goBack();
      } else {
        await c.loadUrl(urlRequest: URLRequest(url: WebUri('https://m.youtube.com')));
      }
    } catch (_) {}
  }

  void _setPref(void Function() f) {
    setState(f);
    _savePrefs();
  }

  /// Chỉnh cỡ trang (bề ngang dựng) và cho phép véo phóng.
  Future<void> _viewSheet() async {
    await showModalBottomSheet<void>(
      context: context,
      backgroundColor: Colors.transparent,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, set) => SafeArea(
          child: Container(
            margin: const EdgeInsets.all(12),
            padding: const EdgeInsets.fromLTRB(18, 14, 18, 8),
            decoration: BoxDecoration(
              color: Theme.of(ctx).colorScheme.surface,
              borderRadius: BorderRadius.circular(22),
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('Cỡ trang YouTube',
                    style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800)),
                const SizedBox(height: 4),
                Text(
                    'Nhỏ: chữ và nút to hơn, đầu trang dễ chật. Lớn: chữ nhỏ hơn, đủ chỗ cho mọi nút. Hiện ${_vw.round()}',
                    style: TextStyle(
                        fontSize: 12, color: Theme.of(ctx).colorScheme.onSurfaceVariant)),
                Slider(
                  min: 380,
                  max: 1100,
                  divisions: 36,
                  value: _vw,
                  label: '${_vw.round()}',
                  onChanged: (v) {
                    set(() => _vw = v);
                    _c?.evaluateJavascript(
                        source: 'window.__cwSetW&&window.__cwSetW(${v.round()})');
                  },
                  onChangeEnd: (v) {
                    _savePrefs();
                    _applyMode();
                  },
                ),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Cho véo phóng'),
                  subtitle: const Text('Tắt = khóa cứng, trang không xê dịch'),
                  value: _zoomOk,
                  onChanged: (v) {
                    set(() => _zoomOk = v);
                    _savePrefs();
                    _applyMode();
                  },
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  /// Ghi cookie PREF của YouTube (f6=400 tối, 80000 sáng) để trang tự theo nền đã chọn.
  /// Trả về true nếu giá trị vừa đổi (cần nạp lại trang).
  static Future<bool> _writeThemeCookie() async {
    try {
      final cm = CookieManager.instance();
      final url = WebUri('https://m.youtube.com');
      final old = await cm.getCookie(url: url, name: 'PREF');
      final m = <String, String>{};
      for (final kv in (old?.value?.toString() ?? '').split('&')) {
        final i = kv.indexOf('=');
        if (i > 0) m[kv.substring(0, i)] = kv.substring(i + 1);
      }
      final want = _ytTheme == 0 ? '400' : '80000';
      if (m['f6'] == want) return false;
      m['f6'] = want;
      await cm.setCookie(
        url: url,
        name: 'PREF',
        value: m.entries.map((e) => '${e.key}=${e.value}').join('&'),
        domain: '.youtube.com',
        path: '/',
        isSecure: true,
        expiresDate: DateTime.now().add(const Duration(days: 365)).millisecondsSinceEpoch,
      );
      return true;
    } catch (_) {
      return false;
    }
  }

  Future<void> _toggleYtTheme() async {
    setState(() {
      _ytTheme = _ytTheme == 0 ? 1 : 0;
      _ytDark = _ytTheme == 0;
    });
    _savePrefs();
    _coverShow();
    await _writeThemeCookie();
    _c?.reload();
  }

  Future<void> _applyMode() async {
    final c = _c;
    if (c == null) return;
    try {
      await c.setSettings(settings: _settings());
      await c.removeAllUserScripts();
      await c.addUserScripts(userScripts: _scripts());
      _coverShow();
      await c.reload();
    } catch (_) {}
  }

  String _idOf(String url) {
    final u = Uri.tryParse(url);
    if (u == null) return '';
    if (u.host.contains('youtu.be') && u.pathSegments.isNotEmpty) {
      return u.pathSegments.first;
    }
    if (u.path == '/watch') return u.queryParameters['v'] ?? '';
    if (u.pathSegments.length >= 2 && u.pathSegments.first == 'shorts') {
      return u.pathSegments[1];
    }
    return '';
  }

  Future<void> _sync(InAppWebViewController c, String url) async {
    _cur = url;
    final qp = Uri.tryParse(url);
    final nowShorts = qp != null && qp.host.endsWith('youtube.com') && qp.path.startsWith('/shorts');
    YtUi.shorts = nowShorts;
    _applyFocus(c);
    if (qp != null && qp.path == '/results' && !_qf.hasFocus && !_listening) {
      final q = qp.queryParameters['search_query'];
      if (q != null && q != _qc.text) _qc.text = q;
    }
    final id = _idOf(url);
    // Lỡ vào trang xem ngay trong trang lướt (link ngoài, bấm không bắt được): chuyển sang trình phát riêng rồi lùi về.
    if (qp != null &&
        qp.host.endsWith('youtube.com') &&
        qp.path == '/watch' &&
        id.isNotEmpty) {
      // Trang phía sau sắp lùi và vẽ lại: phủ màn chờ để lúc thu video xuống không thấy trang trắng.
      _coverShow(min: 700);
      Timer(const Duration(milliseconds: 1500), _coverLoaded);
      YtPlayer.instance.open(id, '');
      try {
        await c.evaluateJavascript(
            source: "document.querySelectorAll('video').forEach(function(v){v.pause();})");
        if (await c.canGoBack()) {
          await c.goBack();
        } else {
          await c.loadUrl(urlRequest: URLRequest(url: WebUri('https://m.youtube.com')));
        }
      } catch (_) {}
      return;
    }
    String t = '';
    if (id.isNotEmpty) {
      try {
        t = (await c.getTitle() ?? '').replaceAll(RegExp(r'\s*-\s*YouTube\s*$'), '').trim();
      } catch (_) {}
    }
    if (!mounted) return;
    if (YtDub.i.on && id != YtDub.i.videoId) YtDub.i.stop();
    setState(() {
      _curId = id;
      if (id.isNotEmpty && t.isNotEmpty) _curTitle = t;
    });
  }

  void _open(YtItem it) {
    final u = it.url;
    setState(() => _sub = 0);
    final uu = Uri.tryParse(u);
    if (uu != null && uu.host.endsWith('youtube.com') && uu.path == '/watch') {
      final vid = uu.queryParameters['v'] ?? '';
      if (vid.isNotEmpty) {
        YtPlayer.instance.open(vid, it.title);
        return;
      }
    }
    final c = _c;
    if (c != null) {
      c.loadUrl(urlRequest: URLRequest(url: WebUri(u)));
    } else {
      _start = u;
    }
  }

  /// Phát trong cửa sổ nhỏ nổi trên mọi màn hình; trang đang xem được tạm dừng.
  Future<void> _popup(String id, String title, {int start = 0}) async {
    if (id.isEmpty) return;
    try {
      await _c?.evaluateJavascript(
          source: "document.querySelectorAll('video').forEach(function(v){v.pause();})");
    } catch (_) {}
    MacroMini.instance.start(
      keepAlive: InAppWebViewKeepAlive(),
      title: title.isEmpty ? 'YouTube' : title,
      url:
          'https://m.youtube.com/watch?v=$id${start > 0 ? '&t=${start}s' : ''}',
    );
  }

  Future<String?> _askName(String title, [String initial = '']) {
    final ctl = TextEditingController(text: initial);
    return showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(title),
        content: TextField(
          controller: ctl,
          autofocus: true,
          decoration: const InputDecoration(hintText: 'Tên bộ sưu tập'),
          onSubmitted: (v) => Navigator.pop(ctx, v.trim()),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Hủy')),
          TextButton(
              onPressed: () => Navigator.pop(ctx, ctl.text.trim()),
              child: const Text('Lưu')),
        ],
      ),
    );
  }

  /// Chọn các bộ sưu tập để lưu video đang xem vào.
  Future<void> _saveSheet(String id, String title) async {
    if (id.isEmpty) {
      showToast(context, 'Mở một video rồi hãy lưu.');
      return;
    }
    await showModalBottomSheet<void>(
      context: context,
      backgroundColor: Colors.transparent,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, set) => SafeArea(
          child: Container(
            margin: const EdgeInsets.all(12),
            padding: const EdgeInsets.symmetric(vertical: 8),
            decoration: BoxDecoration(
              color: Theme.of(ctx).colorScheme.surface,
              borderRadius: BorderRadius.circular(22),
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Padding(
                  padding: EdgeInsets.fromLTRB(18, 8, 18, 4),
                  child: Align(
                      alignment: Alignment.centerLeft,
                      child: Text('Lưu vào bộ sưu tập',
                          style: TextStyle(fontWeight: FontWeight.w800, fontSize: 15))),
                ),
                for (final c in lib.colls)
                  CheckboxListTile(
                    dense: true,
                    value: lib.has(c, id),
                    title: Text(c.name),
                    onChanged: (_) {
                      lib.toggle(c, id, title);
                      set(() {});
                    },
                  ),
                ListTile(
                  dense: true,
                  leading: const PhosphorIcon(PhosphorIconsDuotone.plus),
                  title: const Text('Bộ sưu tập mới'),
                  onTap: () async {
                    final n = await _askName('Bộ sưu tập mới');
                    if (n != null && n.isNotEmpty) {
                      final c = lib.add(n);
                      lib.toggle(c, id, title);
                      set(() {});
                    }
                  },
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  /// Thanh dock phụ của YouTube: Trang chủ, Shorts, Kênh đăng ký, Bạn. Luôn nằm ngay trên dock chính.
  /// Chuyển mục YouTube theo thứ tự thanh dock: 0 Trang chủ, 1 Shorts, 2 Đăng ký, 3 Bạn, 4 Thư viện.
  void _navTo(int i) {
    const urls = [
      'https://m.youtube.com',
      'https://m.youtube.com/shorts',
      'https://m.youtube.com/feed/subscriptions',
      'https://m.youtube.com/feed/account',
      '',
    ];
    if (urls[i].isEmpty) {
      setState(() {
        _sub = 1;
        _inColl = false;
      });
    } else {
      // Đổi mục cần nạp trang: che bằng chấm Lumia tới khi trang lên hình (tối thiểu 0,45 giây cho khỏi chớp).
      _coverShow(min: 450);
      _go(urls[i]);
    }
  }

  /// Gọi từ cửa sổ phát lớn: đưa mục YouTube về trang được chọn.
  static void goTab(int i) {
    final a = _active;
    if (a == null) return;
    a.widget.nav?.goDock(DockId.youtube);
    a._navTo(i);
  }

  Widget _navBar() {
    final cs = Theme.of(context).colorScheme;
    final path = Uri.tryParse(_cur)?.path ?? '/';
    final cur = _sub == 1
        ? 4
        : (path == '/' || path.isEmpty)
        ? 0
        : path.startsWith('/shorts')
            ? 1
            : path.startsWith('/feed/subscriptions')
                ? 2
                : path.startsWith('/feed/')
                    ? 3
                    : -1;
    const items = [
      (PhosphorIconsDuotone.house, 'Trang chủ', 'https://m.youtube.com'),
      (PhosphorIconsDuotone.gauge, 'Shorts', 'https://m.youtube.com/shorts'),
      (PhosphorIconsDuotone.monitorPlay, 'Đăng ký', 'https://m.youtube.com/feed/subscriptions'),
      (PhosphorIconsDuotone.userCircle, 'Bạn', 'https://m.youtube.com/feed/account'),
      // Thư viện riêng của app (bộ sưu tập đã lưu); không có địa chỉ web.
      (PhosphorIconsDuotone.filmReel, 'Thư viện', ''),
    ];
    return Row(
      children: [
        for (var i = 0; i < items.length; i++)
          Expanded(
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: () => _navTo(i),
              // Mục đang chọn có viên nền nhạt như bên Music.
              child: Center(
                child: Container(
                  width: 38,
                  height: 34,
                  decoration: BoxDecoration(
                    color: i == cur
                        ? const Color(0xFFE53935).withValues(alpha: 0.22)
                        : Colors.transparent,
                    borderRadius: BorderRadius.circular(17),
                  ),
                  child: Icon(items[i].$1,
                      size: 23,
                      color: i == cur
                          ? const Color(0xFFE53935)
                          : cs.onSurface.withValues(alpha: 0.75)),
                ),
              ),
            ),
          ),
        // Menu của mục YouTube (thư viện, tải về, cài đặt...), trước đây nằm ở thanh của Macro.
        Expanded(
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: _moreMenu,
            child: Center(
              child: PhosphorIcon(PhosphorIconsDuotone.dotsThreeVertical, size: 24, color: cs.onSurface),
            ),
          ),
        ),
      ],
    );
  }

  // ------------------------------------------------------------------ Thanh tìm kiếm trên cùng

  // Bộ lọc tìm kiếm kiểu YouTube (0 = không lọc).
  static int _fSort = 0, _fDate = 0, _fType = 0, _fDur = 0;
  static final TextEditingController _qc = TextEditingController();
  static final FocusNode _qf = FocusNode();
  final stt.SpeechToText _stt = stt.SpeechToText();
  static bool _listening = false;
  // Chiều cao thanh đầu trang gốc của YouTube (nằm khuất dưới thanh của app).
  static double _hdr = 56;

  bool get _showTop => _sub == 0 && !_isWatch() && !YtUi.shorts;
  // Lướt lên thì ẩn thanh tìm kiếm; lướt xuống hoặc về đầu trang thì hiện lại.
  bool _barHide = false;
  bool get _barOut => _barHide && !_qf.hasFocus;
  bool get _watchBarOn => _sub == 0 && _isWatch();

  /// Mã bộ lọc `sp` của YouTube (protobuf nhỏ, mã hóa base64).
  static String? _spParam() {
    if (_fSort == 0 && _fDate == 0 && _fType == 0 && _fDur == 0) return null;
    final inner = <int>[
      if (_fDate > 0) ...[0x08, _fDate],
      if (_fType > 0) ...[0x10, _fType],
      if (_fDur > 0) ...[0x18, _fDur],
    ];
    final b = <int>[
      if (_fSort > 0) ...[0x08, _fSort],
      if (inner.isNotEmpty) ...[0x12, inner.length, ...inner],
    ];
    return base64.encode(b);
  }

  // ---- Gợi ý tìm kiếm
  static List<String> _sugs = const [];
  Timer? _sugT;

  void _onFocus() {
    if (mounted) setState(() {});
  }

  void _suggest(String q) {
    setState(() {});
    _sugT?.cancel();
    q = q.trim();
    if (q.isEmpty) {
      setState(() => _sugs = const []);
      return;
    }
    _sugT = Timer(const Duration(milliseconds: 180), () async {
      try {
        final hc = HttpClient()..connectionTimeout = const Duration(seconds: 4);
        final rq = await hc.getUrl(Uri.parse(
            'https://suggestqueries.google.com/complete/search?client=firefox&ds=yt&hl=vi&q=${Uri.encodeQueryComponent(q)}'));
        final rs = await rq.close();
        final body = await utf8.decodeStream(rs);
        hc.close();
        final j = jsonDecode(body);
        if (j is List && j.length > 1 && j[1] is List && mounted && _qc.text.trim() == q) {
          setState(() => _sugs = [for (final e in j[1] as List) '$e'].take(10).toList());
        }
      } catch (_) {}
    });
  }

  /// Danh sách gợi ý phủ lên trang khi ô tìm đang được chọn.
  Widget _sugPanel() {
    final cs = Theme.of(context).colorScheme;
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: () => _qf.unfocus(),
      child: ColoredBox(
        color: _bg,
        child: ListView(
          keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
          padding: EdgeInsets.only(top: 4, bottom: widget.bottomPad),
          children: [
            for (final t in _sugs)
              InkWell(
                onTap: () {
                  _qc.text = t;
                  _search(t);
                },
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(16, 0, 6, 0),
                  child: SizedBox(
                    height: 46,
                    child: Row(
                      children: [
                        PhosphorIcon(PhosphorIconsDuotone.magnifyingGlass, size: 20, color: cs.onSurfaceVariant),
                        const SizedBox(width: 14),
                        Expanded(
                          child: Text(t,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(fontSize: 15, color: _fg)),
                        ),
                        GestureDetector(
                          behavior: HitTestBehavior.opaque,
                          onTap: () {
                            _qc.text = t;
                            _qc.selection = TextSelection.collapsed(offset: t.length);
                            _suggest(t);
                          },
                          child: Padding(
                            padding: const EdgeInsets.all(10),
                            child: PhosphorIcon(PhosphorIconsDuotone.arrowUpLeft,
                                size: 18, color: cs.onSurfaceVariant),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }

  void _search(String q) {
    q = q.trim();
    if (q.isEmpty) return;
    _qf.unfocus();
    _sugs = const [];
    final sp = _spParam();
    _go('https://m.youtube.com/results?search_query=${Uri.encodeQueryComponent(q)}'
        '${sp == null ? '' : '&sp=${Uri.encodeQueryComponent(sp)}'}');
  }

  Future<void> _voice() async {
    if (_listening) {
      await _stt.stop();
      if (mounted) setState(() => _listening = false);
      return;
    }
    bool ok = false;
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
    _qf.unfocus();
    setState(() => _listening = true);
    await _stt.listen(
      localeId: 'vi_VN',
      onResult: (r) {
        _qc.text = r.recognizedWords;
        _qc.selection = TextSelection.collapsed(offset: _qc.text.length);
        if (r.finalResult) {
          if (mounted) setState(() => _listening = false);
          _search(r.recognizedWords);
        }
      },
    );
  }

  /// Bộ lọc / sắp xếp như YouTube: sắp xếp theo, thời gian tải lên, loại, thời lượng.
  Future<void> _filterSheet() async {
    const sorts = ['Mức độ liên quan', 'Xếp hạng', 'Ngày tải lên', 'Lượt xem'];
    const dates = ['Bất kỳ', 'Trong giờ qua', 'Hôm nay', 'Tuần này', 'Tháng này', 'Năm nay'];
    const types = ['Tất cả', 'Video', 'Kênh', 'Danh sách phát', 'Phim'];
    const durs = ['Bất kỳ', 'Dưới 4 phút', 'Trên 20 phút', '4 – 20 phút'];
    Widget group(StateSetter set, String title, List<String> names, int cur, void Function(int) pick) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(0, 10, 0, 4),
            child: Text(title, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w800)),
          ),
          Wrap(
            spacing: 6,
            runSpacing: 2,
            children: [
              for (var i = 0; i < names.length; i++)
                ChoiceChip(
                  label: Text(names[i], style: const TextStyle(fontSize: 12.5)),
                  selected: cur == i,
                  visualDensity: VisualDensity.compact,
                  onSelected: (_) => set(() => pick(i)),
                ),
            ],
          ),
        ],
      );
    }

    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, set) => SafeArea(
          child: Container(
            margin: const EdgeInsets.all(12),
            padding: const EdgeInsets.fromLTRB(18, 14, 18, 12),
            decoration: BoxDecoration(
              color: Theme.of(ctx).colorScheme.surface,
              borderRadius: BorderRadius.circular(22),
            ),
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text('Bộ lọc tìm kiếm',
                      style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800)),
                  group(set, 'Sắp xếp theo', sorts, _fSort, (i) => _fSort = i),
                  group(set, 'Thời gian tải lên', dates, _fDate, (i) => _fDate = i),
                  group(set, 'Loại', types, _fType, (i) => _fType = i),
                  group(set, 'Thời lượng', durs, _fDur, (i) => _fDur = i),
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      TextButton(
                        onPressed: () => set(() {
                          _fSort = _fDate = _fType = _fDur = 0;
                        }),
                        child: const Text('Xóa lọc'),
                      ),
                      const Spacer(),
                      FilledButton(
                        onPressed: () {
                          Navigator.pop(ctx);
                          var q = _qc.text.trim();
                          if (q.isEmpty) {
                            q = Uri.tryParse(_cur)?.queryParameters['search_query'] ?? '';
                          }
                          if (q.isEmpty) {
                            showToast(context, 'Nhập từ khóa trước rồi lọc.');
                          } else {
                            _search(q);
                          }
                          setState(() {});
                        },
                        child: const Text('Áp dụng'),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  /// Thanh trên cùng của app thay cho thanh tìm kiếm gốc của YouTube: ô tìm, bộ lọc, giọng nói.
  Widget _topBar() {
    // Màu theo trang YouTube (sáng/tối), không theo giao diện app, để chữ luôn đọc được.
    final fg = _ytDark ? Colors.white : const Color(0xFF111111);
    final sub = _ytDark ? const Color(0xFFAAAAAA) : const Color(0xFF666666);
    final fill = _ytDark ? const Color(0xFF2A2A2A) : const Color(0xFFEDEDED);
    final filtered = _fSort != 0 || _fDate != 0 || _fType != 0 || _fDur != 0;
    const red = Color(0xFFE53935);
    Widget ic(PhosphorDuotoneIconData i, VoidCallback f, {Color? c}) => GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: f,
          child: SizedBox(
            width: 30,
            height: 30,
            child: PhosphorIcon(i, size: 18, color: c ?? fg),
          ),
        );
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 2),
      child: Center(
        child: FractionallySizedBox(
          widthFactor: 5 / 6,
          child: Container(
            height: 30,
            decoration: BoxDecoration(
              color: fill,
              borderRadius: BorderRadius.circular(15),
            ),
            child: Row(
              children: [
                const SizedBox(width: 10),
                PhosphorIcon(PhosphorIconsDuotone.magnifyingGlass, size: 18, color: fg),
                const SizedBox(width: 6),
                Expanded(
                  child: TextField(
                    controller: _qc,
                    focusNode: _qf,
                    textInputAction: TextInputAction.search,
                    onSubmitted: _search,
                    onChanged: _suggest,
                    onTap: () => setState(() {}),
                    textAlignVertical: TextAlignVertical.center,
                    cursorColor: red,
                    style: TextStyle(fontSize: 13.5, color: fg),
                    decoration: InputDecoration(
                      isCollapsed: true,
                      filled: false,
                      border: InputBorder.none,
                      enabledBorder: InputBorder.none,
                      focusedBorder: InputBorder.none,
                      contentPadding: EdgeInsets.zero,
                      hintText: _listening ? 'Đang nghe…' : 'Tìm trên YouTube',
                      hintStyle: TextStyle(fontSize: 13.5, color: sub),
                    ),
                  ),
                ),
                if (_qc.text.isNotEmpty)
                  ic(PhosphorIconsDuotone.x, () {
                    _qc.clear();
                    setState(() {});
                  }),
                ic(PhosphorIconsDuotone.slidersHorizontal, _filterSheet, c: filtered ? red : null),
                Container(
                  width: 26,
                  height: 26,
                  margin: const EdgeInsets.only(right: 3, left: 1),
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: _listening ? red : null,
                  ),
                  child: GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTap: _voice,
                    child: PhosphorIcon(PhosphorIconsDuotone.microphone,
                        size: 18, color: _listening ? Colors.white : fg),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  /// Đo chiều cao thanh đầu trang gốc của YouTube để đẩy trang lên cho thanh đó nằm khuất dưới thanh của app.
  Future<void> _measureHdr(InAppWebViewController c) async {
    try {
      final r = await c.evaluateJavascript(
          source:
              "(function(){var e=document.querySelector('ytm-mobile-topbar-renderer');if(!e)return '0';return String(Math.round(e.getBoundingClientRect().height))})()");
      final v = double.tryParse('$r'.replaceAll('"', '')) ?? 0;
      if (v > 20 && v < 140 && (v - _hdr).abs() > 0.5 && mounted) {
        setState(() => _hdr = v);
      }
    } catch (_) {}
  }

  void _go(String url) {
    setState(() => _sub = 0);
    _c?.loadUrl(urlRequest: URLRequest(url: WebUri(url)));
  }

  /// Thanh mỏng phía trên khi xem video: thu nhỏ, tên video, lưu, menu. Không phủ lên video.
  Widget _watchBar() {
    Widget btn(PhosphorDuotoneIconData ic, String tip, VoidCallback f) => Tooltip(
          message: tip,
          triggerMode: TooltipTriggerMode.longPress,
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: f,
            child: SizedBox(
              width: 44,
              height: kWatchBarH,
              child: PhosphorIcon(ic, size: 24, color: _fg),
            ),
          ),
        );
    return ListenableBuilder(
      listenable: YtDub.i,
      builder: (context, _) => Row(
      children: [
        btn(PhosphorIconsDuotone.caretDown, 'Thu nhỏ', _minimize),
        Expanded(
          child: Text(
            _curTitle.isEmpty ? 'YouTube' : _curTitle,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: _fg),
          ),
        ),
        Tooltip(
          message: 'Lồng tiếng',
          triggerMode: TooltipTriggerMode.longPress,
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: () => YtTools.toggleDub(context, _c, _curId),
            child: SizedBox(
              width: 44,
              height: kWatchBarH,
              child: YtDub.i.busy
                  ? const Padding(
                      padding: EdgeInsets.all(12),
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : PhosphorIcon(PhosphorIconsDuotone.userSound,
                      size: 24, color: YtDub.i.on ? Lux.thread : _fg),
            ),
          ),
        ),
        btn(PhosphorIconsDuotone.downloadSimple, 'Tải video',
            () => YtTools.download(context, _curId, _curTitle)),
        btn(PhosphorIconsDuotone.bookmarkSimple, 'Lưu', () => _saveSheet(_curId, _curTitle)),
        btn(PhosphorIconsDuotone.dotsThreeVertical, 'Thêm', _moreMenu),
      ],
      ),
    );
  }

  /// Mọi công cụ YouTube gom vào một menu (thay cho hàng nút xổ trên dock).
  void _moreMenu() {
    const on = Lux.thread; // đang bật
    final watch = _sub == 0 && _isWatch();
    showNeoMenu(context, [
      NeoMenuItem('Tải video trực tiếp (nhẹ, không dùng web)', PhosphorIconsDuotone.lightning, () {
        // Dừng tiếng bên web trước khi chuyển.
        _c?.evaluateJavascript(source: "document.querySelectorAll('video').forEach(function(v){v.pause()})");
        AppSettings.instance.update(() => AppSettings.instance.ytNative = true);
      }),
      NeoMenuItem(YtFast.h264 ? 'Video H.264 mượt hơn: đang bật' : 'Video H.264 mượt hơn: đang tắt',
          PhosphorIconsDuotone.gauge, () async {
        await YtFast.setH264(!YtFast.h264);
        if (mounted) setState(() {});
        // Mã này chạy từ lúc trang bắt đầu tải nên cần nạp lại trang mới có hiệu lực.
        await _applyMode();
      }, color: YtFast.h264 ? on : null, tintText: YtFast.h264),
      NeoMenuItem('YouTube + lời bài hát (mới)', PhosphorIconsDuotone.microphoneStage,
          () => Navigator.of(context)
              .push(lumiaRoute<void>((_) => const KaraScreen()))),
      NeoMenuItem('Lưu vào bộ sưu tập', PhosphorIconsDuotone.bookmarkSimple,
          () => _saveSheet(_curId, _curTitle)),
      if (watch) ...[
        NeoMenuItem('Tải video', PhosphorIconsDuotone.downloadSimple,
            () => YtTools.download(context, _curId, _curTitle)),
        NeoMenuItem(YtDub.i.on ? 'Tắt lồng tiếng' : 'Lồng tiếng (đọc phụ đề tiếng Việt)',
            PhosphorIconsDuotone.userSound,
            () => YtTools.toggleDub(context, _c, _curId),
            color: YtDub.i.on ? on : null, tintText: YtDub.i.on),
        NeoMenuItem('Cửa sổ nhỏ (giữ video)', PhosphorIconsDuotone.pictureInpicture,
            () => _popup(_curId, _curTitle)),
        NeoMenuItem('Thu nhỏ và tìm video khác', PhosphorIconsDuotone.caretDown,
            _minimize),
      ],
      NeoMenuItem(_ytTheme == 0 ? 'Nền YouTube: Tối (bấm để đổi sáng)' : 'Nền YouTube: Sáng (bấm để đổi tối)',
          _ytTheme == 0 ? PhosphorIconsDuotone.moon : PhosphorIconsDuotone.sun,
          _toggleYtTheme),
      NeoMenuItem(_syncing ? 'Đang đồng bộ…' : 'Đồng bộ với YouTube',
          _syncing ? PhosphorIconsDuotone.arrowsClockwise : PhosphorIconsDuotone.arrowsLeftRight, () => _runSync()),
      NeoMenuItem('Tự động đồng bộ', PhosphorIconsDuotone.arrowsClockwise, () {
        YtBg.setAuto(!YtBg.auto).then((_) {
          if (mounted) setState(() {});
          if (YtBg.auto) _runSync(silent: true);
        });
      }, color: YtBg.auto ? on : null, tintText: YtBg.auto),
    ]);
  }

  List<UserScript> _scripts() => _scriptsFor(_pad);

  static List<UserScript> _scriptsFor(double pad) {
    final web = WebState.instance;
    return [
        // Bỏ vệt sáng chớp khi ngón tay chạm vào video lúc đang lướt.
        UserScript(
          source: "(function(){var s=document.createElement('style');"
              "s.textContent='*{-webkit-tap-highlight-color:transparent!important}';"
              "(document.head||document.documentElement).appendChild(s);})();",
          injectionTime: UserScriptInjectionTime.AT_DOCUMENT_END,
        ),
        // Phải chạy trước mọi mã của trang: báo chỉ có H.264 để YouTube chọn luồng giải mã bằng phần cứng.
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
        UserScript(
          source: YtPlayer.openJs,
          injectionTime: UserScriptInjectionTime.AT_DOCUMENT_START,
          forMainFrameOnly: true,
        ),
        UserScript(
          source: YtPlayer.unmuteJs,
          injectionTime: UserScriptInjectionTime.AT_DOCUMENT_START,
          forMainFrameOnly: true,
        ),
        UserScript(
          source: _desktop ? _fixJs(_vw, _zoomOk) : _fixLite(pad),
          injectionTime: UserScriptInjectionTime.AT_DOCUMENT_START,
          forMainFrameOnly: true,
        ),
        if (_glass)
          UserScript(
            source: _glassJs,
            injectionTime: UserScriptInjectionTime.AT_DOCUMENT_START,
            forMainFrameOnly: true,
          ),
        if (_clean)
          UserScript(
            source: _cleanJs,
            injectionTime: UserScriptInjectionTime.AT_DOCUMENT_START,
            forMainFrameOnly: true,
          ),
        if (web.adblock && web.youtubeAds)
          UserScript(
            source: AdBlock.youtubeScript,
            injectionTime: UserScriptInjectionTime.AT_DOCUMENT_START,
            forMainFrameOnly: true,
          ),
          ];
  }

  /// Việc cần làm khi trang vừa nạp xong (cũng chạy khi gắn lại WebView đã nạp sẵn, vì khi đó không có sự kiện nạp xong).
  void _afterLoad(InAppWebViewController c, WebUri? u) {
    _everLoaded = true;
    _coverLoaded();
    _ptr?.endRefreshing();
    if (_barHide && mounted) setState(() => _barHide = false);
    c
        .evaluateJavascript(
            source:
                "(function(){var h=document.documentElement;if(h.hasAttribute('dark')||(document.body&&document.body.hasAttribute('dark')))return '1';var els=[document.body,h];for(var k=0;k<els.length;k++){if(!els[k])continue;var m=getComputedStyle(els[k]).backgroundColor.match(/[\\d.]+/g);if(m&&m.length>=3&&(m.length<4||+m[3]>0.5)){return (+m[0]+ +m[1]+ +m[2])<120?'1':'0';}}return '0'})()")
        .then((r) {
      final d = r.toString().replaceAll('"', '') == '1';
      if (d != _ytDark && mounted) setState(() => _ytDark = d);
    });
    c.canGoBack().then((v) => _canBack = v);
    _measureHdr(c);
    Timer(const Duration(milliseconds: 900), () => _measureHdr(c));
    // Tự đồng bộ một lần mỗi lần mở app, khi trang YouTube đã nạp xong.
    if (YtBg.auto && !_autoDone && (u?.host ?? '').contains('youtube.com')) {
      _autoDone = true;
      Timer(const Duration(seconds: 3), () => _runSync(silent: true));
    }
    _sync(c, u?.toString() ?? '');
  }

  static NavigationActionPolicy _navPolicy(NavigationAction a) {
    final s = a.request.url?.scheme ?? '';
    return (s == 'http' || s == 'https' || s == 'about' || s == 'blob' || s == 'data')
        ? NavigationActionPolicy.ALLOW
        : NavigationActionPolicy.CANCEL;
  }

  /// Nạp sẵn trang YouTube ở nền (gọi từ Macro sau khi app mở): lúc bạn mở mục YouTube thì trang đã có sẵn,
  /// không phải đợi tải. Chỉ làm khi bạn đã từng dùng mục YouTube và còn bật tùy chọn nạp sẵn.
  static Future<void> preheat(double bottomPad) async {
    try {
      if (_pre != null || _c != null) return;
      final p = await SharedPreferences.getInstance();
      if (!(p.getBool('yt_used') ?? false)) return;
      await YtFast.init();
      if (AppSettings.instance.ytNative) return;
      await _loadPrefsStatic();
      if (_pre != null || _c != null) return;
      _preUrl = _start;
      final h = HeadlessInAppWebView(
        initialUrlRequest: URLRequest(url: WebUri(_start)),
        initialSettings: _settings(),
        initialUserScripts: UnmodifiableListView(_scriptsFor(bottomPad)),
        onLoadStop: (c, u) => _everLoaded = true,
        shouldOverrideUrlLoading: (c, a) async => _navPolicy(a),
      );
      _pre = h;
      await h.run();
      // Trong lúc chạy nền mà mục YouTube đã tự mở WebView riêng thì bản nạp sẵn này thừa.
      if (_c != null) {
        _dropPre();
        return;
      }
      // Không ai mở mục YouTube trong 20 phút thì giải phóng bộ nhớ.
      _preT?.cancel();
      _preT = Timer(const Duration(minutes: 20), _dropPre);
    } catch (_) {
      _dropPre();
    }
  }

  static void _dropPre() {
    _preT?.cancel();
    _preT = null;
    final h = _pre;
    _pre = null;
    if (h != null) {
      try {
        h.dispose().catchError((_) {});
      } catch (_) {}
      // Chưa có WebView của màn hình nào thì trang nạp sẵn đã bỏ, lần mở tới phải nạp mới từ đầu.
      if (_c == null) _everLoaded = false;
    }
  }

  Widget _web() {
    // Chờ đọc xong cài đặt tối ưu (UA, H.264) rồi mới tạo trang, để trang đầu tiên đã dùng đúng cấu hình.
    if (!YtFast.ready) return ColoredBox(color: _bg);
    final pre = (_pre != null && _pre!.isRunning()) ? _pre : null;
    return InAppWebView(
      key: const ValueKey('yt-web'),
      keepAlive: _keep,
      headlessWebView: pre,
      initialUrlRequest: URLRequest(url: WebUri(_start)),
      initialSettings: _settings(),
      initialUserScripts: UnmodifiableListView(_scripts()),
      onWebViewCreated: (c) {
        _c = c;
        YtBg.ctrl = c;
        c.addJavaScriptHandler(
          handlerName: 'ytOpen',
          callback: (args) {
            final vid = args.isNotEmpty ? '${args[0]}' : '';
            final t = args.length > 1 ? '${args[1]}' : '';
            YtPlayer.instance.open(vid, t);
            return null;
          },
        );
        if (!_usedMarked) {
          _usedMarked = true;
          SharedPreferences.getInstance().then((p) => p.setBool('yt_used', true));
        }
        final fromPre = pre != null;
        if (fromPre) {
          _preT?.cancel();
          _preT = null;
          _pre = null;
        } else if (_pre != null) {
          _dropPre();
        }
        if (fromPre && _start != _preUrl) {
          c.loadUrl(urlRequest: URLRequest(url: WebUri(_start)));
        } else if (_everLoaded || fromPre) {
          // Trang đã có sẵn: không có sự kiện "nạp xong" nữa nên tự chạy phần việc sau khi nạp.
          () async {
            try {
              final pr = await c.getProgress() ?? 0;
              if (pr >= 100 && mounted) _afterLoad(c, await c.getUrl());
            } catch (_) {}
          }();
        }
      },
      onProgressChanged: (c, pr) {
        // Trang đã lên hình đủ xem thì mở màn phủ luôn, không đợi tải nốt ảnh và quảng cáo.
        if (pr >= 85 && _cover) _coverLoaded();
      },
      onReceivedError: (c, req, err) => _ptr?.endRefreshing(),
      onScrollChanged: (c, x, y) {
        final nav = widget.nav;
        final now = DateTime.now();
        // Thanh ẩn/hiện làm khung trang đổi cỡ nên trang tự nhích và sinh thêm sự kiện cuộn;
        // nếu nghe luôn thì giữ ngón tay là thanh ẩn rồi hiện liên tục. Sau mỗi lần đổi, bỏ qua
        // các sự kiện cuộn trong lúc khung ổn định lại.
        if (now.isBefore(_barLock)) {
          _lastY = y;
          _barAcc = 0;
          return;
        }
        final d = y - _lastY;
        _lastY = y;
        // Phải lướt liên tục một đoạn mới đổi, tránh giật vì vài điểm cuộn lẻ.
        _barAcc = (d > 0) == (_barAcc > 0) ? _barAcc + d : d;
        bool? want;
        if (y <= 60) {
          want = false;
        } else if (_barAcc > 28) {
          want = true;
        } else if (_barAcc < -28) {
          want = false;
        }
        if (want == null || want == _barHide) return;
        _barAcc = 0;
        _barLock = now.add(const Duration(milliseconds: 800));
        if (mounted) setState(() => _barHide = want!);
        if (nav == null || _focusMode) return;
        // Lướt lên (nội dung cuộn xuống) thì ẩn dock; lướt xuống thì hiện lại. Gần đầu trang luôn hiện.
        nav.setVisible(!want);
      },
      onLoadStop: (c, u) => _afterLoad(c, u),
      onUpdateVisitedHistory: (c, u, _) {
        c.canGoBack().then((v) => _canBack = v);
        if (_coverBack && !(u?.path ?? '').startsWith('/shorts')) {
          _coverBack = false;
          Timer(const Duration(milliseconds: 350), _coverLoaded);
        }
        Timer(const Duration(milliseconds: 700), () => _measureHdr(c));
        _sync(c, u?.toString() ?? '');
      },
      onConsoleMessage: (c, m) {
        if (m.message.startsWith(BgAudio.prefix)) {
          BgAudio.instance.onMessage(c, m.message);
        }
      },
      shouldOverrideUrlLoading: (c, a) async => _navPolicy(a),
      onPermissionRequest: (c, r) async => PermissionResponse(
          resources: r.resources, action: PermissionResponseAction.DENY),
    );
  }

  // Màu theo YouTube điện thoại: nền đặc, chữ đen/trắng, chữ phụ xám.
  Color get _bg => _ytDark ? const Color(0xFF0F0F0F) : Colors.white;
  Color get _fg => _ytDark ? Colors.white : const Color(0xFF0F0F0F);
  Color get _subc => _ytDark ? const Color(0xFFAAAAAA) : const Color(0xFF606060);
  Color get _chip => _ytDark ? const Color(0x26FFFFFF) : const Color(0x0D000000);

  /// Ảnh bìa 16:9: ưu tiên bản lớn, không có thì dùng bản thường.
  Widget _img(YtItem it, {bool hi = false}) {
    Widget ph() => ColoredBox(
        color: _chip, child: PhosphorIcon(PhosphorIconsDuotone.playCircle, color: _subc));
    Widget norm() => Image.network(it.thumb,
        fit: BoxFit.cover, cacheWidth: 720, errorBuilder: (_, __, ___) => ph());
    if (!hi) return norm();
    return Image.network('https://i.ytimg.com/vi/${it.id}/maxresdefault.jpg',
        fit: BoxFit.cover, cacheWidth: 1280, errorBuilder: (_, __, ___) => norm());
  }

  /// Vào Thư viện: danh sách bộ sưu tập (từ dưới lên); chạm một bộ mới thấy video trong đó.
  Widget _library() {
    if (lib.colls.isEmpty) return const SizedBox.shrink();
    if (_collIdx >= lib.colls.length) _collIdx = 0;
    return ColoredBox(color: _bg, child: _inColl ? _collView() : _collList());
  }

  /// Chỉ số các bộ sưu tập theo thứ tự đã chọn (Mới thêm hoặc Tên A-Z).
  List<int> _collOrder() {
    final idx = List<int>.generate(lib.colls.length, (i) => i);
    if (_csort == 1) {
      idx.sort((a, b) => foldVietnamese(lib.colls[a].name)
          .compareTo(foldVietnamese(lib.colls[b].name)));
    }
    return idx;
  }

  Future<void> _newColl() async {
    final name = await _askName('Bộ sưu tập mới');
    if (name != null && name.isNotEmpty) {
      lib.add(name);
      setState(() => _collIdx = lib.colls.length - 1);
    }
  }

  void _openColl(int i) => setState(() {
        _collIdx = i;
        _inColl = true;
      });

  /// Hình bìa của bộ: ảnh riêng (từ máy hoặc của một video) nếu đã chọn, không thì video đầu tiên.
  Widget _collPic(YtColl c, bool hi) {
    Widget empty() => ColoredBox(
        color: _chip, child: PhosphorIcon(PhosphorIconsDuotone.filmReel, color: _subc));
    if (CoverTemplate.isTemplate(c.cover)) {
      return CoverTemplate(c.cover,
          original: c.items.isEmpty ? null : _img(c.items.first, hi: hi));
    }
    if (c.cover.startsWith('f:')) {
      final f = File(c.cover.substring(2));
      if (f.existsSync()) {
        return Image.file(f, fit: BoxFit.cover, cacheWidth: 720, errorBuilder: (_, __, ___) => empty());
      }
    } else if (c.cover.startsWith('v:')) {
      return _img(YtItem(c.cover.substring(2), ''), hi: hi);
    }
    return c.items.isEmpty ? empty() : _img(c.items.first, hi: hi);
  }

  /// Ảnh bìa của một bộ: video đầu tiên, có nhãn số video.
  Widget _collCover(YtColl c, {bool hi = false}) {
    return Stack(
      fit: StackFit.expand,
      children: [
        _collPic(c, hi),
        Positioned(
          right: 4,
          bottom: 4,
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
            decoration: BoxDecoration(
                color: Colors.black54, borderRadius: BorderRadius.circular(8)),
            child: Row(mainAxisSize: MainAxisSize.min, children: [
              const PhosphorIcon(PhosphorIconsDuotone.playlist, size: 14, color: Colors.white),
              const SizedBox(width: 2),
              Text('${c.items.length}',
                  style: const TextStyle(
                      color: Colors.white, fontSize: 11, fontWeight: FontWeight.w600)),
            ]),
          ),
        ),
      ],
    );
  }

  Widget _collRow(int i) {
    final c = lib.colls[i];
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () => _openColl(i),
        onLongPress: () => _collMenu(c),
        child: Container(
          padding: const EdgeInsets.fromLTRB(6, 6, 2, 6),
          decoration:
              BoxDecoration(color: _chip, borderRadius: BorderRadius.circular(14)),
          child: Row(
            children: [
              ClipRRect(
                borderRadius: BorderRadius.circular(9),
                child: SizedBox(width: 92, height: 52, child: _collCover(c)),
              ),
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(10, 0, 0, 0),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(c.name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                              fontSize: 13.5, fontWeight: FontWeight.w700, color: _fg)),
                      Text('${c.items.length} video',
                          style: TextStyle(fontSize: 11.5, color: _subc)),
                    ],
                  ),
                ),
              ),
              GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: () => _collMenu(c),
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 8),
                  child: PhosphorIcon(PhosphorIconsDuotone.dotsThreeVertical, size: 20, color: _fg),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _collTile(int i, {bool dense = false}) {
    final c = lib.colls[i];
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: () => _openColl(i),
      onLongPress: () => _collMenu(c),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          ClipRRect(
            borderRadius: BorderRadius.circular(10),
            child: AspectRatio(aspectRatio: 2 / 3, child: _collCover(c)),
          ),
          const SizedBox(height: 6),
          Text(c.name,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                  fontSize: dense ? 11 : 12.5,
                  height: 1.25,
                  fontWeight: FontWeight.w600,
                  color: _fg)),
        ],
      ),
    );
  }

  /// Kích thước bìa dọc (2:3, như bìa sách) cho kiểu vuốt: vừa bề ngang trang, không tràn chiều cao.
  Size _portraitSize(BoxConstraints bc) {
    final pageW = bc.maxWidth * 0.74 - 12;
    final availH = bc.maxHeight - (widget.bottomPad - 6) - 8 - 80;
    var h = pageW * 1.5;
    if (h > availH) h = availH;
    if (h < 120) h = 120;
    return Size(h / 1.5, h);
  }

  Widget _collCarousel(List<int> order) {
    return LayoutBuilder(builder: (ctx, bc) {
    final sz = _portraitSize(bc);
    return Padding(
      padding: EdgeInsets.only(bottom: widget.bottomPad - 6, top: 8),
      child: PageView.builder(
        key: ValueKey('ccar${order.length}'),
        controller: _cpage,
        itemCount: order.length,
        itemBuilder: (_, k) {
          final i = order[k];
          final c = lib.colls[i];
          return AnimatedBuilder(
            animation: _cpage,
            builder: (_, child) {
              var d = k.toDouble();
              if (_cpage.hasClients && _cpage.position.haveDimensions) {
                d = ((_cpage.page ?? 0) - k).abs();
              }
              final t = (1 - d * 0.18).clamp(0.74, 1.0).toDouble();
              return Center(
                child: Transform.scale(
                  scale: t,
                  child: Opacity(
                      opacity: (1 - d * 0.4).clamp(0.45, 1.0).toDouble(), child: child),
                ),
              );
            },
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: () => _openColl(i),
              onLongPress: () => _collMenu(c),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 6),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    DecoratedBox(
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(16),
                        boxShadow: const [
                          BoxShadow(
                              color: Colors.black38, blurRadius: 14, offset: Offset(0, 6)),
                        ],
                      ),
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(16),
                        child: SizedBox(
                            width: sz.width,
                            height: sz.height,
                            child: _collCover(c, hi: true)),
                      ),
                    ),
                    const SizedBox(height: 10),
                    Text(c.name,
                        maxLines: 2,
                        textAlign: TextAlign.center,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                            fontSize: 14, fontWeight: FontWeight.w600, color: _fg)),
                  ],
                ),
              ),
            ),
          );
        },
      ),
    );
    });
  }

  Widget _libTabBtn(String t, int i) {
    final on = _libTab == i;
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: () => setState(() => _libTab = i),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 10, 4, 10),
        child: Text(t,
            style: TextStyle(
                fontSize: on ? 16 : 14.5,
                fontWeight: on ? FontWeight.w800 : FontWeight.w500,
                color: on ? _fg : _subc)),
      ),
    );
  }

  /// Video YouTube đã tải về: tệp trong thư mục YouTube, kèm các lượt tải đang chạy.
  Future<List<FileSystemEntity>> _dlFiles() async {
    try {
      final d = await DownloadCenter.instance.dirSub('YouTube');
      final l = d.listSync().whereType<File>().toList()
        ..sort((a, b) => b.statSync().modified.compareTo(a.statSync().modified));
      return l;
    } catch (_) {
      return [];
    }
  }

  String _mbOf(int b) => '${(b / 1048576).toStringAsFixed(1)} MB';

  Widget _dlView() {
    return ListenableBuilder(
      listenable: DownloadCenter.instance,
      builder: (context, _) {
        final live = [
          for (final d in DownloadCenter.instance.items)
            if (d.sub == 'YouTube' && d.state != DlState.done) d
        ];
        final liveNames = {for (final d in live) d.name};
        return FutureBuilder<List<FileSystemEntity>>(
          key: ValueKey('dl${DownloadCenter.instance.items.length}${live.length}'),
          future: _dlFiles(),
          builder: (context, snap) {
            final files = [
              for (final f in snap.data ?? <FileSystemEntity>[])
                if (!liveNames.contains(f.uri.pathSegments.last)) f
            ];
            if (live.isEmpty && files.isEmpty) {
              return Center(
                child: Padding(
                  padding: const EdgeInsets.all(28),
                  child: Text(
                      snap.connectionState == ConnectionState.done
                          ? 'Chưa có video tải về.\nMở một video rồi bấm nút tải xuống ở thanh trên.'
                          : '',
                      textAlign: TextAlign.center,
                      style: TextStyle(color: _subc)),
                ),
              );
            }
            return ListView(
              padding: EdgeInsets.fromLTRB(12, 4, 12, widget.bottomPad),
              children: [
                for (final d in live)
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    leading: PhosphorIcon(
                        d.state == DlState.failed
                            ? PhosphorIconsDuotone.warningCircle
                            : PhosphorIconsDuotone.arrowCircleDown,
                        color: _fg),
                    title: Text(d.name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(color: _fg, fontSize: 14)),
                    subtitle: d.state == DlState.failed
                        ? Text('Lỗi: ${d.error}',
                            maxLines: 3,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(color: Colors.redAccent, fontSize: 12))
                        : Padding(
                            padding: const EdgeInsets.only(top: 4),
                            child: LinearProgressIndicator(value: d.fraction),
                          ),
                    trailing: d.state == DlState.failed
                        ? GestureDetector(
                            onTap: () => DownloadCenter.instance.remove(d),
                            child: PhosphorIcon(PhosphorIconsDuotone.x, color: _fg))
                        : null,
                  ),
                for (final f in files)
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    leading: PhosphorIcon(
                        RegExp(r'\.(m4a|mp3|opus|weba)$', caseSensitive: false)
                                .hasMatch(f.path)
                            ? PhosphorIconsDuotone.musicNote
                            : PhosphorIconsDuotone.filmStrip,
                        color: _fg),
                    title: Text(f.uri.pathSegments.last,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(color: _fg, fontSize: 14)),
                    subtitle: Text(_mbOf((f as File).lengthSync()),
                        style: TextStyle(color: _subc, fontSize: 12)),
                    trailing: GestureDetector(
                      onTap: () => _dlMenu(f),
                      child: Padding(
                          padding: const EdgeInsets.all(6),
                          child: PhosphorIcon(PhosphorIconsDuotone.dotsThreeVertical, color: _fg)),
                    ),
                    onTap: () => _dlOpen(f),
                  ),
              ],
            );
          },
        );
      },
    );
  }

  Future<void> _dlOpen(FileSystemEntity f) async {
    final r = await OpenFilex.open(f.path);
    if (r.type != ResultType.done && mounted) {
      showToast(context, 'Không mở được tệp: ${r.message}');
    }
  }

  void _dlMenu(FileSystemEntity f) {
    showNeoMenu(context, [
      NeoMenuItem('Mở', PhosphorIconsDuotone.play, () => _dlOpen(f)),
      NeoMenuItem('Xóa tệp', PhosphorIconsDuotone.trash, () {
        try {
          f.deleteSync();
        } catch (_) {}
        if (mounted) setState(() {});
      }, color: Colors.redAccent),
    ]);
  }

  /// Danh sách các bộ sưu tập, cùng cách xem và sắp xếp như trong từng bộ.
  Widget _collList() {
    final order = _collOrder();
    return Column(
      children: [
        Row(children: [
          _libTabBtn('Thư viện', 0),
          _libTabBtn('Tải xuống', 1),
          const Spacer(),
          if (_libTab == 0) ...[
            GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: _newColl,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(8, 10, 8, 10),
                child: PhosphorIcon(PhosphorIconsDuotone.plus, size: 26, color: _fg),
              ),
            ),
            GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: _collSheet,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(8, 10, 14, 10),
                child: PhosphorIcon(PhosphorIconsDuotone.sortAscending, size: 26, color: _fg),
              ),
            ),
          ],
        ]),
        Expanded(
          child: _libTab == 1
              ? _dlView()
              : _mode == 1
              ? _collCarousel(order)
              : _mode == 2
                  ? GridView.builder(
                      key: ValueKey('cgrid$_cols'),
                      reverse: true,
                      padding: EdgeInsets.fromLTRB(12, 6, 12, widget.bottomPad),
                      gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                        crossAxisCount: _cols,
                        mainAxisSpacing: 10,
                        crossAxisSpacing: 10,
                        childAspectRatio: const [0.57, 0.54, 0.5, 0.47][_cols - 2],
                      ),
                      itemCount: order.length,
                      itemBuilder: (_, k) => _collTile(order[k], dense: _cols >= 4),
                    )
                  : ListView.builder(
                      reverse: true,
                      padding: EdgeInsets.fromLTRB(12, 6, 12, widget.bottomPad),
                      itemCount: order.length,
                      itemBuilder: (_, k) => _collRow(order[k]),
                    ),
        ),
      ],
    );
  }

  /// Video trong một bộ sưu tập, theo cách xem và thứ tự đã chọn.
  List<YtItem> _collItems(YtColl c) {
    final l = List<YtItem>.of(c.items);
    if (_csort == 1) {
      l.sort((a, b) =>
          foldVietnamese(a.title).compareTo(foldVietnamese(b.title)));
    }
    return l;
  }

  /// Bảng cách xem và sắp xếp của Thư viện (giống nút sắp xếp bên Tủ phim).
  Future<void> _collSheet() async {
    Widget chip(StateSetter set, String label, bool on, VoidCallback f) =>
        GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: () {
            set(f);
            setState(() {});
            _savePrefs();
          },
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 200),
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
            decoration: on
                ? LuxDecoration(black: true, dark: _ytDark, depth: 2, shadow: false)
                : BoxDecoration(
                    borderRadius: BorderRadius.circular(99),
                    color: _chip,
                    border: Border.all(color: _subc.withValues(alpha: 0.45)),
                  ),
            child: Text(label,
                style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w800,
                    color: on ? Lux.goldOnBlack : _fg)),
          ),
        );
    Widget group(String title, List<Widget> chips) => Padding(
          padding: const EdgeInsets.only(bottom: 12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(title,
                  style: TextStyle(
                      fontSize: 12, fontWeight: FontWeight.w800, color: _subc)),
              const SizedBox(height: 6),
              Wrap(spacing: 8, runSpacing: 8, children: chips),
            ],
          ),
        );
    await showModalBottomSheet<void>(
      context: context,
      backgroundColor: Colors.transparent,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, set) => SafeArea(
          child: Container(
            margin: const EdgeInsets.all(12),
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 4),
            decoration: BoxDecoration(
              color: _ytDark ? const Color(0xFF212121) : Colors.white,
              borderRadius: BorderRadius.circular(22),
              boxShadow: const [BoxShadow(color: Colors.black38, blurRadius: 18)],
            ),
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  group('Cách xem', [
                    for (final m in const [0, 1, 2])
                      chip(
                          set,
                          const ['Danh sách', 'Bìa vuốt ngang', 'Lưới bìa'][m],
                          _mode == m,
                          () => _mode = m),
                  ]),
                  if (_mode == 2)
                    group('Số cột', [
                      for (final c in const [2, 3, 4, 5])
                        chip(set, '$c cột', _cols == c, () => _cols = c),
                    ]),
                  group('Sắp xếp', [
                    chip(set, 'Mới thêm', _csort == 0, () => _csort = 0),
                    chip(set, 'Tên A-Z', _csort == 1, () => _csort = 1),
                  ]),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  /// Bìa vuốt ngang: mỗi video một ảnh lớn, ảnh ở giữa to nhất.
  Widget _carousel(YtColl cur, List<YtItem> items) {
    return LayoutBuilder(builder: (ctx, bc) {
    final sz = _portraitSize(bc);
    return Padding(
      padding: EdgeInsets.only(bottom: widget.bottomPad - 6, top: 8),
      child: PageView.builder(
        key: ValueKey('ycar$_collIdx${items.length}'),
        controller: _cpage,
        itemCount: items.length,
        itemBuilder: (_, i) {
          final it = items[i];
          return AnimatedBuilder(
            animation: _cpage,
            builder: (_, child) {
              var d = i.toDouble();
              if (_cpage.hasClients && _cpage.position.haveDimensions) {
                d = ((_cpage.page ?? 0) - i).abs();
              }
              final t = (1 - d * 0.18).clamp(0.74, 1.0).toDouble();
              return Center(
                child: Transform.scale(
                  scale: t,
                  child: Opacity(
                      opacity: (1 - d * 0.4).clamp(0.45, 1.0).toDouble(),
                      child: child),
                ),
              );
            },
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: () => _open(it),
              onLongPress: () => _itemMenu(cur, it),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 6),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    DecoratedBox(
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(16),
                        boxShadow: const [
                          BoxShadow(color: Colors.black38, blurRadius: 14, offset: Offset(0, 6)),
                        ],
                      ),
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(16),
                        child: SizedBox(
                            width: sz.width,
                            height: sz.height,
                            child: _img(it, hi: true)),
                      ),
                    ),
                    const SizedBox(height: 10),
                    Text(it.title.isEmpty ? it.id : it.title,
                        maxLines: 2,
                        textAlign: TextAlign.center,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                            fontSize: 14,
                            height: 1.25,
                            fontWeight: FontWeight.w600,
                            color: _fg)),
                  ],
                ),
              ),
            ),
          );
        },
      ),
    );
    });
  }

  /// Video trong một bộ sưu tập.
  Widget _collView() {
    final cur = lib.colls[_collIdx];
    final items = _collItems(cur);
    return Column(
      children: [
        // Đầu bộ sưu tập: quay lại danh sách, tên, nút cách xem và sắp xếp.
        Row(children: [
          GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: () => setState(() => _inColl = false),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(14, 10, 10, 10),
              child: PhosphorIcon(PhosphorIconsDuotone.arrowLeft, size: 24, color: _fg),
            ),
          ),
          Expanded(
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onLongPress: () => _collMenu(cur),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(cur.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                          fontSize: 16, fontWeight: FontWeight.w700, color: _fg)),
                  Text('${cur.items.length} video',
                      style: TextStyle(fontSize: 12, color: _subc)),
                ],
              ),
            ),
          ),
          GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: _collSheet,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(8, 10, 14, 10),
              child: PhosphorIcon(PhosphorIconsDuotone.sortAscending, size: 26, color: _fg),
            ),
          ),
        ]),
        Expanded(
          child: cur.items.isEmpty
              ? Center(
                  child: Padding(
                    padding: EdgeInsets.only(bottom: widget.bottomPad),
                    child: Text('Chưa có video. Mở một video ở mục Xem rồi bấm Lưu.',
                        textAlign: TextAlign.center, style: TextStyle(color: _subc)),
                  ),
                )
              : _mode == 1
                  ? _carousel(cur, items)
                  : _mode == 2
                      ? GridView.builder(
                          key: ValueKey('ygrid$_cols'),
                          // Mục đầu nằm sát đáy, mọc dần lên trên: dễ dùng một tay.
                          reverse: true,
                          padding: EdgeInsets.fromLTRB(12, 6, 12, widget.bottomPad),
                          gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                            crossAxisCount: _cols,
                            mainAxisSpacing: 10,
                            crossAxisSpacing: 10,
                            childAspectRatio: const [0.57, 0.54, 0.5, 0.47][_cols - 2],
                          ),
                          itemCount: items.length,
                          itemBuilder: (_, i) =>
                              _card(cur, items[i], small: true, dense: _cols >= 4),
                        )
                      : ListView.builder(
                          reverse: true,
                          padding: EdgeInsets.fromLTRB(12, 6, 12, widget.bottomPad),
                          itemCount: items.length,
                          itemBuilder: (_, i) => _row(cur, items[i]),
                        ),
        ),
      ],
    );
  }

  /// Danh sách gọn như dạng bìa sách bên Tủ phim: khung nhỏ, ảnh 16:9 thấp, tên hai dòng.
  Widget _row(YtColl coll, YtItem it) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () => _open(it),
        onLongPress: () => _itemMenu(coll, it),
        child: Container(
          padding: const EdgeInsets.fromLTRB(6, 6, 2, 6),
          decoration: BoxDecoration(
            color: _chip,
            borderRadius: BorderRadius.circular(14),
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              ClipRRect(
                borderRadius: BorderRadius.circular(9),
                child: SizedBox(width: 92, height: 52, child: _img(it)),
              ),
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(10, 0, 0, 0),
                  child: Text(it.title.isEmpty ? it.id : it.title,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                          fontSize: 13,
                          height: 1.25,
                          fontWeight: FontWeight.w600,
                          color: _fg)),
                ),
              ),
              GestureDetector(
                onTap: () => _itemMenu(coll, it),
                behavior: HitTestBehavior.opaque,
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 8),
                  child: PhosphorIcon(PhosphorIconsDuotone.dotsThreeVertical, size: 20, color: _fg),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  /// Thẻ video: lớn (tràn ngang như trang chủ YouTube điện thoại) hoặc nhỏ trong lưới.
  Widget _card(YtColl coll, YtItem it, {bool small = false, bool dense = false}) {
    final title = Text(it.title.isEmpty ? it.id : it.title,
        maxLines: 2,
        overflow: TextOverflow.ellipsis,
        style: TextStyle(
            fontSize: dense ? 11 : (small ? 12.5 : 14.5),
            height: 1.25,
            fontWeight: FontWeight.w500,
            color: _fg));
    final more = GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: () => _itemMenu(coll, it),
      child: Padding(
        padding: EdgeInsets.fromLTRB(dense ? 2 : 6, 0, 0, 0),
        child: PhosphorIcon(PhosphorIconsDuotone.dotsThreeVertical, size: dense ? 15 : (small ? 20 : 22), color: _fg),
      ),
    );
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: () => _open(it),
      onLongPress: () => _itemMenu(coll, it),
      child: small
          ? Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                ClipRRect(
                  borderRadius: BorderRadius.circular(10),
                  child: AspectRatio(aspectRatio: 2 / 3, child: _img(it, hi: true)),
                ),
                const SizedBox(height: 6),
                Expanded(
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [Expanded(child: title), more],
                  ),
                ),
              ],
            )
          : Padding(
              padding: const EdgeInsets.only(bottom: 16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  AspectRatio(aspectRatio: 16 / 9, child: _img(it, hi: true)),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(12, 10, 8, 0),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [Expanded(child: title), more],
                    ),
                  ),
                ],
              ),
            ),
    );
  }

  void _itemMenu(YtColl coll, YtItem it) {
    showNeoMenu(context, [
      NeoMenuItem('Xem', PhosphorIconsDuotone.play, () => _open(it)),
      NeoMenuItem('Cửa sổ nhỏ', PhosphorIconsDuotone.pictureInpicture,
          () => _popup(it.id, it.title)),
      NeoMenuItem('Xóa khỏi bộ sưu tập', PhosphorIconsDuotone.trash, () {
        coll.items.remove(it);
        lib.changed();
      }, color: Colors.redAccent),
    ]);
  }

  /// Xóa file ảnh bìa riêng cũ (nếu là ảnh từ máy) khi đổi sang bìa khác.
  void _dropCoverFile(YtColl c) {
    if (!c.cover.startsWith('f:')) return;
    try {
      final f = File(c.cover.substring(2));
      if (f.existsSync()) f.deleteSync();
    } catch (_) {}
  }

  Future<void> _coverFromDevice(YtColl c) async {
    final res = await FilePicker.platform.pickFiles(type: FileType.image);
    final src = res?.files.single.path;
    if (src == null) return;
    try {
      final docs = await getApplicationDocumentsDirectory();
      final dir = Directory('${docs.path}/yt_cov');
      if (!dir.existsSync()) dir.createSync(recursive: true);
      final dot = src.lastIndexOf('.');
      final ext = dot > src.lastIndexOf('/') ? src.substring(dot) : '.jpg';
      final dest = '${dir.path}/${DateTime.now().millisecondsSinceEpoch}$ext';
      await File(src).copy(dest);
      _dropCoverFile(c);
      c.cover = 'f:$dest';
      lib.changed();
      if (mounted) setState(() {});
    } catch (_) {
      if (mounted) showToast(context, 'Không đặt được ảnh bìa này.');
    }
  }

  Future<void> _coverFromVideo(YtColl c) async {
    final id = await showModalBottomSheet<String>(
      context: context,
      backgroundColor: _bg,
      isScrollControlled: true,
      builder: (ctx) => SafeArea(
        child: ConstrainedBox(
          constraints: BoxConstraints(maxHeight: MediaQuery.of(ctx).size.height * 0.7),
          child: GridView.builder(
            padding: const EdgeInsets.all(12),
            gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                crossAxisCount: 2,
                mainAxisSpacing: 10,
                crossAxisSpacing: 10,
                childAspectRatio: 16 / 9),
            itemCount: c.items.length,
            itemBuilder: (_, i) => GestureDetector(
              onTap: () => Navigator.pop(ctx, c.items[i].id),
              child: ClipRRect(
                  borderRadius: BorderRadius.circular(10), child: _img(c.items[i])),
            ),
          ),
        ),
      ),
    );
    if (id == null) return;
    _dropCoverFile(c);
    c.cover = 'v:$id';
    lib.changed();
    if (mounted) setState(() {});
  }

  Future<void> _coverTemplates(YtColl c) async {
    final r = await showCoverPicker(context,
        original: c.items.isEmpty ? null : _img(c.items.first), current: c.cover);
    if (r == null || !mounted) return;
    if (r == 'import') {
      await _coverFromDevice(c);
      return;
    }
    _dropCoverFile(c);
    c.cover = r;
    lib.changed();
    if (mounted) setState(() {});
  }

  void _coverMenu(YtColl c) {
    showNeoMenu(context, [
      NeoMenuItem('Mẫu ảnh bìa', PhosphorIconsDuotone.sparkle, () => _coverTemplates(c)),
      NeoMenuItem('Ảnh từ máy', PhosphorIconsDuotone.images, () => _coverFromDevice(c)),
      if (c.items.isNotEmpty)
        NeoMenuItem('Ảnh của một video trong bộ', PhosphorIconsDuotone.filmReel,
            () => _coverFromVideo(c)),
      if (c.cover.isNotEmpty)
        NeoMenuItem('Về bìa mặc định', PhosphorIconsDuotone.arrowCounterClockwise, () {
          _dropCoverFile(c);
          c.cover = '';
          lib.changed();
          if (mounted) setState(() {});
        }),
    ]);
  }

  void _collMenu(YtColl c) {
    showNeoMenu(context, [
      // Bộ "Xem sau" (bộ đầu tiên) không đổi ảnh bìa.
      if (!identical(c, lib.colls.first))
        NeoMenuItem('Đổi ảnh bìa', PhosphorIconsDuotone.image, () => _coverMenu(c)),
      NeoMenuItem('Đổi tên', PhosphorIconsDuotone.pencilSimple, () async {
        final n = await _askName('Đổi tên', c.name);
        if (n != null && n.isNotEmpty) {
          c.name = n;
          lib.changed();
        }
      }),
      if (lib.colls.length > 1)
        NeoMenuItem('Xóa bộ sưu tập', PhosphorIconsDuotone.trash, () {
          lib.colls.remove(c);
          _collIdx = 0;
          _inColl = false;
          lib.changed();
        }, color: Colors.redAccent),
    ]);
  }

  @override
  Widget build(BuildContext context) {
    final out = _barOut;
    if (out != _barWas) {
      _barWas = out;
      if (!out) _barLay = false;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        _barCtl.animateTo(_barWas ? 1.0 : 0.0, curve: Curves.easeInOutCubic);
      });
    }
    return Column(
      children: [
        Expanded(
          child: IndexedStack(
            index: _sub,
            children: [
              // Khung YouTube (gồm cả dải dưới dock) là một khối đặc, không lộ hình nền app.
              ColoredBox(
                color: _ytDark ? const Color(0xFF0F0F0F) : Colors.white,
                child: Stack(
                  clipBehavior: Clip.hardEdge,
                  children: [
                    // Trang đẩy lên cho thanh đầu trang gốc của YouTube nằm khuất dưới thanh của app.
                    // Lúc thanh ẩn/hiện chỉ dịch chuyển trang (không đổi cỡ WebView từng khung hình).
                    Positioned(
                      key: const ValueKey('yt-page'),
                      left: 0,
                      right: 0,
                      bottom: 0,
                      top: _showTop
                          ? (_barLay && out ? 0.0 : kYtTopH) - _hdr
                          : (_watchBarOn ? kWatchBarH : 0),
                      child: AnimatedBuilder(
                        animation: _barCtl,
                        child: _web(),
                        builder: (context, child) => Transform.translate(
                          offset: Offset(
                              0,
                              _showTop && !(_barLay && out)
                                  ? -kYtTopH * _barCtl.value
                                  : 0),
                          child: child,
                        ),
                      ),
                    ),
                    if (_watchBarOn)
                      Positioned(
                        key: const ValueKey('yt-watch'),
                        left: 0,
                        right: 0,
                        top: 0,
                        height: kWatchBarH,
                        child: ColoredBox(color: _bg, child: _watchBar()),
                      ),
                    if (_showTop)
                      Positioned(
                        key: const ValueKey('yt-top'),
                        left: 0,
                        right: 0,
                        top: 0,
                        height: kYtTopH,
                        child: AnimatedBuilder(
                          animation: _barCtl,
                          child: RepaintBoundary(
                            child: ColoredBox(
                              color: _ytDark ? const Color(0xFF0F0F0F) : Colors.white,
                              child: _topBar(),
                            ),
                          ),
                          builder: (context, child) => IgnorePointer(
                            ignoring: _barCtl.value > 0.6,
                            child: Transform.translate(
                              offset: Offset(0, -kYtTopH * _barCtl.value),
                              child: Opacity(
                                opacity: (1 - _barCtl.value).clamp(0.0, 1.0),
                                child: child,
                              ),
                            ),
                          ),
                        ),
                      ),
                    if (_showTop && _qf.hasFocus)
                      Positioned(
                        key: const ValueKey('yt-sug'),
                        left: 0,
                        right: 0,
                        top: kYtTopH,
                        bottom: 0,
                        child: _sugPanel(),
                      ),
                    Positioned.fill(
                      key: const ValueKey('yt-cover'),
                      child: IgnorePointer(
                        ignoring: !_cover,
                        child: AnimatedOpacity(
                          // Phủ ngay, chỉ mờ dần lúc mở ra: phủ từ từ thì vẫn thấy trang chớp.
                          duration: _cover ? Duration.zero : const Duration(milliseconds: 220),
                          curve: Curves.easeOut,
                          opacity: _cover ? 1 : 0,
                          child: ColoredBox(
                            color: _ytDark ? const Color(0xFF0F0F0F) : Colors.white,
                            child: Center(
                              child: LumiaDots(
                                  count: 5,
                                  color: _ytDark ? Colors.white : const Color(0xFF111111)),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              _library(),
            ],
          ),
        ),
      ],
    );
  }
}


/// Thông tin chung để thanh nút của YouTube (nằm trên dock) vẽ lại khi trạng thái đổi.
class YtUi extends ChangeNotifier {
  YtUi._();
  static final YtUi i = YtUi._();

  /// Đang ở Shorts: ẩn các thanh phụ để video chiếm cả màn hình.
  static bool shorts = false;
  void bump() {
    // Hoãn tới sau khung hình để không vẽ lại giữa lúc đang dựng giao diện.
    WidgetsBinding.instance.addPostFrameCallback((_) => notifyListeners());
  }
}

/// Hàng nút ngang của mục YouTube: Xem, Thư viện, Lưu, Cửa sổ nhỏ, Máy tính/Điện thoại, Gọn, Trang chủ.
/// Hiện phía trên dock khi bấm nút xổ cạnh mục YouTube.
/// Chiều cao thanh tìm kiếm trên cùng của mục YouTube (kể cả khoảng đệm).
const double kYtTopH = 34;

/// Chiều cao chỗ thanh dock phụ của YouTube chiếm (kể cả khoảng đệm).
const double kYtNavH = 46;

/// Chiều cao thanh mỏng phía trên khi xem video.
const double kWatchBarH = 40;

/// Thanh dock phụ của YouTube (Trang chủ, Shorts, Đăng ký, Bạn).
class YouTubeNavBar extends StatelessWidget {
  const YouTubeNavBar({super.key});

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: YtUi.i,
        builder: (_, __) =>
            _YouTubeViewState._active?._navBar() ?? const SizedBox(height: kYtNavH),
      );
}
