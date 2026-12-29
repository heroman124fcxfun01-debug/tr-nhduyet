import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:phosphor_flutter/phosphor_flutter.dart';

import '../app_settings.dart';
import '../theme/lux.dart';
import 'glass.dart';
import 'liquid_glass.dart';
import 'lux_widgets.dart';
import 'neo_controls.dart' show NeoPressEffect;

/// Ba mục của ứng dụng.
enum AppTab {
  web('Web', PhosphorIconsDuotone.globe),
  macro('Macro', PhosphorIconsDuotone.filmSlate),
  music('Music', PhosphorIconsDuotone.musicNotes);

  const AppTab(this.label, this.icon);
  final String label;
  final PhosphorDuotoneIconData icon;
}

/// Năm mục của dock chính, từ trái sang phải.
enum DockId {
  youtube(PhosphorIconsDuotone.youtubeLogo, 'YouTube'),
  music(PhosphorIconsDuotone.musicNotes, 'Nhạc'),
  web(PhosphorIconsDuotone.house, 'Duyệt web'),
  movie(PhosphorIconsDuotone.filmSlate, 'Tủ phim'),
  settings(PhosphorIconsDuotone.gearSix, 'Cài đặt');

  const DockId(this.icon, this.label);
  final PhosphorDuotoneIconData icon;
  final String label;
}

/// Kích thước dock dưới cùng (dùng chung để đặt thanh nằm ngay phía trên).
/// Cao 52 (hiện lên khoảng 60 do app phóng 1,15), ngang tầm thanh dưới của YouTube; giọt nước khoảng 92×44.
const double kDockHeight = 39.5;

/// Cỡ chuẩn của nút, nút tròn và ô tìm: cao bằng ô đang chọn trong dock.
const double kTopButton = kDockHeight - 9.5;
const double kDockGap = 8;
const double kDockBottom = 10;
/// Thanh nhỏ của mục (tủ phim: tìm kiếm, cài đặt, sắp xếp) nổi ngay phía trên dock chính.
const double kSubBarH = 39;
/// Thanh địa chỉ đã gộp vào dock nên không còn thanh riêng phía trên.
const double kAddressHeight = 0;
/// Ô địa chỉ dài nằm trên hàng nút khi đang lướt web.
const double kWebAddressH = 38;

/// Chiều cao từ đáy màn hình tới mép trên của thanh địa chỉ (dock + thanh).
double dockStackTop(double inset) =>
    inset + kDockBottom + kDockHeight + kDockGap + kAddressHeight;

final Map<bool, double> _insetSeen = {};

/// Khoảng chừa đáy của các thanh dock. Trang nhạc web ẩn/hiện thanh hệ thống làm khoảng này đổi qua
/// lại, nên giữ số đã thấy để dock không nhảy lên xuống khi chuyển mục.
double dockInset(BuildContext context) {
  final size = MediaQuery.sizeOf(context);
  final portrait = size.height >= size.width;
  final v = MediaQuery.viewPaddingOf(context).bottom;
  if (v > 0) _insetSeen[portrait] = v;
  return v > 0 ? v : (_insetSeen[portrait] ?? 0);
}

/// Trạng thái dùng chung của dock và các thanh nổi.
class NavController extends ChangeNotifier {
  NavController() {
    current = this;
  }

  /// Bộ điều khiển đang dùng của app (để menu biết có đang nằm trên trang web nặng không).
  static NavController? current;

  /// Phía sau là một WebView (tab Web, mục YouTube web, trình phát nhúng): hiệu ứng xổ ra làm giật nên bỏ.
  bool get overWebView => tab == AppTab.web || heavy.value || (tab == AppTab.music && (musicHeavy?.call() ?? false));

  /// Màn Music báo đang có WebView phía sau.
  bool Function()? musicHeavy;

  AppTab tab = AppTab.web;

  /// Mục con đang mở của Macro (0 tủ phim, 1 nguồn trang, 2 YouTube) do màn Macro báo về.
  int hubTab = 0;

  /// Màn Macro đăng ký để dock chọn được mục con.
  void Function(int)? hubSelect;

  /// Mở cài đặt chung (Shell đăng ký).
  VoidCallback? onSettings;

  /// Chiều chuyển trang: 1 = trang mới đi vào từ dưới lên, -1 = từ trên xuống.
  int slideDir = 1;

  /// Ở mục YouTube dock chính thu thành một nút: đang xổ ra hay không (tự thu lại sau vài giây).
  bool ytDockOpen = false;
  Timer? _ytT;

  void setYtDock(bool v) {
    _ytT?.cancel();
    _ytT = null;
    if (v) {
      _ytT = Timer(const Duration(seconds: 4), () => setYtDock(false));
    }
    if (ytDockOpen == v) return;
    ytDockOpen = v;
    notifyListeners();
  }

  DockId get dockId => switch (tab) {
        AppTab.web => DockId.web,
        AppTab.music => DockId.music,
        AppTab.macro => hubTab == 2 ? DockId.youtube : DockId.movie,
      };

  static int _idx(DockId d) => switch (d) {
        DockId.youtube => 0,
        DockId.music => 1,
        DockId.web => 2,
        DockId.movie => 3,
        DockId.settings => 4,
      };

  void setHubTab(int i) {
    if (hubTab == i) return;
    hubTab = i;
    notifyListeners();
  }

  /// Bấm một mục của dock chính: chuyển mục (trượt từ dưới lên nếu đi sang phải, từ trên xuống nếu sang trái)
  /// rồi xổ dock phụ của mục đó ngay chỗ dock chính.
  void goDock(DockId id) {
    if (id == DockId.settings) {
      onSettings?.call();
      return;
    }
    final from = dockId;
    final target = switch (id) {
      DockId.web => AppTab.web,
      DockId.music => AppTab.music,
      _ => AppTab.macro,
    };
    if (target != tab) slideDir = _idx(id) >= _idx(from) ? 1 : -1;
    tab = target;
    if (id == DockId.movie) hubSelect?.call(0);
    if (id == DockId.youtube) hubSelect?.call(2);
    visible = true;
    toolsOpen = false;
    pickerOpen = false;
    ytDockOpen = false;
    _ytT?.cancel();
    notifyListeners();
  }

  /// Trình phát YouTube đang mở lớn: dock và các nút nổi ẩn hẳn (thu nhỏ video thì hiện lại).
  static final ValueNotifier<bool> playerFull = ValueNotifier(false);

  /// Tab Web đang mở một trang (không phải trang chủ): dock chính thu thành một nút bên phải.
  bool webPage = false;

  void setWebPage(bool v) {
    if (webPage == v) return;
    webPage = v;
    ytDockOpen = false;
    _ytT?.cancel();
    notifyListeners();
  }

  /// Thanh đang hiện không (lướt lên thì ẩn, lướt xuống thì hiện).
  bool visible = true;

  /// Đang xem video YouTube / Shorts ở mục Macro: dock và thanh phụ ẩn hẳn để video
  /// và bảng cài đặt của YouTube không bị che.
  bool watching = false;

  void setWatching(bool v) {
    if (watching == v) return;
    watching = v;
    notifyListeners();
  }

  /// Bàn phím đang mở: dock nhường chỗ, thanh địa chỉ sát bàn phím.
  bool keyboard = false;

  /// Video trên trang đang toàn màn hình: ẩn hẳn.
  final ValueNotifier<bool> immersive = ValueNotifier(false);

  /// Tab Web đang mở là tab riêng tư: cả app chuyển giao diện tối.
  final ValueNotifier<bool> private = ValueNotifier(false);

  /// Phía sau dock là một WebView (YouTube): bỏ làm mờ nền kính cho đỡ giật.
  final ValueNotifier<bool> heavy = ValueNotifier(false);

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
  VoidCallback? onMacroMenu;

  /// Vuốt lùi / nút Back khi đang ở Macro: trả về true nếu đã hoàn tác được một bước trong mục.
  bool Function()? macroBack;
  VoidCallback? onTabs;
  VoidCallback? onTranslate;

  /// Phần giữa của dock do từng mục cung cấp (thanh địa chỉ web, thanh tủ phim của Macro).
  WidgetBuilder? webBar;
  WidgetBuilder? macroBar;

  /// Các nút của thanh YouTube / Nhạc (chỉ phần ruột). Khung kính do dock chung vẽ và đứng yên,
  /// đổi mục chỉ đổi nút bên trong nên không có hai thanh chồng lên nhau.
  Widget? Function()? ytBar;
  Widget? Function()? musicBar;

  /// Mục đăng ký báo khi phần giữa của dock cần vẽ lại.
  final ValueNotifier<int> barTick = ValueNotifier(0);
  final ValueNotifier<int> tabCount = ValueNotifier(1);
  void bump() => barTick.value++;

  /// Đang gõ vào thanh địa chỉ / tìm kiếm: dock lên đầu màn hình, gợi ý hiện bên dưới.
  bool typing = false;

  void setTyping(bool v) {
    if (typing == v) return;
    typing = v;
    if (v) {
      toolsOpen = false;
      pickerOpen = false;
    }
    notifyListeners();
  }

  /// Thanh công cụ web đang bung ra phía trên dock.
  bool toolsOpen = false;

  /// Bảng chọn mục (Web / Macro / Music) đang mở.
  bool pickerOpen = false;

  void setTools(bool v) {
    if (toolsOpen == v) return;
    toolsOpen = v;
    if (v) pickerOpen = false;
    notifyListeners();
  }

  void setPicker(bool v) {
    if (pickerOpen == v) return;
    pickerOpen = v;
    if (v) toolsOpen = false;
    notifyListeners();
  }

  /// Thanh địa chỉ đang sổ ra (chỉ khi người dùng bấm nút tìm kiếm).
  bool addressOpen = false;

  void setAddressOpen(bool v) {
    if (addressOpen == v) return;
    addressOpen = v;
    notifyListeners();
  }

  void select(AppTab t) {
    if (t != tab) {
      slideDir = _idx(switch (t) {
                AppTab.web => DockId.web,
                AppTab.music => DockId.music,
                AppTab.macro => DockId.movie,
              }) >=
              _idx(dockId)
          ? 1
          : -1;
    }
    tab = t;
    visible = true;
    toolsOpen = false;
    pickerOpen = false;
    notifyListeners();
  }

  void setVisible(bool v) {
    if (visible == v) return;
    visible = v;
    if (!v) {
      ytDockOpen = false;
      _ytT?.cancel();
    }
    notifyListeners();
  }

  void setKeyboard(bool v) {
    if (keyboard == v) return;
    keyboard = v;
    // Bàn phím đóng (bấm Back, vuốt xuống...) thì thanh tìm kiếm về lại đáy.
    if (!v && typing) {
      typing = false;
      FocusManager.instance.primaryFocus?.unfocus();
    }
    notifyListeners();
  }

  @override
  void dispose() {
    _ytT?.cancel();
    immersive.dispose();
    canBack.dispose();
    canForward.dispose();
    bookmarked.dispose();
    barTick.dispose();
    tabCount.dispose();
    super.dispose();
  }
}

/// Dock dưới cùng, một thanh duy nhất: [mục đang mở ▴] [phần giữa của mục] [nút phụ] [⋮].
/// - Web: thanh địa chỉ nằm trong dock, mũi tên bung thanh công cụ (lùi, tiến, đánh dấu, nhà, tab, tab mới, tải xuống).
/// - Macro: tủ phim / nguồn trang / YouTube, tìm kiếm, sắp xếp.
/// - Bấm tên mục để xổ bảng chọn Web / Macro / Music.
///
/// Phải đặt trực tiếp trong một [Stack].
/// Viên thuốc nổi trên nền dock: nền đặc hơn một chút, viền sáng mảnh và bóng đổ xuống dưới,
/// để nhìn rõ là nằm cao hơn mặt nền chứ không dính liền với nó.
Decoration raisedPill(ColorScheme cs, {Color? tint, double radius = 99}) {
  // Kiểu nút trắng viền vàng có đế; [tint] phủ nhẹ màu (tab riêng tư).
  final dark = cs.brightness == Brightness.dark;
  return LuxDecoration(
    dark: dark,
    radius: radius,
    fill: tint == null
        ? null
        : Color.alphaBlend(
            tint.withValues(alpha: 0.22), dark ? const Color(0xFF3B3942) : const Color(0xFFF3F2F0)),
  );
}

class CatDock extends StatefulWidget {
  const CatDock({super.key, required this.nav});

  final NavController nav;

  @override
  State<CatDock> createState() => _CatDockState();
}

class _CatDockState extends State<CatDock> {
  NavController get nav => widget.nav;

  @override
  Widget build(BuildContext context) {
    final inset = dockInset(context);
    return AnimatedBuilder(
      animation: Listenable.merge([
        nav,
        nav.immersive,
        NavController.playerFull,
        nav.heavy,
        nav.canBack,
        nav.canForward,
        nav.bookmarked,
        nav.barTick,
        nav.tabCount,
        AppSettings.instance,
      ]),
      builder: (context, _) {
        if (nav.immersive.value || NavController.playerFull.value) {
          return const SizedBox.shrink();
        }
        // Có bàn phím thì dock nhích lên sát bàn phím (để gõ địa chỉ / tìm kiếm).
        // Gõ chữ: thanh lên đầu màn hình. Bàn phím mở vì ô nhập của trang thì dock tạm ẩn.
        // Dock đứng yên ở đáy; tìm kiếm mở thanh nổi riêng ở đầu màn hình.
        final show = nav.visible &&
            !nav.keyboard &&
            !(nav.watching && nav.tab == AppTab.macro);
        return Positioned.fill(
          child: Padding(
            padding: EdgeInsets.fromLTRB(12, 0, 12, inset + kDockBottom),
            // Lên đầu / về đáy trượt mượt, không nhảy cóc.
            child: AnimatedAlign(
              duration: const Duration(milliseconds: 280),
              curve: Curves.easeOutCubic,
              alignment: Alignment.bottomCenter,
              child: IgnorePointer(
            ignoring: !show,
            // Cùng thời lượng và đường cong với thanh trên của YouTube để hai thanh ẩn/hiện cùng nhịp.
            child: AnimatedSlide(
              duration: const Duration(milliseconds: 300),
              curve: Curves.easeInOutCubic,
              offset: show ? Offset.zero : const Offset(0, 1.8),
              child: AnimatedOpacity(
                duration: const Duration(milliseconds: 300),
                curve: Curves.easeInOutCubic,
                opacity: show ? 1 : 0,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    _pop(
                      open: _hasSubBar,
                      alignment: Alignment.bottomCenter,
                      child: _subBar(context),
                    ),
                    _bottom(context),
                  ],
                ),
              ),
            ),
          ),
            ),
          ),
        );
      },
    );
  }

  /// Độ mờ nền của kính trong dock. Phía sau là WebView mà người dùng tắt tuỳ chọn thì không mờ (nhẹ máy hơn).
  double get _glassBlur =>
      (nav.overWebView && !AppSettings.instance.glassWebBlur) ? 0.0 : 12.0;

  /// Bung ra / thu vào có hiệu ứng, chiếm chỗ phía trên dock khi mở.
  Widget _pop({required bool open, required Alignment alignment, required Widget child}) {
    return AnimatedSize(
      duration: const Duration(milliseconds: 220),
      curve: Curves.easeOutCubic,
      alignment: Alignment.bottomCenter,
      child: AnimatedSwitcher(
        duration: const Duration(milliseconds: 220),
        switchInCurve: Curves.easeOutCubic,
        switchOutCurve: Curves.easeInCubic,
        transitionBuilder: (c, a) => FadeTransition(
          opacity: a,
          child: ScaleTransition(
            scale: Tween<double>(begin: 0.86, end: 1).animate(a),
            alignment: alignment,
            child: c,
          ),
        ),
        child: open
            ? Padding(
                key: const ValueKey('open'),
                padding: const EdgeInsets.only(bottom: 8),
                child: child,
              )
            : const SizedBox.shrink(key: ValueKey('shut')),
      ),
    );
  }

  // Trang chủ web và tủ phim không còn thanh phụ: nút đã nằm ngay trên trang.
  bool get _hasSubBar =>
      (nav.tab == AppTab.macro && nav.hubTab != 2 && nav.macroBar != null);

  /// Thanh nhỏ phía trên dock chính: web (thanh địa chỉ, công cụ) hoặc tủ phim (tìm kiếm, cài đặt, sắp xếp).
  Widget _subBar(BuildContext context) {
    if (nav.tab == AppTab.web) return _webRow(context);
    return Center(
      child: IntrinsicWidth(
        child: GlassBox(
          height: kSubBarH,
          liquid: true,
          blur: _glassBlur,
          base: true,
          padding: const EdgeInsets.symmetric(horizontal: 8),
          child: nav.macroBar?.call(context) ?? const SizedBox.shrink(),
        ),
      ),
    );
  }

  /// Hàng nút của web, cao bằng dock chính.
  Widget _webTools(BuildContext context) => GlassBox(
        height: kDockHeight,
        liquid: true,
        blur: _glassBlur,
        base: true,
        padding: const EdgeInsets.symmetric(horizontal: 4),
        child: Row(children: [for (final w in _toolItems(context)) Expanded(child: w)]),
      );

  /// Trang chủ web: nút tìm kiếm tròn rồi hàng nút.
  Widget _webRow(BuildContext context) {
    return Row(
      children: [
        GlassBox(
          width: kDockHeight,
          height: kDockHeight,
          liquid: true,
          blur: _glassBlur,
          base: true,
          padding: EdgeInsets.zero,
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: nav.onSearch,
            child: const SizedBox.expand(
                child: Center(child: PhosphorIcon(PhosphorIconsDuotone.magnifyingGlass, size: 19))),
          ),
        ),
        const SizedBox(width: kDockGap),
        Expanded(child: _webTools(context)),
      ],
    );
  }

  /// Đang lướt web: ô địa chỉ dài trải hết bề ngang, dưới là hàng nút cạnh nút ngôi nhà.
  Widget _webPanel(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        GlassBox(
          height: kWebAddressH,
          liquid: true,
          blur: _glassBlur,
          base: true,
          padding: const EdgeInsets.symmetric(horizontal: 6),
          child: nav.webBar?.call(context) ?? const SizedBox.shrink(),
        ),
        const SizedBox(height: kDockGap),
        Padding(
          padding: const EdgeInsets.only(right: kDockHeight + kDockGap),
          child: _webTools(context),
        ),
      ],
    );
  }

  /// Phần dưới cùng. Web / Tủ phim: chỉ có dock chính. YouTube / Nhạc: thanh riêng của mục nằm đúng
  /// chỗ dock, dock chính thu thành một nút; bấm nút thì thanh riêng nhích lên và dock chính hiện ra
  /// bên dưới. Hai thanh giữ nguyên bề rộng, chỉ dịch và mờ nên không phải vẽ lại mỗi khung hình.
  Widget _bottom(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final music = nav.dockId == DockId.music;
    final web = nav.dockId == DockId.web && nav.webPage;
    final mini = web || music || nav.dockId == DockId.youtube;
    final open = mini && nav.ytDockOpen;
    final side = mini ? kDockHeight + kDockGap : 0.0;
    final main = RepaintBoundary(child: _mainBar(cs));
    final own = !mini || web ? null : (music ? nav.musicBar : nav.ytBar)?.call();
    // Web có thêm ô địa chỉ phía trên hàng nút.
    final extra = web ? kWebAddressH + kDockGap : 0.0;
    final bar = web
        ? RepaintBoundary(child: _webPanel(context))
        : own == null
            ? null
            : RepaintBoundary(
                child: GlassBox(
                  height: kDockHeight,
                  liquid: true,
                  blur: _glassBlur,
                  base: true,
                  padding: const EdgeInsets.symmetric(horizontal: 4),
                  child: AnimatedSwitcher(
                    duration: const Duration(milliseconds: 180),
                    child: KeyedSubtree(key: ValueKey(music), child: own),
                  ),
                ),
              );
    return TweenAnimationBuilder<double>(
      // 1 = đang thấy dock chính.
      tween: Tween<double>(end: !mini || open ? 1 : 0),
      duration: const Duration(milliseconds: 240),
      curve: Curves.easeOutCubic,
      builder: (context, t, _) {
        final raised = mini && (open || t > 0.001);
        return SizedBox(
          height: (raised ? kDockHeight * 2 + kDockGap : kDockHeight) + extra,
          child: Stack(
            clipBehavior: Clip.none,
            children: [
              if (!mini || t > 0.001)
                Positioned(
                  key: const ValueKey('main'),
                  left: 0,
                  right: side,
                  bottom: 0,
                  height: kDockHeight,
                  child: IgnorePointer(
                    ignoring: mini && !open,
                    child: Opacity(
                      opacity: t.clamp(0.0, 1.0),
                      child: Transform.scale(
                        scale: 0.92 + 0.08 * t,
                        alignment: Alignment.centerRight,
                        child: main,
                      ),
                    ),
                  ),
                ),
              Positioned(
                key: const ValueKey('own'),
                left: 0,
                right: web ? 0 : kDockHeight + kDockGap,
                bottom: 0,
                height: kDockHeight + extra,
                // Transform phải nằm ngoài cùng để thanh đã nhích lên vẫn bấm được.
                child: Transform.translate(
                  offset: Offset(0, -(kDockHeight + kDockGap) * t),
                  child: AnimatedSwitcher(
                    duration: const Duration(milliseconds: 180),
                    child: bar ?? const SizedBox.shrink(),
                  ),
                ),
              ),
              if (mini)
                Positioned(
                  key: const ValueKey('button'),
                  right: 0,
                  bottom: 0,
                  // Cùng mặt kính, viền và cỡ với thanh dock (không dùng nút tròn đen vì nút đó bị ép nhỏ).
                  child: NeoPressEffect(
                    onTap: () => nav.setYtDock(!nav.ytDockOpen),
                    child: GlassBox(
                      width: kDockHeight,
                      height: kDockHeight,
                      liquid: true,
                      blur: _glassBlur,
                      base: true,
                      padding: EdgeInsets.zero,
                      child: PhosphorIcon(
                          web
                              ? PhosphorIconsDuotone.house
                              : music
                                  ? PhosphorIconsDuotone.musicNotes
                                  : PhosphorIconsDuotone.youtubeLogo,
                          size: 20,
                          color: Lux.icon(cs.brightness == Brightness.dark)),
                    ),
                  ),
                ),
            ],
          ),
        );
      },
    );
  }

  Widget _mainBar(ColorScheme cs) {
    final ids = DockId.values;
    final sel = nav.dockId == DockId.settings ? -1 : ids.indexOf(nav.dockId);
    return GlassBox(
      key: const ValueKey('dock-main'),
      height: kDockHeight,
      liquid: true,
      blur: _glassBlur,
      base: true,
      padding: const EdgeInsets.symmetric(horizontal: 4),
      child: _ElasticDock(
        index: sel,
        dark: cs.brightness == Brightness.dark,
        onSelect: (i) => _tapDock(ids[i]),
        children: [for (final d in ids) _dockItem(cs, d)],
      ),
    );
  }

  /// Bấm hoặc kéo viên kính tới một mục của dock.
  void _tapDock(DockId d) {
    if (d == DockId.web && nav.dockId == d) {
      // Đang lướt web: bấm lại ngôi nhà thì về trang chủ gốc.
      nav.onHome?.call();
    } else if ((d == DockId.youtube || d == DockId.music) && nav.dockId == d) {
      nav.setYtDock(false);
    } else {
      nav.goDock(d);
      if (d == DockId.youtube) nav.setYtDock(false);
    }
  }

  Widget _dockItem(ColorScheme cs, DockId d) {
    final on = d != DockId.settings && nav.dockId == d;
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: () => _tapDock(d),
      child: Center(
        // Biểu tượng của mục đang chọn phóng nhẹ khi viên kính trượt tới (không nảy).
        child: AnimatedScale(
          scale: on ? 1.12 : 1.0,
          duration: const Duration(milliseconds: 320),
          curve: Curves.easeOutCubic,
          child: PhosphorIcon(d.icon, size: 17, color: Lux.icon(cs.brightness == Brightness.dark)),
        ),
      ),
    );
  }

  Widget _btn(Widget icon, VoidCallback onTap) => GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: SizedBox(width: 32, height: kDockHeight, child: Center(child: icon)),
      );

  Widget _picker(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Align(
      alignment: Alignment.centerRight,
      child: GlassBox(
        radius: 20,
        liquid: true,
        blur: _glassBlur,
        width: 150,
        padding: const EdgeInsets.symmetric(vertical: 6),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            for (final t in AppTab.values)
              GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: () => nav.select(t),
                child: Container(
                  height: 40,
                  padding: const EdgeInsets.symmetric(horizontal: 14),
                  child: Row(
                    children: [
                      PhosphorIcon(t.icon,
                          size: 19,
                          color: t == nav.tab ? cs.primary : cs.onSurface),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text(t.label,
                            style: TextStyle(
                                fontSize: 13.5,
                                fontWeight:
                                    t == nav.tab ? FontWeight.w800 : FontWeight.w600,
                                color: cs.onSurface)),
                      ),
                      if (t == nav.tab)
                        PhosphorIcon(PhosphorIconsDuotone.check, size: 17, color: cs.primary),
                    ],
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }

  /// Thanh công cụ web: lùi, tiến, đánh dấu, trang chủ, các tab, tab mới, tải xuống.
  List<Widget> _toolItems(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    Color c(bool on) => cs.onSurface.withValues(alpha: on ? 1 : 0.35);
    Widget item(Widget icon, VoidCallback? onTap) => GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: onTap,
          child: SizedBox(height: kDockHeight, child: Center(child: icon)),
        );
    final marked = nav.bookmarked.value;
    return [
            item(PhosphorIcon(PhosphorIconsDuotone.arrowLeft, size: 18, color: c(nav.canBack.value)),
                nav.canBack.value ? nav.onBack : null),
            item(PhosphorIcon(PhosphorIconsDuotone.arrowRight, size: 18, color: c(nav.canForward.value)),
                nav.canForward.value ? nav.onForward : null),
            item(
                PhosphorIcon(PhosphorIconsDuotone.star,
                    size: 18,
                    color: marked ? Lux.thread : cs.onSurface,
                    duotoneSecondaryOpacity: marked ? 1 : 0.2),
                nav.onBookmark),
            item(PhosphorIcon(PhosphorIconsDuotone.house, size: 18, color: cs.onSurface), nav.onHome),
            item(
                Container(
                  width: 19,
                  height: 19,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(6),
                    border: Border.all(color: cs.onSurface, width: 1.4),
                  ),
                  child: Text('${nav.tabCount.value}',
                      style: TextStyle(
                          fontSize: 10, fontWeight: FontWeight.w900, color: cs.onSurface)),
                ),
                nav.onTabs),
            item(PhosphorIcon(PhosphorIconsDuotone.translate, size: 18, color: cs.onSurface), nav.onTranslate),
            // Menu đầy đủ của trình duyệt: tab mới, tải xuống, tìm trong trang, chia sẻ, chế độ đọc...
            item(PhosphorIcon(PhosphorIconsDuotone.dotsThreeCircle, size: 19, color: cs.onSurface), nav.onMenu),
    ];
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
    final inset = dockInset(context);
    return AnimatedBuilder(
      animation: Listenable.merge([nav, nav.immersive, NavController.playerFull]),
      builder: (context, _) {
        if (nav.immersive.value || NavController.playerFull.value) {
          return const SizedBox.shrink();
        }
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


/// Hàng mục của dock với viên kính "giọt nước" soi phóng to biểu tượng nằm dưới nó.
///
/// Viên kính có một lò xo ở tâm; khi chạy nó giãn dài theo vận tốc (mép sau chậm hơn mép trước)
/// rồi co lại và nảy nhẹ khi tới nơi, như một giọt thạch. Nhấn giữ lên viên kính thì nó phồng lên,
/// kéo ngang thì viên kính bám theo ngón tay, thả ra thì dính vào mục gần nhất.
/// Ô đang có giọt nước nở rộng ra (giọt nước bè), các ô khác dồn lại theo đúng nhịp lò xo.
class _ElasticDock extends StatefulWidget {
  const _ElasticDock({
    required this.index,
    required this.onSelect,
    required this.dark,
    required this.children,
  });

  /// Mục đang chọn; -1 = không có (viên kính thu nhỏ lại rồi ẩn).
  final int index;

  /// Người dùng kéo viên kính thả lên mục thứ i.
  final ValueChanged<int> onSelect;
  final bool dark;
  final List<Widget> children;

  @override
  State<_ElasticDock> createState() => _ElasticDockState();
}

class _ElasticDockState extends State<_ElasticDock>
    with SingleTickerProviderStateMixin {
  // Lò xo của tâm viên kính (khối lượng 1): nảy khoảng 9% quãng đường rồi yên trong ~0,35 giây.
  static const double _k = 420;
  static const double _c = 25;
  // Mỗi px/giây vận tốc làm viên kính giãn thêm chừng này px.
  static const double _stretch = 0.04;
  static const double _h0 = kDockHeight - 8;

  late final Ticker _ticker;
  final ValueNotifier<int> _frame = ValueNotifier<int>(0);
  Duration _last = Duration.zero;

  double _w = 0;
  double _x = 0; // tâm viên kính
  double _v = 0; // vận tốc (px/giây)
  double _tx = 0; // tâm đích
  double _pr = 0; // độ phồng khi nhấn (0..1)
  double _prT = 0;
  double _sc = 1; // độ hiện (0 ẩn .. 1 hiện)
  double _scT = 1;
  bool _grab = false; // ngón tay đang đặt lên viên kính
  bool _dragging = false;
  double _grabDx = 0;

  int get _n => widget.children.length;
  // Ô đang chọn rộng hơn để chứa giọt nước bè; các ô còn lại chia đều phần còn lại.
  double get _sw => math.min(80.0, _w * 0.27);
  double get _nw => (_w - _sw) / (_n - 1);
  double get _bw0 => _sw;

  /// Tâm giọt nước khi đứng ở mục [i].
  double _centre(int i) => i * _nw + _sw / 2;

  int _nearest(double x) => ((x - _sw / 2) / _nw).round().clamp(0, _n - 1);

  /// Bề rộng ô [j] lúc này: ô càng gần giọt nước càng nở.
  double _slot(int j) {
    final p = ((_x - _sw / 2) / _nw).clamp(0.0, (_n - 1).toDouble());
    final spread = _nw + (_sw - _nw) * math.max(0.0, 1 - (j - p).abs());
    final even = _w / _n;
    return even + (spread - even) * _sc.clamp(0.0, 1.0);
  }

  /// Ô đang nằm dưới hoành độ [x].
  int _slotAt(double x) {
    var right = 0.0;
    for (var j = 0; j < _n; j++) {
      right += _slot(j);
      if (x < right) return j;
    }
    return _n - 1;
  }

  void _wake() {
    if (!mounted) return;
    if (!_ticker.isActive) {
      _last = Duration.zero;
      _ticker.start();
    }
  }

  void _tick(Duration now) {
    var dt = (now - _last).inMicroseconds / 1e6;
    _last = now;
    if (dt <= 0) return;
    if (dt > 0.05) dt = 0.05;
    var rem = dt;
    const step = 1 / 240;
    while (rem > 1e-6) {
      final h = rem > step ? step : rem;
      rem -= h;
      _v += (-_k * (_x - _tx) - _c * _v) * h;
      _x += _v * h;
    }
    _pr += (_prT - _pr) * (1 - math.exp(-dt * 16));
    _sc += (_scT - _sc) * (1 - math.exp(-dt * 14));
    _frame.value++;
    if ((_x - _tx).abs() < 0.04 &&
        _v.abs() < 0.6 &&
        (_pr - _prT).abs() < 0.004 &&
        (_sc - _scT).abs() < 0.004) {
      _x = _tx;
      _v = 0;
      _pr = _prT;
      _sc = _scT;
      _frame.value++;
      _ticker.stop();
    }
  }

  @override
  void initState() {
    super.initState();
    _ticker = createTicker(_tick);
    _sc = _scT = widget.index >= 0 ? 1 : 0;
  }

  @override
  void didUpdateWidget(_ElasticDock old) {
    super.didUpdateWidget(old);
    if (old.index != widget.index) {
      final want = widget.index;
      _scT = want >= 0 ? 1 : 0;
      if (want >= 0 && _w > 0 && !_dragging) {
        if (old.index < 0 && _sc < 0.05) {
          _x = _centre(want);
          _v = 0;
        }
        _tx = _centre(want);
      }
      _wake();
    }
  }

  @override
  void dispose() {
    _ticker.dispose();
    _frame.dispose();
    super.dispose();
  }

  // ---- Chạm và kéo ----

  void _down(PointerDownEvent e) {
    final lx = e.localPosition.dx;
    if (_sc > 0.5 && (lx - _x).abs() <= _bw0 / 2 + 6) {
      _grab = true;
      _grabDx = lx - _x;
      _prT = 1;
      _wake();
    } else {
      _grab = false;
    }
  }

  void _release() {
    _prT = 0;
    if (!_dragging) _grab = false;
    _wake();
  }

  void _dragStart(DragStartDetails d) {
    if (_grab) _dragging = true;
  }

  void _dragUpdate(DragUpdateDetails d) {
    if (!_dragging || _w <= 0) return;
    final lo = _centre(0), hi = _centre(_n - 1);
    // Kéo quá hai đầu thì chỉ nhích thêm một chút (như cao su).
    _tx = (d.localPosition.dx - _grabDx).clamp(lo - 10, hi + 10).toDouble();
    _wake();
  }

  void _dragEnd(DragEndDetails d) {
    if (!_dragging) return;
    _dragging = false;
    _grab = false;
    _prT = 0;
    // Chọn mục gần viên kính nhất theo chỗ ngón tay thả (không đoán theo đà để khỏi nhảy quá một ô).
    final i = _nearest(_tx);
    _tx = _centre(i);
    if (i != widget.index) widget.onSelect(i);
    _wake();
    // Mục được chọn có thể không đổi (ví dụ thả lên Cài đặt): sau khung hình tới thì về đúng mục đang chọn.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || _dragging || widget.index < 0) return;
      final want = _centre(widget.index);
      if ((_tx - want).abs() > 0.5) {
        _tx = want;
        _wake();
      }
    });
  }

  void _dragCancel() {
    _dragging = false;
    _grab = false;
    _prT = 0;
    if (widget.index >= 0 && _w > 0) _tx = _centre(widget.index);
    _wake();
  }

  Widget _lens() {
    if (_w <= 0 || _sc <= 0.01) return const SizedBox.shrink();
    final bw0 = _bw0;
    final press = _pr;
    // Giãn theo vận tốc: mép đi trước giữ nguyên, mép đi sau bị kéo lê theo.
    final ext = (_v * _stretch).clamp(-bw0 * 1.5, bw0 * 1.5).toDouble();
    final base = bw0 * (1 + 0.10 * press);
    final l = _x - base / 2 - math.max(0.0, ext);
    final r = _x + base / 2 - math.min(0.0, ext);
    // Giãn ra thì mỏng đi (thể tích gần như giữ nguyên), nhưng không bao giờ hẹp hơn cao.
    final squash = math.sqrt(base / (r - l)).clamp(0.74, 1.0).toDouble();
    final w = (r - l) * _sc;
    final h = _h0 * (1 + 0.10 * press) * squash * _sc;
    if (w < 2 || h < 2) return const SizedBox.shrink();
    // 0 = đứng yên, 1 = đang chạy hoặc đang bị nhấn: chỉ khi đó mới phóng to phần nằm dưới.
    final motion = math
        .max(press, math.max(_v.abs() / 260, (_x - _tx).abs() / 22))
        .clamp(0.0, 1.0)
        .toDouble();
    return Positioned(
      left: (l + r) / 2 - w / 2,
      top: (kDockHeight - h) / 2,
      width: w,
      height: h,
      child: IgnorePointer(
        child: RepaintBoundary(
          child: LiquidLens(
            size: Size(w, h),
            dark: widget.dark,
            rim: true,
            press: press,
            magnify: 1 + (0.16 + 0.12 * press) * motion,
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(builder: (context, box) {
      final w = box.maxWidth;
      if (w != _w) {
        _w = w;
        if (widget.index >= 0) {
          _x = _tx = _centre(widget.index);
          _v = 0;
        }
      }
      return SizedBox(
        height: kDockHeight,
        child: Listener(
          behavior: HitTestBehavior.translucent,
          onPointerDown: _down,
          onPointerUp: (_) => _release(),
          onPointerCancel: (_) => _release(),
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            // Ô đang chọn rộng hơn biểu tượng: chạm vào phần thừa vẫn tính cho ô đó.
            onTapUp: (d) => widget.onSelect(_slotAt(d.localPosition.dx)),
            onHorizontalDragStart: _dragStart,
            onHorizontalDragUpdate: _dragUpdate,
            onHorizontalDragEnd: _dragEnd,
            onHorizontalDragCancel: _dragCancel,
            child: Stack(
              clipBehavior: Clip.none,
              children: [
                // Flow chỉ dịch các biểu tượng theo ô (mỗi biểu tượng là một lớp riêng, không vẽ lại).
                Flow(
                  delegate: _SlotFlow(this, _nw),
                  clipBehavior: Clip.none,
                  children: widget.children,
                ),
                // Viên kính nằm trên các biểu tượng để soi phóng to chúng; chạm xuyên qua nó.
                AnimatedBuilder(
                  animation: _frame,
                  builder: (context, _) => _lens(),
                ),
              ],
            ),
          ),
        ),
      );
    });
  }
}

/// Đặt từng biểu tượng vào giữa ô của nó; bề rộng ô đổi theo vị trí giọt nước.
class _SlotFlow extends FlowDelegate {
  _SlotFlow(this.dock, this.childWidth) : super(repaint: dock._frame);

  final _ElasticDockState dock;
  final double childWidth;

  @override
  Size getSize(BoxConstraints constraints) => Size(constraints.maxWidth, kDockHeight);

  @override
  BoxConstraints getConstraintsForChild(int i, BoxConstraints constraints) =>
      BoxConstraints.tightFor(width: childWidth, height: kDockHeight);

  @override
  void paintChildren(FlowPaintingContext context) {
    var left = 0.0;
    for (var j = 0; j < context.childCount; j++) {
      final w = dock._slot(j);
      context.paintChild(j, transform: Matrix4.translationValues(left + (w - childWidth) / 2, 0, 0));
      left += w;
    }
  }

  @override
  bool shouldRelayout(_SlotFlow old) => old.childWidth != childWidth;

  @override
  bool shouldRepaint(_SlotFlow old) => true;
}
