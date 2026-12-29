import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:phosphor_flutter/phosphor_flutter.dart';

import '../../core/theme/lux.dart';
import '../../core/toast.dart';
import '../../core/widgets/lux_widgets.dart';
import '../../core/widgets/neo_controls.dart';
import 'web_state.dart';

/// Màn chọn tab kiểu xếp chồng: kéo dọc để lật qua các trang, vuốt ngang hoặc bấm X để đóng.
Future<void> showTabSwitcher(
  BuildContext context, {
  required List<BrowserTab> tabs,
  required ValueGetter<int> current,
  required ValueChanged<int> onSelect,
  required ValueChanged<int> onClose,
  required VoidCallback onNew,
  required VoidCallback onNewPrivate,
  void Function(int)? onPin,
}) {
  return Navigator.of(context, rootNavigator: true).push<void>(PageRouteBuilder<void>(
    transitionDuration: const Duration(milliseconds: 260),
    reverseTransitionDuration: const Duration(milliseconds: 200),
    pageBuilder: (_, __, ___) => _TabDeck(
      tabs: tabs,
      current: current,
      onSelect: onSelect,
      onClose: onClose,
      onNew: onNew,
      onNewPrivate: onNewPrivate,
      onPin: onPin,
    ),
    transitionsBuilder: (_, a, __, child) {
      final t = CurvedAnimation(parent: a, curve: Curves.easeOutCubic, reverseCurve: Curves.easeInCubic);
      return FadeTransition(
        opacity: t,
        child: ScaleTransition(scale: Tween(begin: 1.06, end: 1.0).animate(t), child: child),
      );
    },
  ));
}

class _TabDeck extends StatefulWidget {
  const _TabDeck({
    required this.tabs,
    required this.current,
    required this.onSelect,
    required this.onClose,
    required this.onNew,
    required this.onNewPrivate,
    this.onPin,
  });

  final List<BrowserTab> tabs;
  final ValueGetter<int> current;
  final ValueChanged<int> onSelect;
  final ValueChanged<int> onClose;
  final VoidCallback onNew;
  final VoidCallback onNewPrivate;
  final void Function(int)? onPin;

  @override
  State<_TabDeck> createState() => _TabDeckState();
}

class _TabDeckState extends State<_TabDeck> {
  ScrollController? _scroll;

  @override
  void dispose() {
    _scroll?.dispose();
    super.dispose();
  }

  void _leave([VoidCallback? then]) {
    Navigator.of(context).pop();
    then?.call();
  }

  void _close(int i) {
    final last = widget.tabs.length == 1;
    widget.onClose(i);
    // Luôn vẽ lại trước: thẻ vừa vuốt bỏ phải ra khỏi cây ngay.
    setState(() {});
    if (last) _leave();
  }

  @override
  Widget build(BuildContext context) {
    final dark = Lux.isDark(context);
    final bg = dark ? const Color(0xFF101014) : const Color(0xFFE3E2E6);
    final fg = dark ? Colors.white : Lux.ink;
    final tabs = widget.tabs;
    return Material(
      color: bg,
      child: SafeArea(
        child: Column(children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 10, 12, 8),
            child: Row(children: [
              LuxRoundButton(PhosphorIconsDuotone.arrowLeft, onTap: _leave),
              const SizedBox(width: 12),
              Expanded(
                child: Text('${tabs.length} tab',
                    style: TextStyle(fontSize: 19, fontWeight: FontWeight.w800, color: fg)),
              ),
            ]),
          ),
          Expanded(
            child: LayoutBuilder(builder: (context, box) {
              final viewH = box.maxHeight;
              final cardH = viewH * 0.56;
              final step = viewH * 0.2;
              final n = tabs.length;
              // Thẻ cuối nằm ở nửa dưới màn, các thẻ trước ló tiêu đề phía trên như một chồng giấy.
              final lastY = n == 1 ? (viewH - cardH) / 2 - 24 : viewH * 0.55;
              final top = math.max(12.0, lastY - (n - 1) * step);
              final total = math.max(viewH, top + (n - 1) * step + viewH - lastY);
              final sc = _scroll ??= ScrollController(
                  initialScrollOffset:
                      (top + widget.current() * step - lastY).clamp(0.0, total - viewH).toDouble());
              return Stack(children: [
                SingleChildScrollView(
                  controller: sc,
                  physics: const BouncingScrollPhysics(parent: AlwaysScrollableScrollPhysics()),
                  child: SizedBox(
                    height: total,
                    width: box.maxWidth,
                    child: AnimatedBuilder(
                      animation: sc,
                      builder: (context, _) {
                        final offset = sc.hasClients ? sc.offset : sc.initialScrollOffset;
                        return Stack(clipBehavior: Clip.none, children: [
                          for (var i = 0; i < n; i++)
                            ..._card(i, top + i * step - offset, offset, viewH, cardH, box.maxWidth, dark),
                        ]);
                      },
                    ),
                  ),
                ),
                Positioned(
                  left: 0,
                  right: 0,
                  bottom: 14,
                  child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                    const SizedBox(width: 62),
                    _fab(PhosphorIconsDuotone.plus, 'Tab mới', 58, dark, () => _leave(widget.onNew)),
                    const SizedBox(width: 16),
                    _fab(PhosphorIconsDuotone.eyeSlash, 'Tab riêng tư', 46, dark,
                        () => _leave(widget.onNewPrivate)),
                  ]),
                ),
              ]);
            }),
          ),
        ]),
      ),
    );
  }

  Widget _fab(PhosphorDuotoneIconData icon, String label, double size, bool dark, VoidCallback onTap) =>
      Semantics(
        button: true,
        label: label,
        child: GestureDetector(
          onTap: onTap,
          child: Container(
            width: size,
            height: size,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: dark ? const Color(0xFF2A2A31) : Colors.white,
              border: Border.all(color: Lux.thread, width: 1.2),
              boxShadow: const [BoxShadow(color: Color(0x44000000), blurRadius: 14, offset: Offset(0, 5))],
            ),
            child: PhosphorIcon(icon, size: size * 0.42, color: dark ? Colors.white : Lux.ink),
          ),
        ),
      );

  /// Thẻ thứ [i]; [y] là vị trí trên màn. Thẻ càng cao càng hẹp, trôi quá đỉnh thì dồn thành xấp.
  List<Widget> _card(
      int i, double y, double offset, double viewH, double cardH, double width, bool dark) {
    const pin = 14.0;
    var at = y;
    var dim = 0.0;
    if (at < pin) {
      final over = pin - at;
      at = pin - math.min(12.0, over * 0.04);
      dim = math.min(0.28, over / viewH);
    }
    if (at > viewH || (y < -cardH * 1.6)) return const [];
    final depth = (at / (viewH * 0.6)).clamp(0.0, 1.0);
    final w = (width - 28) * (0.86 + 0.14 * depth);
    final t = widget.tabs[i];
    final pinned = t.pinned;
    return [
      Positioned(
        key: ValueKey(t.id),
        top: at + offset,
        left: (width - w) / 2,
        width: w,
        height: cardH,
        child: Dismissible(
          key: ValueKey('tab-${t.id}'),
          direction: pinned ? DismissDirection.none : DismissDirection.horizontal,
          onDismissed: (_) => _close(widget.tabs.indexOf(t)),
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: () {
              final k = widget.tabs.indexOf(t);
              _leave(() => widget.onSelect(k));
            },
            child: _face(t, i == widget.current(), dim, dark),
          ),
        ),
      ),
    ];
  }

  Widget _face(BrowserTab t, bool selected, double dim, bool dark) {
    final fg = dark ? Colors.white : Lux.ink;
    final dimText = dark ? const Color(0xFF9B9BA3) : const Color(0xFF6B6971);
    final title = t.isStart ? 'Tab mới' : t.label;
    final host = t.isStart ? '' : t.host;
    final letter = host.isNotEmpty ? host[0].toUpperCase() : 'T';
    Widget round(PhosphorDuotoneIconData icon, String label, VoidCallback onTap, {Color? color}) => Semantics(
          button: true,
          label: label,
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: onTap,
            child: Container(
              width: 28,
              height: 28,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                  shape: BoxShape.circle, color: dark ? const Color(0x33FFFFFF) : const Color(0x1F000000)),
              child: PhosphorIcon(icon, size: 16, color: color ?? fg),
            ),
          ),
        );
    Widget blank() => ColoredBox(
          color: dark ? const Color(0xFF17171C) : const Color(0xFFF7F5F0),
          child: Align(
            alignment: const Alignment(0, -0.5),
            child: PhosphorIcon(
                t.incognito ? PhosphorIconsDuotone.eyeSlash : PhosphorIconsDuotone.globe,
                size: 54,
                color: dimText),
          ),
        );
    return RepaintBoundary(
      child: Container(
        decoration: BoxDecoration(
          color: dark ? const Color(0xFF23232A) : const Color(0xFFF6F5F7),
          borderRadius: BorderRadius.circular(26),
          border: Border.all(
              color: selected ? Lux.thread : (dark ? const Color(0x22FFFFFF) : const Color(0x14000000)),
              width: selected ? 2 : 1),
          boxShadow: const [BoxShadow(color: Color(0x38000000), blurRadius: 18, offset: Offset(0, -2))],
        ),
        foregroundDecoration: dim > 0.01
            ? BoxDecoration(borderRadius: BorderRadius.circular(26), color: Colors.black.withValues(alpha: dim))
            : null,
        padding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
        child: Column(children: [
          SizedBox(
            height: 52,
            child: Row(children: [
              Container(
                width: 26,
                height: 26,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                    color: t.incognito ? Lux.blackMid : const Color(0xFF8E8C94),
                    borderRadius: BorderRadius.circular(7)),
                child: t.incognito
                    ? const PhosphorIcon(PhosphorIconsDuotone.eyeSlash, size: 15, color: Colors.white)
                    : Text(letter,
                        textScaler: TextScaler.noScaling,
                        style: const TextStyle(color: Colors.white, fontSize: 13, fontWeight: FontWeight.w800)),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontSize: 15, fontWeight: FontWeight.w800, color: fg)),
              ),
              if (widget.onPin != null) ...[
                const SizedBox(width: 6),
                round(PhosphorIconsDuotone.pushPin, t.pinned ? 'Bỏ ghim' : 'Ghim', () {
                  widget.onPin!(widget.tabs.indexOf(t));
                  setState(() {});
                }, color: t.pinned ? Lux.thread : null),
              ],
              if (!t.pinned) ...[
                const SizedBox(width: 8),
                round(PhosphorIconsDuotone.x, 'Đóng tab', () => _close(widget.tabs.indexOf(t))),
              ],
            ]),
          ),
          Expanded(
            child: ClipRRect(
              borderRadius: BorderRadius.circular(18),
              child: SizedBox.expand(
                child: t.thumb == null || t.isStart
                    ? blank()
                    : Image.memory(t.thumb!,
                        fit: BoxFit.cover,
                        alignment: Alignment.topCenter,
                        cacheWidth: 720,
                        gaplessPlayback: true,
                        errorBuilder: (_, __, ___) => blank()),
              ),
            ),
          ),
        ]),
      ),
    );
  }
}

/// Yêu thích và lịch sử trong một bảng hai tab.
Future<void> showBookmarksAndHistory(
  BuildContext context, {
  required ValueChanged<String> onOpen,
}) {
  final web = WebState.instance;
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    builder: (ctx) {
      return _BookmarksSheet(web: web, onOpen: (url) {
        Navigator.of(ctx).pop();
        onOpen(url);
      });
    },
  );
}

class _BookmarksSheet extends StatefulWidget {
  const _BookmarksSheet({required this.web, required this.onOpen});
  final WebState web;
  final ValueChanged<String> onOpen;

  @override
  State<_BookmarksSheet> createState() => _BookmarksSheetState();
}

class _BookmarksSheetState extends State<_BookmarksSheet> {
  int _tab = 0;

  @override
  Widget build(BuildContext context) {
    final web = widget.web;
    final height = MediaQuery.of(context).size.height * 0.8;
    return ListenableBuilder(
      listenable: web,
      builder: (context, _) {
        final bookmarks = web.bookmarks;
        final history = web.history;
        return ConstrainedBox(
          constraints: BoxConstraints(maxHeight: height),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const NeoSheetHeader(title: 'Yêu thích và lịch sử'),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
                child: NeoSegmentedCapsule(
                  labels: const ['Yêu thích', 'Lịch sử'],
                  selectedIndex: _tab,
                  onSelect: (i) => setState(() => _tab = i),
                ),
              ),
              Flexible(
                child: _tab == 0
                    ? (bookmarks.isEmpty
                        ? const _Empty('Chưa có trang yêu thích.')
                        : ListView.builder(
                            shrinkWrap: true,
                            padding: const EdgeInsets.fromLTRB(14, 4, 14, 16),
                            itemCount: bookmarks.length,
                            itemBuilder: (_, i) {
                              final b = bookmarks[i];
                              return NeoTile(
                                child: ListTile(
                                  leading: const PhosphorIcon(PhosphorIconsDuotone.star,
                                      color: Lux.thread, duotoneSecondaryOpacity: 1),
                                  title: Text(b.title,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis),
                                  subtitle: Text(b.url,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis),
                                  trailing: IconButton(
                                    icon: const PhosphorIcon(PhosphorIconsDuotone.trash),
                                    onPressed: () => web.removeBookmark(b),
                                  ),
                                  onTap: () => widget.onOpen(b.url),
                                ),
                              );
                            },
                          ))
                    : (history.isEmpty
                        ? const _Empty('Lịch sử đang trống.')
                        : Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Flexible(
                                child: ListView.builder(
                                  shrinkWrap: true,
                                  padding:
                                      const EdgeInsets.fromLTRB(14, 4, 14, 8),
                                  itemCount: history.length,
                                  itemBuilder: (_, i) {
                                    final h = history[i];
                                    return NeoTile(
                                      child: ListTile(
                                        leading:
                                            const PhosphorIcon(PhosphorIconsDuotone.clockCounterClockwise),
                                        title: Text(
                                            h.title.isEmpty ? h.url : h.title,
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis),
                                        subtitle: Text(h.url,
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis),
                                        onTap: () => widget.onOpen(h.url),
                                      ),
                                    );
                                  },
                                ),
                              ),
                              Padding(
                                padding:
                                    const EdgeInsets.fromLTRB(16, 4, 16, 16),
                                child: NeoBlockButton(
                                  text: 'Xóa lịch sử',
                                  icon: PhosphorIconsDuotone.broom,
                                  onTap: web.clearHistory,
                                ),
                              ),
                            ],
                          )),
              ),
            ],
          ),
        );
      },
    );
  }
}

class _Empty extends StatelessWidget {
  const _Empty(this.text);
  final String text;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.all(32),
        child: Center(
          child: Text(text,
              style: TextStyle(
                  color: Theme.of(context).colorScheme.onSurfaceVariant)),
        ),
      );
}

/// Bảng "Khiên": bật tắt từng kiểu chặn, tắt chặn riêng cho trang đang mở,
/// cập nhật danh sách chặn bổ sung.
Future<void> showShieldSheet(BuildContext context, {required String host}) {
  final web = WebState.instance;
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    builder: (ctx) => _ShieldSheet(web: web, host: host),
  );
}

class _ShieldSheet extends StatefulWidget {
  const _ShieldSheet({required this.web, required this.host});
  final WebState web;
  final String host;

  @override
  State<_ShieldSheet> createState() => _ShieldSheetState();
}

class _ShieldSheetState extends State<_ShieldSheet> {
  bool _updating = false;

  Future<void> _update() async {
    setState(() => _updating = true);
    try {
      final n = await widget.web.updateExtraList();
      if (mounted) showToast(context, 'Đã cập nhật: thêm $n tên miền chặn.');
    } catch (e) {
      if (mounted) showToast(context, 'Không cập nhật được: $e');
    } finally {
      if (mounted) setState(() => _updating = false);
    }
  }

  Future<void> _updateAdvanced() async {
    setState(() => _updating = true);
    try {
      final r = await widget.web.updateAdvancedLists();
      if (mounted) {
        showToast(context, 'Đã bật: ${r.$1} tên miền và ${r.$2} luật ẩn khung. Tải lại trang để áp dụng.');
      }
    } catch (e) {
      if (mounted) showToast(context, 'Không tải được: $e');
    } finally {
      if (mounted) setState(() => _updating = false);
    }
  }

  String _updated(WebState web) {
    if (web.extraUpdated == 0) return 'Chưa tải danh sách bổ sung';
    final d = DateTime.fromMillisecondsSinceEpoch(web.extraUpdated);
    String two(int v) => v.toString().padLeft(2, '0');
    return 'Cập nhật ${two(d.day)}/${two(d.month)}/${d.year}, '
        '${web.extraCount} tên miền bổ sung';
  }

  @override
  Widget build(BuildContext context) {
    final web = widget.web;
    final height = MediaQuery.of(context).size.height * 0.85;
    return ListenableBuilder(
      listenable: web,
      builder: (context, _) {
        final host = widget.host;
        return ConstrainedBox(
          constraints: BoxConstraints(maxHeight: height),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              NeoSheetHeader(
                title: 'Chặn quảng cáo',
                subtitle: '${web.hostCount} tên miền quảng cáo và theo dõi',
              ),
              Flexible(
                child: ListView(
                  shrinkWrap: true,
                  padding: const EdgeInsets.fromLTRB(18, 0, 18, 16),
                  children: [
                    NeoSwitchRow(
                      icon: PhosphorIconsDuotone.shieldCheck,
                      title: 'Chặn quảng cáo và theo dõi',
                      subtitle: 'Công tắc chính',
                      value: web.adblock,
                      onChanged: (v) {
                        web.adblock = v;
                        web.changed();
                      },
                    ),
                    if (host.isNotEmpty && web.adblock)
                      NeoSwitchRow(
                        icon: PhosphorIconsDuotone.globe,
                        title: 'Chặn trên $host',
                        subtitle: 'Tắt nếu trang này bị lỗi vì bộ chặn',
                        value: !web.isExcepted(host),
                        onChanged: (v) => web.setException(host, !v),
                      ),
                    NeoSwitchRow(
                      icon: PhosphorIconsDuotone.eyeSlash,
                      title: 'Ẩn khung quảng cáo',
                      subtitle: 'Ẩn cả banner và nút quảng cáo nổi trên trang',
                      value: web.cosmetic,
                      onChanged: (v) {
                        web.cosmetic = v;
                        web.changed();
                      },
                    ),
                    NeoSwitchRow(
                      icon: PhosphorIconsDuotone.prohibit,
                      title: 'Chặn cửa sổ bật lên',
                      subtitle: 'Trang tự mở tab mới sẽ bị chặn',
                      value: web.blockPopups,
                      onChanged: (v) {
                        web.blockPopups = v;
                        web.changed();
                      },
                    ),
                    NeoSwitchRow(
                      icon: PhosphorIconsDuotone.arrowsSplit,
                      title: 'Chặn tự chuyển sang trang khác',
                      subtitle: 'Chặn quảng cáo đẩy bạn đi khi chưa bấm gì',
                      value: web.blockRedirects,
                      onChanged: (v) {
                        web.blockRedirects = v;
                        web.changed();
                      },
                    ),
                    NeoSwitchRow(
                      icon: PhosphorIconsDuotone.cookie,
                      title: 'Chặn cookie bên thứ ba',
                      subtitle: 'Áp dụng cho tab mở sau khi đổi',
                      value: web.blockThirdPartyCookies,
                      onChanged: (v) {
                        web.blockThirdPartyCookies = v;
                        web.changed();
                      },
                    ),
                    NeoSwitchRow(
                      icon: PhosphorIconsDuotone.youtubeLogo,
                      title: 'Bỏ qua quảng cáo YouTube (thử nghiệm)',
                      subtitle: 'Áp dụng cho tab mở sau khi đổi; YouTube hay '
                          'đổi nên có lúc không hiệu quả',
                      value: web.youtubeAds,
                      onChanged: (v) {
                        web.youtubeAds = v;
                        web.changed();
                      },
                    ),
                    const SizedBox(height: 8),
                    Row(
                      children: [
                        const Expanded(
                          child: Text('Công cụ tìm kiếm',
                              style: TextStyle(
                                  fontSize: 13.5,
                                  fontWeight: FontWeight.w600)),
                        ),
                        NeoDropdown<SearchEngine>(
                          values: SearchEngine.all,
                          selected: SearchEngine.byKey(web.engine),
                          labelOf: (e) => e.name,
                          title: 'Công cụ tìm kiếm',
                          compact: true,
                          onChanged: (e) => web.setEngine(e.key),
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    NeoSwitchRow(
                      icon: PhosphorIconsDuotone.shield,
                      title: 'Danh sách nâng cao (EasyList, EasyPrivacy)',
                      subtitle: web.advCount == 0
                          ? 'Chặn nhiều hơn, như Brave. Cần tải về trước.'
                          : '${web.advCount} tên miền, ${web.advCss} luật ẩn khung',
                      value: web.advancedLists,
                      onChanged: (v) {
                        if (v && web.advCount == 0) {
                          _updateAdvanced();
                        } else {
                          web.advancedLists = v;
                          web.changed();
                        }
                      },
                    ),
                    if (web.advancedLists)
                      Padding(
                        padding: const EdgeInsets.only(top: 6),
                        child: NeoBlockButton(
                          text: _updating
                              ? 'Đang tải danh sách…'
                              : 'Cập nhật danh sách nâng cao',
                          icon: PhosphorIconsDuotone.cloudArrowDown,
                          enabled: !_updating,
                          onTap: _updateAdvanced,
                        ),
                      ),
                    const SizedBox(height: 14),
                    NeoBlockButton(
                      text: _updating
                          ? 'Đang tải danh sách…'
                          : 'Cập nhật danh sách chặn',
                      icon: PhosphorIconsDuotone.cloudArrowDown,
                      enabled: !_updating,
                      onTap: _update,
                    ),
                    Padding(
                      padding: const EdgeInsets.only(top: 8),
                      child: Text(_updated(web),
                          textAlign: TextAlign.center,
                          style: TextStyle(
                              fontSize: 11,
                              color: Theme.of(context)
                                  .colorScheme
                                  .onSurfaceVariant)),
                    ),
                  ],
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}
