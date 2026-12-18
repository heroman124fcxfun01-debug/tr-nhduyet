import 'package:flutter/material.dart';

import 'glass.dart';

/// Ba mục của ứng dụng.
enum AppTab {
  web('Web', Icons.public_rounded),
  macro('Macro', Icons.movie_filter_rounded),
  music('Music', Icons.music_note_rounded);

  const AppTab(this.label, this.icon);
  final String label;
  final IconData icon;
}

/// Trạng thái dùng chung của thanh điều hướng nổi.
class NavController extends ChangeNotifier {
  AppTab tab = AppTab.web;

  /// Đang xổ ba mục ra.
  bool expanded = false;

  /// Thanh có đang hiện không (trang web cuộn/đang xem thì ẩn).
  bool visible = true;

  /// Video trên trang đang toàn màn hình: ẩn hẳn.
  final ValueNotifier<bool> immersive = ValueNotifier(false);

  void select(AppTab t) {
    tab = t;
    expanded = false;
    visible = true;
    notifyListeners();
  }

  void toggleExpanded() {
    expanded = !expanded;
    if (expanded) visible = true;
    notifyListeners();
  }

  void collapse() {
    if (!expanded) return;
    expanded = false;
    notifyListeners();
  }

  void setVisible(bool v) {
    if (visible == v && (v || !expanded)) return;
    visible = v;
    if (!v) expanded = false;
    notifyListeners();
  }

  @override
  void dispose() {
    immersive.dispose();
    super.dispose();
  }
}

/// Nút web nhỏ ở đáy màn hình. Chạm vào thì xoay một vòng và xổ ba mục
/// (Web, Macro, Music) nằm ngang. [address] là thanh địa chỉ: bình thường nằm
/// cạnh nút, lúc xổ ra thì nhảy lên ngay phía trên.
///
/// Phải đặt trực tiếp trong một [Stack] (tự trả về Positioned.fill).
class FloatingNav extends StatelessWidget {
  const FloatingNav({super.key, required this.nav, this.address});

  final NavController nav;
  final Widget? address;

  static const double _icon = 38;
  static const double _gap = 8;
  static const double _side = 12;
  static const double _item = 34;
  static const double _itemW = 76;
  static const double _addrH = 42;

  @override
  Widget build(BuildContext context) {
    final bottomInset = MediaQuery.paddingOf(context).bottom;
    return Positioned.fill(
      child: AnimatedBuilder(
        animation: Listenable.merge([nav, nav.immersive]),
        builder: (context, _) {
          if (nav.immersive.value) return const SizedBox.shrink();
          final show = nav.visible || nav.expanded;
          final expanded = nav.expanded;
          final hasAddr = address != null;
          final boxH = hasAddr ? _addrH + 8 + _icon : _icon;
          return Stack(
            children: [
              if (expanded)
                Positioned.fill(
                  child: GestureDetector(
                    behavior: HitTestBehavior.translucent,
                    onTap: nav.collapse,
                  ),
                ),
              Positioned(
                left: 0,
                right: 0,
                bottom: 0,
                child: IgnorePointer(
                  ignoring: !show,
                  child: AnimatedSlide(
                    duration: const Duration(milliseconds: 260),
                    curve: Curves.easeOutCubic,
                    offset: show ? Offset.zero : const Offset(0, 1.6),
                    child: AnimatedOpacity(
                      duration: const Duration(milliseconds: 200),
                      opacity: show ? 1 : 0,
                      child: Padding(
                        padding: EdgeInsets.only(bottom: bottomInset + 10),
                        child: SizedBox(
                          height: boxH,
                          child: Stack(
                            clipBehavior: Clip.none,
                            children: [
                              if (hasAddr)
                                AnimatedPositioned(
                                  duration: const Duration(milliseconds: 340),
                                  curve: Curves.easeOutBack,
                                  left: expanded ? _side : _side + _icon + _gap,
                                  right: _side,
                                  bottom: expanded
                                      ? _icon + 8
                                      : (_icon - _addrH) / 2,
                                  height: _addrH,
                                  child: address!,
                                ),
                              for (var i = 0; i < AppTab.values.length; i++)
                                _fanItem(context, i, expanded),
                              Positioned(
                                left: _side,
                                bottom: 0,
                                child: _iconButton(context, expanded),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ],
          );
        },
      ),
    );
  }

  Widget _iconButton(BuildContext context, bool expanded) {
    return GestureDetector(
      onTap: nav.toggleExpanded,
      child: GlassBox(
        width: _icon,
        height: _icon,
        child: AnimatedRotation(
          turns: expanded ? 1 : 0,
          duration: const Duration(milliseconds: 480),
          curve: Curves.easeOutBack,
          child: Icon(Icons.public_rounded,
              size: 22, color: Theme.of(context).colorScheme.onSurface),
        ),
      ),
    );
  }

  Widget _fanItem(BuildContext context, int i, bool expanded) {
    final t = AppTab.values[i];
    final selected = nav.tab == t;
    final cs = Theme.of(context).colorScheme;
    final target = _side + _icon + _gap + i * (_itemW + 6);
    return AnimatedPositioned(
      duration: Duration(milliseconds: 300 + i * 70),
      curve: Curves.easeOutBack,
      left: expanded ? target : _side + (_icon - _itemW) / 2,
      bottom: (_icon - _item) / 2,
      width: _itemW,
      height: _item,
      child: IgnorePointer(
        ignoring: !expanded,
        child: AnimatedOpacity(
          duration: Duration(milliseconds: 180 + i * 60),
          opacity: expanded ? 1 : 0,
          child: AnimatedScale(
            duration: Duration(milliseconds: 300 + i * 70),
            curve: Curves.easeOutBack,
            scale: expanded ? 1 : 0.2,
            child: GestureDetector(
              onTap: () => nav.select(t),
              child: GlassBox(
                height: _item,
                padding: const EdgeInsets.symmetric(horizontal: 8),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(t.icon,
                        size: 15,
                        color: selected ? const Color(0xFF1D5CD6) : cs.onSurface),
                    const SizedBox(width: 4),
                    Flexible(
                      child: Text(t.label,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                              fontSize: 11.5,
                              fontWeight:
                                  selected ? FontWeight.w900 : FontWeight.w700,
                              color: selected
                                  ? const Color(0xFF1D5CD6)
                                  : cs.onSurface)),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
