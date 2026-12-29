import 'core/frame_meter.dart';
import 'package:flutter/material.dart';
import 'dart:async';

import 'package:app_links/app_links.dart';
import 'package:flutter/services.dart';

import 'core/app_settings.dart';
import 'core/bg_audio.dart';
import 'features/macro/youtube/yt_bg.dart';
import 'features/macro/youtube/yt_native_player.dart';
import 'core/toast.dart';
import 'core/video_ctl.dart';
import 'core/theme/app_theme.dart';
import 'core/widgets/cat_route.dart';
import 'core/widgets/floating_nav.dart';
import 'core/widgets/neo_controls.dart' show watchMenuTaps;
import 'core/widgets/slide_stack.dart';
import 'features/settings/app_settings_screen.dart';
import 'features/macro/macro_hub_screen.dart';
import 'features/macro/macro_mini.dart';
import 'features/macro/youtube/yt_player.dart';
import 'features/macro/library/macro_store.dart';
import 'features/music/music_screen.dart';
import 'features/music/ytm/ytm_player.dart';
import 'features/music/ytm/ytm_sync.dart';
import 'features/web/web_screen.dart';
import 'core/yt_jar.dart';
import 'features/web/web_state.dart';
import 'features/web/web_tools.dart' show DownloadCenter;

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  // Trước mọi WebView: tách kho đăng nhập YouTube khỏi phần còn lại.
  await YtJar.init();
  watchMenuTaps();
  SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
  await AppSettings.instance.load();
  BgAudio.instance.init();
  YtBg.i.init();
  YtmSync.i.init();
  await YtLast.load();
  await DownloadCenter.loadThreads();
  await VideoCtl.loadProfiles();
  await WebState.instance.load();
  // Tủ phim và video vừa xem có sẵn trước khung hình đầu: trang chủ hiện đủ thẻ một lượt, không bật thêm
  // thẻ muộn đẩy bố cục. Quá lâu (hay lỗi) thì khỏi đợi, dữ liệu vẫn tự nạp tiếp.
  try {
    await Future.wait<void>([MacroStore.instance.load(), NativeYt.i.loadHistory()])
        .timeout(const Duration(milliseconds: 500));
  } catch (_) {}
  runApp(const CubixApp());
}

class CubixApp extends StatelessWidget {
  const CubixApp({super.key});

  @override
  Widget build(BuildContext context) {
    final st = AppSettings.instance;
    return ListenableBuilder(
      listenable: st,
      builder: (context, _) => MaterialApp(
        title: 'Catweb',
        navigatorKey: appNavKey,
        debugShowCheckedModeBanner: false,
        theme: AppTheme.light(font: st.fontFamily),
        darkTheme: AppTheme.dark(font: st.fontFamily),
        themeMode: st.mode,
        // Cỡ chữ hệ thống quá lớn làm vỡ khung: giữ trong khoảng vừa màn hình,
        // rồi nhân với cỡ chữ và thu phóng người dùng chọn.
        builder: (context, child) {
          final mq = MediaQuery.of(context);
          final sys = mq.textScaler.scale(1.0).clamp(0.9, 1.15).toDouble();
          var data = mq.copyWith(
              textScaler: TextScaler.linear(sys * st.fontScale));
          Widget w = child!;
          final z = st.zoom;
          if ((z - 1).abs() > 0.01) {
            final size = mq.size;
            data = data.copyWith(
              size: Size(size.width / z, size.height / z),
              padding: mq.padding / z,
              viewPadding: mq.viewPadding / z,
              viewInsets: mq.viewInsets / z,
            );
            w = FittedBox(
              fit: BoxFit.fill,
              child: SizedBox(
                  width: size.width / z, height: size.height / z, child: w),
            );
          }
          return MediaQuery(
            data: data,
            // Thanh trạng thái trong suốt, biểu tượng hợp với nền; trang nào khác thì tự ghi đè.
            child: AnnotatedRegion<SystemUiOverlayStyle>(
              value: AppTheme.bars(Theme.of(context).brightness == Brightness.light),
              child: Stack(
                fit: StackFit.expand,
                children: [
                  w,
                  const MacroMiniHost(),
                  const YtPlayerHost(),
                  const FrameMeterOverlay()
                ],
              ),
            ),
          );
        },
        home: const Shell(),
      ),
    );
  }
}

/// Khung chính: ba mục Web / Macro / Music, điều hướng bằng nút web nổi.
class Shell extends StatefulWidget {
  const Shell({super.key});

  @override
  State<Shell> createState() => _ShellState();
}

class _ShellState extends State<Shell>
    with WidgetsBindingObserver, SingleTickerProviderStateMixin {
  final _nav = NavController();
  // Mở app: một chấm nhỏ loang rộng ra, giao diện đi một mạch từ dưới lên rồi dừng (không nảy).
  late final AnimationController _intro = AnimationController(
      vsync: this, duration: const Duration(milliseconds: 700));

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _nav.addListener(_changed);
    _nav.onSettings = () {
      appNavKey.currentState
          ?.push(lumiaRoute<void>((_) => const AppSettingsScreen()));
    };
    // Đợi khung hình đầu dựng xong rồi mới chạy, để việc dựng giao diện không ăn mất đoạn đầu hiệu ứng.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _intro.forward();
    });
    _listenLinks();
  }

  StreamSubscription<Uri>? _linkSub;

  /// Link http/https mở từ app khác (khi Catweb là trình duyệt mặc định).
  void _listenLinks() {
    try {
      // uriLinkStream đã phát cả link lúc mở app (app_links 6): gọi thêm getInitialLink là mở hai thẻ.
      _linkSub = AppLinks().uriLinkStream.listen(_onLink);
    } catch (_) {}
  }

  void _onLink(Uri uri) {
    if (uri.scheme != 'http' && uri.scheme != 'https') return;
    final web = WebState.instance;
    _nav.select(AppTab.web);
    final open = web.openExternal;
    if (open != null) {
      open(uri.toString());
    } else {
      web.pendingUrl = uri.toString();
    }
  }

  @override
  void didChangeMetrics() {
    final views = WidgetsBinding.instance.platformDispatcher.views;
    if (views.isEmpty) return;
    _nav.setKeyboard(views.first.viewInsets.bottom > 0);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _linkSub?.cancel();
    _nav.removeListener(_changed);
    _intro.dispose();
    _nav.dispose();
    super.dispose();
  }

  AppTab _shownTab = AppTab.web;

  // Ba màn chỉ tạo một lần: chuyển mục không dựng lại cả màn Web / Tủ phim ngay khung hình đầu của hiệu ứng.
  // (Mỗi màn tự nghe những gì nó cần.)
  late final List<Widget> _pages = [
    // Web tự vẽ nút điều hướng cùng thanh địa chỉ của nó.
    WebScreen(nav: _nav),
    MacroHubScreen(nav: _nav),
    MusicScreen(nav: _nav),
  ];

  ThemeData? _darkTheme;
  String? _darkFont;

  ThemeData _privateTheme() {
    final font = AppSettings.instance.fontFamily;
    if (_darkTheme == null || _darkFont != font) {
      _darkFont = font;
      _darkTheme = AppTheme.dark(font: font);
    }
    return _darkTheme!;
  }

  // Chỉ vẽ lại khung khi đổi mục; ẩn/hiện thanh khi lướt web đã có dock và
  // thanh địa chỉ tự lắng nghe, vẽ lại cả khung ở đây sẽ làm lướt web giật.
  void _changed() {
    if (!mounted || _nav.tab == _shownTab) return;
    _shownTab = _nav.tab;
    setState(() {});
  }

  DateTime? _lastBack;

  /// Thoát app. Đang nghe YouTube trực tiếp thì chỉ đưa xuống nền, điều khiển trên thanh thông báo.
  Future<void> _leave() async {
    if (await YtmPlayer.i.moveToBackground()) return;
    if (await NativeYt.i.moveToBackground()) return;
    await SystemNavigator.pop();
  }

  Future<void> _onBack() async {
    // Trình phát YouTube đang mở lớn: Back = thu nhỏ.
    if (YtPlayer.instance.onBack()) return;
    if (_nav.tab == AppTab.web &&
        (WebState.instance.backHandler?.call() ?? false)) {
      return;
    }
    // Mỗi mục tự lùi trong phạm vi của nó, không nhảy sang mục khác.
    if (_nav.tab == AppTab.macro && (_nav.macroBack?.call() ?? false)) return;
    if (_nav.tab == AppTab.music && await (MusicScreen.back?.call() ?? Future.value(false))) return;
    if (!mounted) return;
    // Hết bước để lùi: lùi hai lần liên tiếp mới thoát app, tránh thoát nhầm.
    final now = DateTime.now();
    if (_lastBack != null && now.difference(_lastBack!) < const Duration(seconds: 2)) {
      await _leave();
      return;
    }
    _lastBack = now;
    if (_nav.tab != AppTab.web) {
      showToast(context, 'Lùi thêm lần nữa để thoát');
      return;
    }
    await _leave();
  }

  @override
  Widget build(BuildContext context) {
    final tab = _nav.tab;
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _onBack();
      },
      child: AnimatedBuilder(
        animation: Listenable.merge([_nav, _nav.private]),
        // Tab riêng tư đang mở ở mục Web: cả giao diện chuyển sang tối.
        builder: (context, child) {
          final dark = _nav.private.value && _nav.tab == AppTab.web;
          // Cấu trúc luôn giữ nguyên để không dựng lại các trang web khi đổi chế độ.
          return Theme(
            data: dark ? _privateTheme() : Theme.of(context),
            child: ColoredBox(
                color: dark ? const Color(0xFF15111F) : Colors.transparent,
                child: child!),
          );
        },
        child: AnimatedBuilder(
          animation: _intro,
          builder: (context, child) {
            final done = _intro.isCompleted;
            final t = Curves.easeOutCubic.transform(_intro.value);
            final up = Curves.easeOutCubic
                .transform(((_intro.value - 0.2) / 0.8).clamp(0.0, 1.0).toDouble());
            final size = MediaQuery.sizeOf(context);
            final maxR = Offset(size.width, size.height).distance;
            return ColoredBox(
              color: Theme.of(context).scaffoldBackgroundColor,
              child: ClipPath(
                clipper: _DotReveal(
                    Offset(size.width / 2, size.height * 0.9), maxR * t),
                clipBehavior: done ? Clip.none : Clip.antiAlias,
                child: Transform.translate(
                  offset: Offset(0, done ? 0 : (1 - up) * 64),
                  child: child,
                ),
              ),
            );
          },
          child: Scaffold(
        resizeToAvoidBottomInset: false,
        body: Stack(
          // Bắt buộc phủ kín: lúc xem toàn màn hình, CatDock trả về một ô rỗng không định vị,
          // nếu để mặc định thì cả khung co về đúng ô đó (0x0) và màn hình chỉ còn nền trắng.
          fit: StackFit.expand,
          children: [
            Positioned.fill(
              child: SlideStack(
                index: tab.index,
                // Trang toàn thẻ / danh sách: hiện từng khối. Đang ở trang web: mờ dần như cũ.
                cascade: (i) => switch (AppTab.values[i]) {
                  AppTab.web => WebScreen.atStart?.call() ?? false,
                  AppTab.macro => _nav.hubTab != 2,
                  AppTab.music => MusicScreen.library?.call() ?? false,
                },
                light: (i) => AppTab.values[i] == AppTab.music,
                children: _pages,
              ),
            ),
            // Dock dùng chung cho cả ba mục; thanh phía trên dock do từng mục tự vẽ.
            CatDock(nav: _nav),
          ],
        ),
      ),
        ),
      ),
    );
  }
}

/// Hình tròn loang rộng từ một chấm nhỏ: chỉ phần trong hình tròn được hiện.
class _DotReveal extends CustomClipper<Path> {
  _DotReveal(this.center, this.radius);
  final Offset center;
  final double radius;

  @override
  Path getClip(Size size) =>
      Path()..addOval(Rect.fromCircle(center: center, radius: radius));

  @override
  bool shouldReclip(_DotReveal old) => old.radius != radius || old.center != center;
}
