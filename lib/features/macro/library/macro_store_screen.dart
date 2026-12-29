import 'package:flutter/material.dart';
import 'package:phosphor_flutter/phosphor_flutter.dart';

import '../../../core/text_utils.dart';
import '../../../core/toast.dart';
import '../../../core/widgets/glass.dart';
import '../../../core/widgets/neo_components.dart';
import '../../../core/widgets/neo_controls.dart';
import 'macro_models.dart';
import 'macro_store.dart';
import 'macro_widgets.dart';

/// Kho tiện ích: danh sách nguồn phim trong các kho đã thêm, cài hoặc cập nhật.
/// Mở từ nút cài đặt của Macro.
class MacroStoreScreen extends StatefulWidget {
  const MacroStoreScreen({super.key, this.initialRepoKey, this.refresh = false});

  final String? initialRepoKey;

  /// Tải lại danh sách ngay khi mở (vừa thêm kho mới).
  final bool refresh;

  @override
  State<MacroStoreScreen> createState() => _MacroStoreScreenState();
}

class _MacroStoreScreenState extends State<MacroStoreScreen> {
  final _store = MacroStore.instance;
  final _search = TextEditingController();
  String _repoKey = '';
  String _error = '';
  bool _loading = false;
  final Set<String> _busy = {};

  @override
  void initState() {
    super.initState();
    _store.addListener(_changed);
    _store.load().then((_) {
      if (!mounted) return;
      final want = widget.initialRepoKey;
      if (want != null && _store.repos.any((r) => r.key == want)) {
        _repoKey = want;
      } else if (_store.repos.isNotEmpty) {
        _repoKey = _store.repos.first.key;
      }
      setState(() {});
      _loadRepo(force: widget.refresh);
    });
  }

  @override
  void dispose() {
    _store.removeListener(_changed);
    _search.dispose();
    super.dispose();
  }

  void _changed() {
    if (mounted) setState(() {});
  }

  Future<void> _loadRepo({bool force = false}) async {
    if (_repoKey.isEmpty) return;
    setState(() {
      _loading = true;
      _error = '';
    });
    try {
      await _store.loadRepo(_repoKey, force: force);
    } catch (e) {
      _error = '$e';
    }
    if (mounted) setState(() => _loading = false);
  }

  Future<void> _install(MacroInfo info) async {
    setState(() => _busy.add(info.id));
    try {
      await _store.install(info);
      if (mounted) showToast(context, 'Đã cài "${info.name}".');
    } catch (e) {
      if (mounted) showToast(context, '$e');
    }
    if (mounted) setState(() => _busy.remove(info.id));
  }

  Widget _glassIcon(PhosphorDuotoneIconData icon, VoidCallback onTap) {
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: GlassBox(
        width: 34,
        height: 34,
        blur: 0,
        child: PhosphorIcon(icon,
            size: 17, color: Theme.of(context).colorScheme.onSurface),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final inset = MediaQuery.paddingOf(context).bottom;
    final q = foldVietnamese(_search.text.trim());
    final items = (_store.repoItems[_repoKey] ?? const <MacroInfo>[])
        .where((e) => _store.showAdult || !e.nsfw)
        .where((e) => q.isEmpty || foldVietnamese(e.name).contains(q))
        .toList();
    Widget body;
    if (_store.repos.isEmpty) {
      body = const EmptyHint(
          'Chưa có kho nào.\nBấm bánh răng ở Macro > "Thêm nguồn từ link" và dán link GitHub của kho.',
          icon: PhosphorIconsDuotone.package);
    } else if (_loading) {
      body = const Center(child: CircularProgressIndicator());
    } else if (_error.isNotEmpty) {
      body = EmptyHint(_error, icon: PhosphorIconsDuotone.cloudSlash);
    } else if (items.isEmpty) {
      body = const EmptyHint('Kho này chưa có nguồn phim nào.');
    } else {
      body = ListView.builder(
        padding: EdgeInsets.fromLTRB(12, 6, 12, inset + 20),
        itemCount: items.length,
        itemBuilder: (_, i) => _row(items[i]),
      );
    }
    return Scaffold(
      body: Stack(
        children: [
          const Positioned.fill(child: GlassBackdrop()),
          SafeArea(
            child: Column(
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(12, 8, 12, 6),
                  child: Row(
                    children: [
                      _glassIcon(PhosphorIconsDuotone.caretLeft,
                          () => Navigator.of(context).pop()),
                      const SizedBox(width: 8),
                      Expanded(
                        child: _store.repos.isEmpty
                            ? const SizedBox.shrink()
                            : NeoDropdown<String>(
                                compact: true,
                                expand: true,
                                title: 'Chọn kho',
                                values: [for (final r in _store.repos) r.key],
                                selected: _repoKey,
                                labelOf: (k) => _store.repos
                                    .firstWhere((r) => r.key == k)
                                    .name,
                                onChanged: (k) {
                                  setState(() => _repoKey = k);
                                  _loadRepo();
                                },
                              ),
                      ),
                      const SizedBox(width: 8),
                      _glassIcon(
                          PhosphorIconsDuotone.arrowClockwise, () => _loadRepo(force: true)),
                    ],
                  ),
                ),
                if (_store.repos.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(12, 0, 12, 6),
                    child: MacroSearchPill(
                      controller: _search,
                      hint: 'Tìm trong kho',
                      onChanged: (_) => setState(() {}),
                    ),
                  ),
                Expanded(child: body),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _row(MacroInfo info) {
    final have = _store.byId(info.id);
    final update = have != null && info.version > have.version;
    final busy = _busy.contains(info.id);
    return Padding(
      padding: const EdgeInsets.only(bottom: 7),
      child: GlassBox(
        blur: 0,
        radius: 18,
        padding: const EdgeInsets.all(8),
        child: Row(
          children: [
            CoverImage(info.icon, width: 36, height: 36, radius: 10),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(info.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                          fontSize: 13, fontWeight: FontWeight.w800)),
                  Text(
                      '${info.author.isEmpty ? 'Không rõ tác giả' : info.author} · v${info.version}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontSize: 11)),
                ],
              ),
            ),
            const SizedBox(width: 8),
            if (have != null && !update)
              const Text('Đã cài', style: TextStyle(fontSize: 11.5))
            else
              SizedBox(width: 96, child: NeoPrimaryButton(
                text: busy ? '...' : (update ? 'Cập nhật' : 'Cài'),
                height: 30,
                enabled: !busy,
                onTap: () => _install(info),
              )),
          ],
        ),
      ),
    );
  }
}
