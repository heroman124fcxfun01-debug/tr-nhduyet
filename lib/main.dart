import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'core/theme/app_theme.dart';
import 'core/widgets/app_dock.dart';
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
      title: 'Cubix',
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

/// Khung chính: ba mục Web / Macro / Music và thanh dock dưới cùng.
class Shell extends StatefulWidget {
  const Shell({super.key});

  @override
  State<Shell> createState() => _ShellState();
}

class _ShellState extends State<Shell> {
  AppTab _tab = AppTab.web;

  /// Web đang xem toàn màn hình (video): ẩn dock.
  final ValueNotifier<bool> _immersive = ValueNotifier(false);

  @override
  void dispose() {
    _immersive.dispose();
    super.dispose();
  }

  void _onBack() {
    if (_tab == AppTab.web && (WebState.instance.backHandler?.call() ?? false)) {
      return;
    }
    if (_tab != AppTab.web) {
      setState(() => _tab = AppTab.web);
      return;
    }
    SystemNavigator.pop();
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _onBack();
      },
      child: ValueListenableBuilder<bool>(
        valueListenable: _immersive,
        builder: (context, immersive, _) => Scaffold(
          resizeToAvoidBottomInset: true,
          body: IndexedStack(
            index: _tab.index,
            children: [
              WebScreen(immersive: _immersive),
              const MacroHubScreen(),
              const MusicScreen(),
            ],
          ),
          // Ẩn dock khi toàn màn hình hoặc khi bàn phím đang mở.
          bottomNavigationBar: (immersive ||
                  MediaQuery.viewInsetsOf(context).bottom > 0)
              ? null
              : AppDock(
                  selected: _tab,
                  onSelect: (t) => setState(() => _tab = t),
                ),
        ),
      ),
    );
  }
}
