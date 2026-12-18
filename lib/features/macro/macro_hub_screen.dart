import 'dart:async';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';

import '../../core/text_utils.dart';
import '../../core/theme/app_colors.dart';
import '../../core/toast.dart';
import '../../core/widgets/neo_components.dart';
import '../../core/widgets/neo_controls.dart';
import '../../core/widgets/neo_droplet_segmented.dart';
import 'macro_browse_screen.dart';
import 'macro_info_dialog.dart';
import 'macro_models.dart';
import 'macro_store.dart';
import 'macro_widgets.dart';
import 'movie_detail_screen.dart';

enum _HubTab { shelf, store, mine }

enum _ShelfFilter { all, watching, favorite }

enum _ShelfSort { recent, name, added }

/// Màn Macro: Tủ phim / Kho tiện ích / Nguồn của tôi.
class MacroHubScreen extends StatefulWidget {
  const MacroHubScreen({super.key});

  @override
  State<MacroHubScreen> createState() => _MacroHubScreenState();
}

class _MacroHubScreenState extends State<MacroHubScreen> {
  final _store = MacroStore.instance;
  final _search = TextEditingController();
  _HubTab _tab = _HubTab.shelf;
  _ShelfFilter _filter = _ShelfFilter.all;
  _ShelfSort _sort = _ShelfSort.recent;
  String _source = '';
  String _repoKey = '';
  String _repoError = '';
  bool _repoLoading = false;
  final Set<String> _busy = {};

  @override
  void initState() {
    super.initState();
    _store.addListener(_changed);
    _store.load().then((_) {
      if (!mounted) return;
      if (_store.repos.isNotEmpty && _repoKey.isEmpty) {
        _repoKey = _store.repos.first.key;
      }
      setState(() {});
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

  // ---------------------------------------------------------------- hành động

  Future<void> _importZip() async {
    final res = await FilePicker.platform
        .pickFiles(type: FileType.custom, allowedExtensions: ['zip'], withData: true);
    final bytes = res?.files.single.bytes;
    if (bytes == null) return;
    try {
      final info = await _store.importLocal(bytes);
      if (mounted) showToast(context, 'Đã nhập nguồn "${info.name}".');
    } catch (e) {
      if (mounted) showToast(context, '$e');
    }
  }

  Future<void> _addRepoDialog() async {
    final link = TextEditingController();
    final name = TextEditingController();
    String error = '';
    bool busy = false;
    await showNeoFloatingDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setD) => Padding(
          padding: const EdgeInsets.all(18),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text('Thêm nguồn từ link',
                  style: TextStyle(fontSize: 17, fontWeight: FontWeight.w900)),
              const SizedBox(height: 10),
              TextField(
                controller: link,
                autofocus: true,
                keyboardType: TextInputType.url,
                decoration: const InputDecoration(
                    hintText: 'Link GitHub của kho hoặc plugin.json'),
              ),
              const SizedBox(height: 8),
              TextField(
                controller: name,
                decoration:
                    const InputDecoration(hintText: 'Tên gợi nhớ (không bắt buộc)'),
              ),
              if (error.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: Text(error,
                      style: const TextStyle(color: AppColors.coralRedText)),
                ),
              const SizedBox(height: 14),
              Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  NeoSurfacePillButton(
                      text: 'Hủy', height: 38, onTap: () => Navigator.of(ctx).pop()),
                  const SizedBox(width: 10),
                  NeoPrimaryButton(
                    text: busy ? 'Đang tải...' : 'Thêm',
                    height: 38,
                    enabled: !busy,
                    onTap: () async {
                      setD(() {
                        busy = true;
                        error = '';
                      });
                      try {
                        final repo = await _store.addRepo(link.text, name: name.text);
                        if (!mounted) return;
                        Navigator.of(ctx).pop();
                        setState(() {
                          _tab = _HubTab.store;
                          _repoKey = repo.key;
                        });
                        unawaited(_loadRepo(force: true));
                      } catch (e) {
                        setD(() {
                          busy = false;
                          error = '$e';
                        });
                      }
                    },
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
    link.dispose();
    name.dispose();
  }

  Future<void> _manageRepos() async {
    await showNeoFloatingDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setD) => Padding(
          padding: const EdgeInsets.all(18),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text('Quản lý nguồn của tôi',
                  style: TextStyle(fontSize: 17, fontWeight: FontWeight.w900)),
              const SizedBox(height: 10),
              if (_store.repos.isEmpty)
                const Text('Chưa có kho nào. Dùng "Thêm nguồn từ link".')
              else
                for (final r in List.of(_store.repos))
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 5),
                    child: Row(
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(r.name,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(fontWeight: FontWeight.w800)),
                              Text(r.url,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(fontSize: 11)),
                            ],
                          ),
                        ),
                        const SizedBox(width: 8),
                        TwoTapDeletePillButton(
                          onConfirmedDelete: () async {
                            await _store.removeRepo(r.key);
                            if (_repoKey == r.key) {
                              _repoKey = _store.repos.isEmpty
                                  ? ''
                                  : _store.repos.first.key;
                            }
                            setD(() {});
                          },
                        ),
                      ],
                    ),
                  ),
              const SizedBox(height: 12),
              Align(
                alignment: Alignment.centerRight,
                child: NeoPrimaryButton(
                    text: 'Xong', height: 38, onTap: () => Navigator.of(ctx).pop()),
              ),
            ],
          ),
        ),
      ),
    );
    if (mounted) setState(() {});
  }

  Future<void> _checkSources() async {
    if (_store.installed.isEmpty) {
      showToast(context, 'Chưa có nguồn nào để kiểm tra.');
      return;
    }
    final online = await _store.checkSources();
    if (!mounted) return;
    showToast(context, online ? 'Kiểm tra xong.' : 'Mất mạng, đã dừng kiểm tra.');
  }

  Future<void> _loadRepo({bool force = false}) async {
    if (_repoKey.isEmpty) return;
    setState(() {
      _repoLoading = true;
      _repoError = '';
    });
    try {
      await _store.loadRepo(_repoKey, force: force);
    } catch (e) {
      _repoError = '$e';
    }
    if (mounted) setState(() => _repoLoading = false);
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

  void _gearMenu() {
    showNeoMenu(context, [
      NeoMenuItem('Kiểm tra nguồn', Icons.health_and_safety_outlined, _checkSources),
      NeoMenuItem('Nhập macro (.zip)', Icons.file_open_outlined, _importZip),
      NeoMenuItem('Thêm nguồn từ link', Icons.add_link_rounded, _addRepoDialog),
      NeoMenuItem('Quản lý nguồn của tôi', Icons.folder_open_rounded, _manageRepos),
      NeoMenuItem(
          _store.showAdult ? 'Ẩn nguồn 18+' : 'Hiện nguồn 18+',
          Icons.visibility_outlined, () {
        _store.showAdult = !_store.showAdult;
        _store.saveShelf();
      }),
    ]);
  }

  void _openItem(MovieItem item) {
    Navigator.of(context).push(MaterialPageRoute<void>(
        builder: (_) => MovieDetailScreen(item: item)));
  }

  void _itemMenu(MovieItem item) {
    showNeoMenu(context, [
      NeoMenuItem(item.favorite ? 'Bỏ yêu thích' : 'Yêu thích',
          item.favorite ? Icons.star_outline_rounded : Icons.star_rounded,
          () => _store.toggleFavorite(item)),
      NeoMenuItem('Xóa khỏi tủ (mất tiến độ)', Icons.delete_outline_rounded,
          () => _store.removeFromShelf(item),
          color: AppColors.coralRed),
    ]);
  }

  // ------------------------------------------------------------------- giao diện

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      bottom: false,
      child: Column(
        children: [
          MacroHeader(
            title: 'Macro',
            showBack: false,
            subtitle: 'Phim, số tập và tiến độ xem',
            titleAction: GestureDetector(
              onTap: () => showMacroInfoDialog(context),
              child: const Icon(Icons.info_outline_rounded, size: 18),
            ),
            actions: [
              NeoCircleIconButton(
                size: 36,
                onTap: _gearMenu,
                child: const Icon(Icons.settings_rounded, size: 18),
              ),
            ],
          ),
          if (_store.checking) _checkBanner(),
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 0, 14, 8),
            child: NeoDropletSegmented<_HubTab>(
              values: _HubTab.values,
              selected: _tab,
              labelOf: (t) => switch (t) {
                _HubTab.shelf => 'Tủ phim',
                _HubTab.store => 'Kho tiện ích',
                _HubTab.mine => 'Nguồn của tôi',
              },
              onChanged: (t) {
                setState(() => _tab = t);
                if (t == _HubTab.store) _loadRepo();
              },
            ),
          ),
          Expanded(
            child: switch (_tab) {
              _HubTab.shelf => _shelf(),
              _HubTab.store => _storeTab(),
              _HubTab.mine => _mine(),
            },
          ),
        ],
      ),
    );
  }

  Widget _checkBanner() {
    return Padding(
      padding: const EdgeInsets.fromLTRB(14, 0, 14, 8),
      child: Container(
        padding: const EdgeInsets.all(10),
        decoration: neoRaised(context, radius: 14),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                      'Đang kiểm tra ${_store.checkDone}/${_store.checkTotal}'
                      '${_store.checkName.isEmpty ? '' : ': ${_store.checkName}'}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700)),
                  const SizedBox(height: 6),
                  LinearProgressIndicator(
                      value: _store.checkTotal > 0
                          ? _store.checkDone / _store.checkTotal
                          : null),
                ],
              ),
            ),
            IconButton(
              icon: const Icon(Icons.stop_circle_rounded),
              onPressed: _store.checkStopping ? null : _store.stopCheck,
            ),
          ],
        ),
      ),
    );
  }

  // -------------------------------------------------------------------- Tủ phim

  List<MovieItem> _shelfItems() {
    final q = foldVietnamese(_search.text.trim());
    final list = _store.shelf.values.where((i) {
      if (!i.inShelf) return false;
      if (_filter == _ShelfFilter.watching && !(i.watching && !i.finished)) {
        return false;
      }
      if (_filter == _ShelfFilter.favorite && !i.favorite) return false;
      if (_source.isNotEmpty && i.extId != _source) return false;
      if (q.isNotEmpty && !foldVietnamese(i.title).contains(q)) return false;
      return true;
    }).toList();
    switch (_sort) {
      case _ShelfSort.recent:
        list.sort((a, b) => b.openedAt.compareTo(a.openedAt));
      case _ShelfSort.name:
        list.sort((a, b) =>
            foldVietnamese(a.title).compareTo(foldVietnamese(b.title)));
      case _ShelfSort.added:
        list.sort((a, b) => b.addedAt.compareTo(a.addedAt));
    }
    return list;
  }

  Widget _shelf() {
    final items = _shelfItems();
    final sources = {
      for (final i in _store.shelf.values)
        if (i.inShelf) i.extId
    }.toList();
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(14, 0, 14, 8),
          child: MacroSearchPill(
            controller: _search,
            hint: 'Tìm trong tủ phim',
            onChanged: (_) => setState(() {}),
          ),
        ),
        SizedBox(
          height: 42,
          child: ListView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.fromLTRB(14, 0, 14, 6),
            children: [
              for (final f in _ShelfFilter.values) ...[
                MacroPill(
                  label: switch (f) {
                    _ShelfFilter.all => 'Tất cả',
                    _ShelfFilter.watching => 'Đang xem',
                    _ShelfFilter.favorite => 'Yêu thích',
                  },
                  selected: _filter == f,
                  onTap: () => setState(() => _filter = f),
                ),
                const SizedBox(width: 8),
              ],
              NeoDropdown<String>(
                compact: true,
                title: 'Nguồn',
                values: ['', ...sources],
                selected: sources.contains(_source) ? _source : '',
                labelOf: (id) =>
                    id.isEmpty ? 'Mọi nguồn' : (_store.byId(id)?.name ?? kExpiredSource),
                onChanged: (v) => setState(() => _source = v),
              ),
              const SizedBox(width: 8),
              NeoDropdown<_ShelfSort>(
                compact: true,
                title: 'Sắp xếp',
                values: _ShelfSort.values,
                selected: _sort,
                labelOf: (s) => switch (s) {
                  _ShelfSort.recent => 'Mới xem',
                  _ShelfSort.name => 'Tên A-Z',
                  _ShelfSort.added => 'Mới thêm',
                },
                onChanged: (v) => setState(() => _sort = v),
              ),
            ],
          ),
        ),
        Expanded(
          child: items.isEmpty
              ? const EmptyHint(
                  'Tủ phim trống.\nVào "Nguồn của tôi", mở một nguồn rồi bấm vào phim để xem.')
              : ListView.builder(
                  padding: const EdgeInsets.fromLTRB(12, 4, 12, 96),
                  itemCount: items.length,
                  itemBuilder: (_, i) {
                    final it = items[i];
                    return MovieCard(
                      item: it,
                      sourceName: _store.extOf(it)?.name ?? kExpiredSource,
                      expired: _store.isExpired(it),
                      onTap: () => _openItem(it),
                      onMenu: () => _itemMenu(it),
                    );
                  },
                ),
        ),
      ],
    );
  }

  // ------------------------------------------------------------- Kho tiện ích

  Widget _storeTab() {
    if (_store.repos.isEmpty) {
      return const EmptyHint(
          'Chưa có kho nào.\nBấm bánh răng > "Thêm nguồn từ link" và dán link GitHub của kho.',
          icon: Icons.inventory_2_outlined);
    }
    if (!_store.repos.any((r) => r.key == _repoKey)) {
      _repoKey = _store.repos.first.key;
    }
    final items = (_store.repoItems[_repoKey] ?? const <MacroInfo>[])
        .where((e) => _store.showAdult || !e.nsfw)
        .toList();
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(14, 0, 14, 8),
          child: Row(
            children: [
              Expanded(
                child: NeoDropdown<String>(
                  expand: true,
                  title: 'Chọn kho',
                  values: [for (final r in _store.repos) r.key],
                  selected: _repoKey,
                  labelOf: (k) =>
                      _store.repos.firstWhere((r) => r.key == k).name,
                  onChanged: (k) {
                    setState(() => _repoKey = k);
                    _loadRepo();
                  },
                ),
              ),
              const SizedBox(width: 10),
              NeoCircleIconButton(
                size: 36,
                onTap: () => _loadRepo(force: true),
                child: const Icon(Icons.refresh_rounded, size: 18),
              ),
            ],
          ),
        ),
        Expanded(
          child: _repoLoading
              ? const Center(child: CircularProgressIndicator())
              : _repoError.isNotEmpty
                  ? EmptyHint(_repoError, icon: Icons.cloud_off_rounded)
                  : items.isEmpty
                      ? const EmptyHint('Kho này chưa có nguồn phim nào.')
                      : ListView.builder(
                          padding: const EdgeInsets.fromLTRB(12, 4, 12, 96),
                          itemCount: items.length,
                          itemBuilder: (_, i) => _storeRow(items[i]),
                        ),
        ),
      ],
    );
  }

  Widget _storeRow(MacroInfo info) {
    final have = _store.byId(info.id);
    final update = have != null && info.version > have.version;
    final busy = _busy.contains(info.id);
    return NeoTile(
      child: Padding(
        padding: const EdgeInsets.all(10),
        child: Row(
          children: [
            CoverImage(info.icon, width: 44, height: 44, radius: 10),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(info.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontWeight: FontWeight.w800)),
                  Text(
                      '${info.author.isEmpty ? 'Không rõ tác giả' : info.author} · v${info.version}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontSize: 11.5)),
                ],
              ),
            ),
            const SizedBox(width: 8),
            if (have != null && !update)
              const Text('Đã cài', style: TextStyle(fontSize: 12))
            else
              NeoPrimaryButton(
                text: busy ? '...' : (update ? 'Cập nhật' : 'Cài'),
                height: 34,
                enabled: !busy,
                onTap: () => _install(info),
              ),
          ],
        ),
      ),
    );
  }

  // ---------------------------------------------------------- Nguồn của tôi

  Widget _mine() {
    final list = _store.ordered
        .where((e) => _store.showAdult || !e.nsfw)
        .toList();
    if (list.isEmpty) {
      return const EmptyHint(
          'Chưa cài nguồn nào.\nVào "Kho tiện ích" để cài, hoặc bánh răng > "Nhập macro".',
          icon: Icons.extension_outlined);
    }
    final bad = list.where((e) => _store.broken.containsKey(e.id)).toList();
    final good = list.where((e) => !_store.broken.containsKey(e.id)).toList();
    return ListView(
      padding: const EdgeInsets.fromLTRB(12, 4, 12, 96),
      children: [
        for (final e in good) _mineRow(e),
        if (bad.isNotEmpty) ...[
          const Padding(
            padding: EdgeInsets.fromLTRB(4, 14, 4, 6),
            child: Text(kExpiredSource,
                style: TextStyle(
                    fontWeight: FontWeight.w900, color: AppColors.coralRedText)),
          ),
          for (final e in bad) _mineRow(e),
        ],
      ],
    );
  }

  Widget _mineRow(MacroInfo e) {
    final broken = _store.broken[e.id];
    final pinned = _store.pinned.contains(e.id);
    return NeoTile(
      child: InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: () => Navigator.of(context).push(MaterialPageRoute<void>(
            builder: (_) => MacroBrowseScreen(ext: e))),
        child: Padding(
          padding: const EdgeInsets.all(10),
          child: Row(
            children: [
              CoverImage(e.icon, width: 44, height: 44, radius: 10),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(e.name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                            fontWeight: FontWeight.w800,
                            color: broken != null ? AppColors.coralRedText : null)),
                    Text(broken ?? (e.site.isEmpty ? e.author : e.site),
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontSize: 11.5)),
                  ],
                ),
              ),
              IconButton(
                tooltip: pinned ? 'Bỏ ghim' : 'Ghim',
                icon: Icon(pinned ? Icons.push_pin_rounded : Icons.push_pin_outlined,
                    size: 20),
                onPressed: () => _store.togglePin(e.id),
              ),
              IconButton(
                tooltip: 'Quản lý',
                icon: const Icon(Icons.tune_rounded, size: 20),
                onPressed: () => _manage(e),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _manage(MacroInfo e) async {
    var threads = e.threads;
    var delay = e.delayMs;
    final domain = TextEditingController(text: e.userConfig['DOMAIN'] ?? '');
    await showNeoFloatingDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setD) => ConstrainedBox(
          constraints:
              BoxConstraints(maxHeight: MediaQuery.of(ctx).size.height * 0.8),
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(18),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(e.name,
                    style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w900)),
                const SizedBox(height: 8),
                _infoRow('Tác giả', e.author),
                _infoRow('Phiên bản', 'v${e.version}'),
                _infoRow('Trang chính', e.source),
                _infoRow('Loại', e.type),
                if (e.locale.isNotEmpty) _infoRow('Ngôn ngữ', e.locale),
                const SizedBox(height: 8),
                NeoStepper(
                  label: 'Số luồng tải',
                  value: threads.toDouble(),
                  min: 1,
                  max: 10,
                  step: 1,
                  format: (v) => '${v.round()}',
                  onChanged: (v) => setD(() => threads = v.round()),
                ),
                NeoStepper(
                  label: 'Giãn cách (ms)',
                  value: delay.toDouble(),
                  min: 0,
                  max: 5000,
                  step: 100,
                  format: (v) => '${v.round()}',
                  onChanged: (v) => setD(() => delay = v.round()),
                ),
                const SizedBox(height: 6),
                TextField(
                  controller: domain,
                  keyboardType: TextInputType.url,
                  decoration: const InputDecoration(
                      labelText: 'DOMAIN (đổi khi trang chuyển tên miền)'),
                ),
                const SizedBox(height: 14),
                Row(
                  children: [
                    TwoTapDeletePillButton(
                      label: 'Gỡ nguồn',
                      onConfirmedDelete: () async {
                        Navigator.of(ctx).pop();
                        await _store.uninstall(e);
                      },
                    ),
                    const Spacer(),
                    NeoPrimaryButton(
                      text: 'Lưu',
                      height: 38,
                      onTap: () async {
                        e.userConfig['_threads'] = '$threads';
                        e.userConfig['_delay'] = '$delay';
                        final d = domain.text.trim();
                        if (d.isEmpty) {
                          e.userConfig.remove('DOMAIN');
                        } else if (isSafePublicUrl(d)) {
                          e.userConfig['DOMAIN'] = d;
                        } else {
                          showToast(ctx, 'DOMAIN phải là địa chỉ http/https công khai.');
                          return;
                        }
                        Navigator.of(ctx).pop();
                        await _store.saveConfig(e);
                      },
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
    domain.dispose();
  }

  Widget _infoRow(String k, String v) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 2),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SizedBox(
                width: 92,
                child: Text(k,
                    style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700))),
            Expanded(child: Text(v.isEmpty ? '—' : v, style: const TextStyle(fontSize: 12.5))),
          ],
        ),
      );
}
