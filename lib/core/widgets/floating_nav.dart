import 'dart:async';

import 'package:flutter/material.dart';

import 'glass.dart';
import 'neo_liquid_droplet.dart';

/// Ba mục của ứng dụng.
enum AppTab {
  web('Web', Icons.public_rounded),
  macro('Macro', Icons.movie_filter_rounded),
  music('Music', Icons.music_note_rounded);

  const AppTab(this.label, this.icon);
  final String label;
  final IconData icon;
}

/// Kích thước dock dẹt dưới cùng (dùng chung để đặt thanh nằm ngay phía trên).
const double kDockHeight = 44;
const double kDockGap = 8;
const double kDockBottom = 10;
const double kAddressHeight = 42;

/// Chiều cao từ đáy màn hình tới mép trên của thanh địa chỉ (dock + thanh).
double dockStackTop(double inset) =>
    inset + kDockBottom + kDockHeight + kDockGap + kAddressHeight;

/// Trạng thái dùng chung của dock và các thanh nổi.
class NavController extends ChangeNotifier {
  AppTab tab = AppTab.web;

  /// Thanh đang hiện không (lướt lên thì ẩn, lướt xuống thì hiện).
  bool visible = true;

  /// Bàn phím đang mở: dock nhường chỗ, thanh địa chỉ sát bàn phím.
  bool keyboard = false;

  /// Video trên trang đang toàn màn hình: ẩn hẳn.
  final ValueNotifier<bool> immersive = ValueNotifier(false);

  /// Trạng thái của tab web đang mở, để vẽ các nút của dock.
  final ValueNotifier<bool> canBack = ValueNotifier(false);
  final ValueNotifier<bool> canForward = ValueNotifier(false);
  final ValueNotifier<bool> bookmarked = ValueNotifier(false);

  /// Hành động do màn Web đăng ký.
  VoidCallback? onBack;
  VoidCallback? onForward;
  VoidCallback? onHome;
  VoidCallback? onBookmark;
  VoidCallback? onSearch;
  VoidCallback? onMenu;

  /// Thanh địa chỉ đang sổ ra (chỉ khi người dùng bấm nút tìm kiếm).
  bool addressOpen = false;

  void setAddressOpen(bool v) {
    if (addressOpen == v) return;
    addressOpen = v;
    notifyListeners();
  }

  void select(AppTab t) {
    tab = t;
    visible = true;
    notifyListeners();
  }

  void setVisible(bool v) {
    if (visible == v) return;
    visible = v;
    notifyListeners();
  }

  void setKeyboard(bool v) {
    if (keyboard == v) return;
    keyboard = v;
    notifyListeners();
  }

  @override
  void dispose() {
    immersive.dispose();
    canBack.dispose();
    canForward.dispose();
    bookmarked.dispose();
    super.dispose();
  }
}

/// Dock dài và dẹt dưới cùng: lùi, tiến, đánh dấu trang, trang chủ, rồi ba mục
/// Web / Macro / Music dồn về bên phải. Giọt nước trượt tới mục vừa chạm, kể cả
/// các nút chức năng (xong thì trượt về mục đang mở).
///
/// Phải đặt trực tiếp trong một [Stack].
class CatDock extends StatefulWidget {
  const CatDock({super.key, required this.nav});

  final NavController nav;

  @override
  State<CatDock> createState() => _CatDockState();
}

class _CatDockState extends State<CatDock> {
  static const double _pad = 4;
  static const double _iconW = 36;
  static const double _maxTabW = 64;

  int? _flash;
  Timer? _timer;

  NavController get nav => widget.nav;

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  void _pulse(int i) {
    _timer?.cancel();
    setState(() => _flash = i);
    _timer = Timer(const Duration(milliseconds: 620), () {
      if (mounted) setState(() => _flash = null);
    });
  }

  void _tapIcon(int i) {
    final onWeb = nav.tab == AppTab.web;
    switch (i) {
      case 0:
        if (!onWeb || !nav.canBack.value) return;
        _pulse(i);
        nav.onBack?.call();
      case 1:
        if (!onWeb || !nav.canForward.value) return;
        _pulse(i);
        nav.onForward?.call();
      case 2:
        if (!onWeb) return;
        _pulse(i);
        nav.onBookmark?.call();
      case 3:
        _pulse(i);
        if (!onWeb) nav.select(AppTab.web);
        nav.onHome?.call();
      case 4:
        _pulse(i);
        if (!onWeb) nav.select(AppTab.web);
        nav.onSearch?.call();
      case 8:
        _pulse(i);
        if (!onWeb) nav.select(AppTab.web);
        nav.onMenu?.call();
    }
  }

  @override
  Widget build(BuildContext context) {
    final inset = MediaQuery.paddingOf(context).bottom;
    return Positioned(
      left: 12,
      right: 12,
      bottom: inset + kDockBottom,
      child: AnimatedBuilder(
        animation: Listenable.merge(
            [nav, nav.immersive, nav.canBack, nav.canForward, nav.bookmarked]),
        builder: (context, _) {
          if (nav.immersive.value) return const SizedBox.shrink();
          // Mở bàn phím thì dock ẩn đi, nhường chỗ cho thanh địa chỉ/tìm kiếm.
          final show = nav.visible && !nav.keyboard;
          return IgnorePointer(
            ignoring: !show,
            child: AnimatedSlide(
              duration: const Duration(milliseconds: 260),
              curve: Curves.easeOutCubic,
              offset: show ? Offset.zero : const Offset(0, 1.8),
              child: AnimatedOpacity(
                duration: const Duration(milliseconds: 200),
                opacity: show ? 1 : 0,
                child: Align(
                  alignment: Alignment.centerRight,
                  child: RepaintBoundary(child: _dock(context)),
                ),
              ),
            ),
          );
        },
      ),
    );
  }

  Widget _dock(BuildContext context) {
    return LayoutBuilder(builder: (context, box) {
      final avail = box.maxWidth - _pad * 2;
      final tabW = ((avail - _iconW * 6) / 3).clamp(40.0, _maxTabW);
      final widths = <double>[
        for (var i = 0; i < 5; i++) _iconW,
        for (var i = 0; i < 3; i++) tabW,
        _iconW,
      ];
      final lefts = <double>[];
      var x = 0.0;
      for (final w in widths) {
        lefts.add(x);
        x += w;
      }
      final total = x;
      final cur = 5 + nav.tab.index;
      final drop = _flash ?? cur;
      final cs = Theme.of(context).colorScheme;
      final onWeb = nav.tab == AppTab.web;

      Color iconColor(bool enabled, {bool marked = false}) => marked
          ? const Color(0xFFE0A100)
          : cs.onSurface.withValues(alpha: enabled ? 1 : 0.35);

      Widget iconItem(int i, IconData icon, Color color) => Positioned(
            left: lefts[i],
            top: 0,
            bottom: 0,
            width: widths[i],
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: () => _tapIcon(i),
              child: Icon(icon, size: 20, color: color),
            ),
          );

      return GlassBox(
        height: kDockHeight,
        // Nền là trang web (WebView) thì làm mờ không có tác dụng mà rất tốn.
        blur: onWeb ? 0 : 22,
        padding: const EdgeInsets.symmetric(horizontal: _pad),
        child: SizedBox(
          width: total,
          height: kDockHeight - 2,
          child: Stack(
            children: [
              ElasticDroplet(
                left: lefts[drop],
                width: widths[drop],
                top: 3,
                bottom: 3,
              ),
              iconItem(0, Icons.arrow_back_rounded,
                  iconColor(onWeb && nav.canBack.value)),
              iconItem(1, Icons.arrow_forward_rounded,
                  iconColor(onWeb && nav.canForward.value)),
              iconItem(
                  2,
                  nav.bookmarked.value && onWeb
                      ? Icons.star_rounded
                      : Icons.star_border_rounded,
                  iconColor(onWeb, marked: nav.bookmarked.value && onWeb)),
              iconItem(3, Icons.home_rounded, iconColor(true)),
              iconItem(4, Icons.search_rounded, iconColor(true)),
              iconItem(8, Icons.more_vert_rounded, iconColor(onWeb)),
              for (final t in AppTab.values)
                Positioned(
                  left: lefts[5 + t.index],
                  top: 0,
                  bottom: 0,
                  width: widths[5 + t.index],
                  child: GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTap: () {
                      _timer?.cancel();
                      setState(() => _flash = null);
                      nav.select(t);
                    },
                    child: Center(
                      child: Text(
                        t.label,
                        maxLines: 1,
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight:
                              t == nav.tab ? FontWeight.w800 : FontWeight.w600,
                          color: cs.onSurface,
                        ),
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
      );
    });
  }
}

/// Chỗ đặt thanh phía trên dock (thanh địa chỉ web, thanh ba mục của Macro...).
/// Ẩn/hiện cùng dock. Phải đặt trực tiếp trong một [Stack].
class DockAddress extends StatelessWidget {
  const DockAddress(
      {super.key, required this.nav, required this.child, this.always = false});

  final NavController nav;
  final Widget child;

  /// Luôn hiện khi dock hiện (thanh của Macro), không cần bấm nút tìm kiếm.
  final bool always;

  @override
  Widget build(BuildContext context) {
    final inset = MediaQuery.paddingOf(context).bottom;
    return AnimatedBuilder(
      animation: Listenable.merge([nav, nav.immersive]),
      builder: (context, _) {
        if (nav.immersive.value) return const SizedBox.shrink();
        final show = nav.visible && (always || nav.addressOpen);
        // Có bàn phím: thanh sát đáy (ngay trên bàn phím), không chừa chỗ dock.
        // Khung không co theo bàn phím nên thanh tự nhích lên theo chiều cao
        // bàn phím, bám từng khung hình (không hiệu ứng) để không bị trễ.
        final kb = MediaQuery.viewInsetsOf(context).bottom;
        final bottom = nav.keyboard
            ? kb + 6.0
            : inset + kDockBottom + kDockHeight + kDockGap;
        return AnimatedPositioned(
          duration: nav.keyboard
              ? Duration.zero
              : const Duration(milliseconds: 220),
          curve: Curves.easeOutCubic,
          left: 12,
          right: 12,
          bottom: bottom,
          height: kAddressHeight,
          child: IgnorePointer(
            ignoring: !show,
            child: AnimatedSlide(
              duration: const Duration(milliseconds: 260),
              curve: Curves.easeOutCubic,
              offset: show ? Offset.zero : const Offset(0, 2.6),
              child: AnimatedOpacity(
                duration: const Duration(milliseconds: 200),
                opacity: show ? 1 : 0,
                child: RepaintBoundary(child: child),
              ),
            ),
          ),
        );
      },
    );
  }
}
