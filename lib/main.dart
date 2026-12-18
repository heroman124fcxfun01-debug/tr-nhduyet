import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'core/theme/app_theme.dart';
import 'core/widgets/floating_nav.dart';
import 'features/macro/macro_hub_screen.dart';
import 'features/macro/macro_store.dart';
import 'features/music/music_screen.dart';
import 'features/web/web_screen.dart';
import 'features/web/web_state.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
  await WebState.instance.load();
  MacroStore.instance.load();
  runApp(const CubixApp());
}

class CubixApp extends StatelessWidget {
  const CubixApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Catweb',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.light(),
      darkTheme: AppTheme.dark(),
      themeMode: ThemeMode.system,
      // Cỡ chữ hệ thống quá lớn làm vỡ khung: giữ trong khoảng vừa màn hình.
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context).copyWith(
          textScaler: MediaQuery.of(context)
              .textScaler
              .clamp(minScaleFactor: 0.9, maxScaleFactor: 1.15),
        ),
        child: child!,
      ),
      home: const Shell(),
    );
  }
}

/// Khung chính: ba mục Web / Macro / Music, điều hướng bằng nút web nổi.
class Shell extends StatefulWidget {
  const Shell({super.key});

  @override
  State<Shell> createState() => _ShellState();
}

class _ShellState extends State<Shell> with WidgetsBindingObserver {
  final _nav = NavController();

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _nav.addListener(_changed);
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
    _nav.removeListener(_changed);
    _nav.dispose();
    super.dispose();
  }

  void _changed() {
    if (mounted) setState(() {});
  }

  void _onBack() {
    if (_nav.tab == AppTab.web &&
        (WebState.instance.backHandler?.call() ?? false)) {
      return;
    }
    if (_nav.tab != AppTab.web) {
      _nav.select(AppTab.web);
      return;
    }
    SystemNavigator.pop();
  }

  @override
  Widget build(BuildContext context) {
    final tab = _nav.tab;
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _onBack();
      },
      child: Scaffold(
        body: Stack(
          children: [
            Positioned.fill(
              child: IndexedStack(
                index: tab.index,
                children: [
                  // Web tự vẽ nút điều hướng cùng thanh địa chỉ của nó.
                  WebScreen(nav: _nav),
                  MacroHubScreen(nav: _nav),
                  const MusicScreen(),
                ],
              ),
            ),
            // Dock dẹt dùng chung cho cả ba mục; thanh phía trên dock do từng mục tự vẽ.
            CatDock(nav: _nav),
          ],
        ),
      ),
    );
  }
}
