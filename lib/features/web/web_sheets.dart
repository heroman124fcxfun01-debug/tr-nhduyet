import 'package:flutter/material.dart';
import 'package:phosphor_flutter/phosphor_flutter.dart';

import '../../core/theme/app_colors.dart';
import '../../core/theme/lux.dart';
import '../../core/toast.dart';
import '../../core/widgets/neo_components.dart';
import '../../core/widgets/neo_controls.dart';
import 'web_state.dart';

/// Bảng chọn tab: bấm để chuyển, nút X để đóng.
Future<void> showTabSwitcher(
  BuildContext context, {
  required List<BrowserTab> tabs,
  required int current,
  required ValueChanged<int> onSelect,
  required ValueChanged<int> onClose,
  required VoidCallback onNew,
  required VoidCallback onNewPrivate,
  void Function(int)? onPin,
}) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    builder: (ctx) {
      final height = MediaQuery.of(ctx).size.height * 0.75;
      return StatefulBuilder(builder: (ctx, refresh) {
        return ConstrainedBox(
          constraints: BoxConstraints(maxHeight: height),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              NeoSheetHeader(title: '${tabs.length} tab'),
              Flexible(
                child: ListView.builder(
                  padding: const EdgeInsets.fromLTRB(14, 4, 14, 8),
                  shrinkWrap: true,
                  itemCount: tabs.length,
                  itemBuilder: (_, i) {
                    final t = tabs[i];
                    return NeoTile(
                      child: ListTile(
                        selected: i == current,
                        leading: PhosphorIcon(
                            t.incognito
                                ? PhosphorIconsDuotone.eyeSlash
                                : PhosphorIconsDuotone.globe,
                            size: 22),
                        title: Text(t.isStart ? 'Tab mới' : t.label,
                            maxLines: 1, overflow: TextOverflow.ellipsis),
                        subtitle: Text(
                            t.isStart ? 'Trang bắt đầu' : t.host,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis),
                        trailing: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            if (onPin != null)
                              IconButton(
                                icon: PhosphorIcon(PhosphorIconsDuotone.pushPin,
                                    size: 20,
                                    color: t.pinned ? Lux.thread : null,
                                    duotoneSecondaryOpacity: t.pinned ? 1 : 0.2),
                                onPressed: () {
                                  onPin(i);
                                  refresh(() {});
                                },
                              ),
                            if (!t.pinned)
                              IconButton(
                                icon: const PhosphorIcon(PhosphorIconsDuotone.x),
                                onPressed: () {
                                  onClose(i);
                                  if (tabs.isEmpty) {
                                    Navigator.of(ctx).pop();
                                  } else {
                                    refresh(() {});
                                  }
                                },
                              ),
                          ],
                        ),
                        onTap: () {
                          Navigator.of(ctx).pop();
                          onSelect(i);
                        },
                      ),
                    );
                  },
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
                child: Row(
                  children: [
                    Expanded(
                      child: NeoBlockButton(
                        text: 'Tab mới',
                        icon: PhosphorIconsDuotone.plus,
                        onTap: () {
                          Navigator.of(ctx).pop();
                          onNew();
                        },
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: NeoBlockButton(
                        text: 'Tab riêng tư',
                        icon: PhosphorIconsDuotone.eyeSlash,
                        onTap: () {
                          Navigator.of(ctx).pop();
                          onNewPrivate();
                        },
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        );
      });
    },
  );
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
                      subtitle: 'Che chỗ trống quảng cáo để lại',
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
