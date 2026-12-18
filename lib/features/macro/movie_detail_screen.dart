import 'package:flutter/material.dart';

import '../../core/theme/app_colors.dart';
import '../../core/toast.dart';
import '../../core/widgets/rise_in.dart';
import '../../core/widgets/glass.dart';
import '../../core/widgets/neo_components.dart';
import '../../core/widgets/neo_controls.dart';
import 'embed_resolver.dart';
import 'macro_models.dart';
import 'macro_store.dart';
import 'macro_widgets.dart';
import 'player_screen.dart';

/// Chi tiết một phim, giao diện kính lỏng. Trên cùng là ô phát phim (quay lại,
/// nút phát, yêu thích và các tùy chọn máy chủ/chất lượng nếu trang có), bên
/// dưới là bìa kèm mô tả trong một ô kính, rồi danh sách tập.
class MovieDetailScreen extends StatefulWidget {
  const MovieDetailScreen({super.key, required this.item, this.ext});

  final MovieItem item;
  final MacroInfo? ext;

  @override
  State<MovieDetailScreen> createState() => _MovieDetailScreenState();
}

class _MovieDetailScreenState extends State<MovieDetailScreen> {
  final _store = MacroStore.instance;
  MacroInfo? _ext;
  List<Episode> _episodes = [];
  bool _loading = true;
  String _error = '';
  bool _descOpen = false;
  bool _reverse = false;
  bool _stop = false;
  bool _allEps = false;
  final _jump = TextEditingController();

  /// Tùy chọn phát của trang (4K, 2K, VIETSUB 1080 V1...) và lựa chọn hiện tại.
  List<String> _options = [];
  bool _optionsLoading = false;
  String _pick = '';

  MovieItem get item => widget.item;

  @override
  void initState() {
    super.initState();
    _ext = widget.ext ?? _store.extOf(item);
    _store.addListener(_changed);
    _load();
  }

  @override
  void dispose() {
    _stop = true;
    _jump.dispose();
    _store.removeListener(_changed);
    super.dispose();
  }

  void _changed() {
    if (mounted) setState(() {});
  }

  Future<void> _load({bool refresh = false}) async {
    final ext = _ext;
    if (ext == null) {
      setState(() {
        _loading = false;
        _error = 'Nguồn của phim này đã bị gỡ. Cài lại nguồn để xem tiếp.';
      });
      return;
    }
    setState(() {
      _loading = true;
      _error = '';
    });
    try {
      await _store.detail(ext, item);
      if (!mounted) return;
      setState(() {});
      final eps = await _store.toc(ext, item,
          refresh: refresh, stop: () => _stop);
      if (!mounted) return;
      if (eps.isEmpty) throw const MacroError('Không tìm thấy tập nào.');
      setState(() {
        _episodes = eps;
        _loading = false;
      });
      await _store.markLink(item, lost: false);
      _loadOptions();
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = '$e';
      });
      await _store.markLink(item, lost: true);
    }
  }

  int get _targetIndex => item.watching && _episodes.isNotEmpty
      ? item.episodeIndex.clamp(0, _episodes.length - 1).toInt()
      : 0;

  /// Tìm các tùy chọn phát (4K, 2K, 1080p, máy chủ...) của tập sắp xem.
  Future<void> _loadOptions() async {
    final ext = _ext;
    if (ext == null || _episodes.isEmpty) return;
    setState(() => _optionsLoading = true);
    try {
      final info = await _store.stream(ext, _episodes[_targetIndex]);
      if (!mounted) return;
      final first = info.sources.isEmpty ? '' : info.sources.first.url;
      if (info.sources.length > 1 &&
          streamKindOf(first, info.hint) != StreamKind.embed) {
        setState(() {
          _options = [for (final s in info.sources) s.label];
          _optionsLoading = false;
        });
        return;
      }
      if (streamKindOf(first, info.hint) == StreamKind.embed) {
        final found =
            await EmbedResolver.options(first, cancelled: () => !mounted);
        if (!mounted) return;
        setState(() {
          _options = found;
          _optionsLoading = false;
        });
        return;
      }
    } catch (_) {}
    if (mounted) setState(() => _optionsLoading = false);
  }

  /// Mở trình phát ngay tại chỗ vừa bấm (phóng ra từ nút phát), không sang web.
  void _play(int index, {Offset? from}) async {
    final ext = _ext;
    if (ext == null || _episodes.isEmpty) return;
    final resume = index == item.episodeIndex && !item.done.contains(index);
    final size = MediaQuery.sizeOf(context);
    final origin = from == null
        ? Alignment.center
        : Alignment((from.dx / size.width) * 2 - 1,
            (from.dy / size.height) * 2 - 1);
    await Navigator.of(context).push(PageRouteBuilder<void>(
      transitionDuration: const Duration(milliseconds: 380),
      reverseTransitionDuration: const Duration(milliseconds: 260),
      pageBuilder: (_, __, ___) => PlayerScreen(
        item: item,
        ext: ext,
        episodes: _episodes,
        index: index,
        resume: resume,
        pick: _pick,
      ),
      transitionsBuilder: (_, anim, __, child) {
        final curved = CurvedAnimation(parent: anim, curve: Curves.easeOutCubic);
        return FadeTransition(
          opacity: curved,
          child: ScaleTransition(
            alignment: origin,
            scale: Tween<double>(begin: 0.15, end: 1).animate(curved),
            child: child,
          ),
        );
      },
    ));
    if (mounted) setState(() {});
  }

  // ------------------------------------------------------------------ giao diện

  @override
  Widget build(BuildContext context) {
    var n = 0;
    return Scaffold(
      body: Stack(
        children: [
          const Positioned.fill(child: GlassBackdrop()),
          SafeArea(
            child: ListView(
              padding: const EdgeInsets.fromLTRB(12, 8, 12, 28),
              children: [
                RiseIn(index: n++, child: _playBox()),
                const SizedBox(height: 12),
                RiseIn(index: n++, child: _infoBox()),
                if (_error.isNotEmpty) ...[
                  const SizedBox(height: 12),
                  RiseIn(
                    index: n++,
                    child: GlassBox(
                      blur: 0,
                      radius: 22,
                      padding: const EdgeInsets.all(14),
                      child: Column(
                        children: [
                          Text(_error, textAlign: TextAlign.center),
                          const SizedBox(height: 10),
                          if (_ext != null)
                            NeoPrimaryButton(
                                text: 'Thử lại',
                                height: 36,
                                onTap: () => _load(refresh: true)),
                        ],
                      ),
                    ),
                  ),
                ],
                if (_episodes.isNotEmpty) ...[
                  const SizedBox(height: 16),
                  RiseIn(index: n++, child: _episodeHeader()),
                  const SizedBox(height: 10),
                  RiseIn(index: n++, child: _episodeWrap()),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }

  /// Tiêu đề danh sách tập, ô nhập số tập để nhảy nhanh và nút đảo thứ tự.
  Widget _episodeHeader() {
    final cs = Theme.of(context).colorScheme;
    return Row(
      children: [
        Expanded(
          child: Text('Tập · ${_episodes.length}',
              style:
                  const TextStyle(fontSize: 14, fontWeight: FontWeight.w900)),
        ),
        GlassBox(
          blur: 0,
          width: 128,
          height: 36,
          padding: const EdgeInsets.only(left: 12, right: 2),
          child: Row(
            children: [
              Expanded(
                child: TextField(
                  controller: _jump,
                  keyboardType: TextInputType.number,
                  textInputAction: TextInputAction.go,
                  onSubmitted: (_) => _jumpTo(),
                  style: const TextStyle(
                      fontSize: 13, fontWeight: FontWeight.w800),
                  decoration: InputDecoration(
                    isDense: true,
                    border: InputBorder.none,
                    hintText: 'Số tập',
                    hintStyle: TextStyle(
                        fontSize: 12.5,
                        color: cs.onSurfaceVariant,
                        fontWeight: FontWeight.w500),
                  ),
                ),
              ),
              GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: _jumpTo,
                child: const Padding(
                  padding: EdgeInsets.all(6),
                  child: Icon(Icons.play_arrow_rounded, size: 20),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(width: 8),
        _circle(
            _reverse
                ? Icons.arrow_upward_rounded
                : Icons.arrow_downward_rounded,
            () => setState(() => _reverse = !_reverse),
            size: 34),
      ],
    );
  }

  void _jumpTo() {
    final n = int.tryParse(_jump.text.trim());
    FocusScope.of(context).unfocus();
    if (n == null || n < 1 || n > _episodes.length) {
      showToast(context, 'Nhập số tập từ 1 đến ${_episodes.length}.');
      return;
    }
    _play(n - 1);
  }

  /// Tập 1 đến 5, dấu "...", tập đang xem và vài tập cuối. Bấm "..." để xổ hết.
  Widget _episodeWrap() {
    final total = _episodes.length;
    final show = <int>{};
    if (_allEps || total <= 12) {
      for (var i = 0; i < total; i++) {
        show.add(i);
      }
    } else {
      for (var i = 0; i < 5; i++) {
        show.add(i);
      }
      for (var i = total - 3; i < total; i++) {
        show.add(i);
      }
      if (item.watching && item.episodeIndex >= 0 && item.episodeIndex < total) {
        show.add(item.episodeIndex);
      }
    }
    final order = show.toList()..sort();
    if (_reverse) {
      order.setAll(0, order.reversed.toList());
    }
    final children = <Widget>[];
    for (var k = 0; k < order.length; k++) {
      final i = order[k];
      if (k > 0 && !_allEps) {
        final gap = (order[k] - order[k - 1]).abs();
        if (gap > 1) children.add(_dotsChip());
      }
      children.add(_episodeChip(i));
    }
    if (_allEps && total > 12) {
      children.add(GestureDetector(
        onTap: () => setState(() => _allEps = false),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          decoration: neoRaised(context, radius: 14),
          child: const Text('Thu gọn',
              style: TextStyle(fontSize: 12, fontWeight: FontWeight.w800)),
        ),
      ));
    }
    return AnimatedSize(
      duration: const Duration(milliseconds: 300),
      curve: Curves.easeOutCubic,
      alignment: Alignment.topCenter,
      child: Wrap(spacing: 8, runSpacing: 8, children: children),
    );
  }

  Widget _dotsChip() {
    return GestureDetector(
      onTap: () => setState(() => _allEps = true),
      child: Container(
        constraints: const BoxConstraints(minWidth: 44),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        decoration: neoRaised(context, radius: 14),
        child: const Text('···',
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 14, fontWeight: FontWeight.w900)),
      ),
    );
  }

  Widget _circle(IconData icon, VoidCallback onTap,
      {double size = 38, Color? color}) {
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: GlassBox(
        blur: 0,
        width: size,
        height: size,
        child: Icon(icon,
            size: size * 0.52,
            color: color ?? Theme.of(context).colorScheme.onSurface),
      ),
    );
  }

  /// Ô trên cùng: quay lại, nút phát, yêu thích, tùy chọn phát.
  Widget _playBox() {
    final cs = Theme.of(context).colorScheme;
    final hasProgress = item.watching && _episodes.isNotEmpty;
    final ready = !_loading && _episodes.isNotEmpty;
    final label = !ready
        ? (_loading ? 'Đang tải danh sách tập...' : 'Chưa có tập để phát')
        : (hasProgress
            ? 'Xem tiếp tập ${_targetIndex + 1}'
            : 'Phát từ tập 1');
    return GlassBox(
      blur: 0,
      radius: 26,
      padding: const EdgeInsets.all(10),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              _circle(Icons.arrow_back_ios_new_rounded,
                  () => Navigator.of(context).pop(),
                  size: 40),
              const SizedBox(width: 10),
              Expanded(
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTapUp: ready
                      ? (d) => _play(_targetIndex, from: d.globalPosition)
                      : null,
                  child: GlassBox(
                    blur: 0,
                    height: 46,
                    tint: ready ? const Color(0xFFFFD66B) : null,
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(Icons.play_arrow_rounded,
                            size: 24,
                            color: ready
                                ? const Color(0xFF17130F)
                                : cs.onSurfaceVariant),
                        const SizedBox(width: 6),
                        Flexible(
                          child: Text(label,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                  fontSize: 14,
                                  fontWeight: FontWeight.w900,
                                  color: ready
                                      ? const Color(0xFF17130F)
                                      : cs.onSurfaceVariant)),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 10),
              _circle(
                item.favorite ? Icons.star_rounded : Icons.star_outline_rounded,
                () => _store.toggleFavorite(item),
                size: 40,
                color: item.favorite ? AppColors.amberGold : null,
              ),
            ],
          ),
          if (item.watching && item.episodeCount > 0) ...[
            const SizedBox(height: 10),
            Row(
              children: [
                Expanded(child: ProgressStrip(item.epProgress, height: 6)),
                const SizedBox(width: 8),
                Text('${item.episodeIndex + 1}/${item.episodeCount}',
                    style: const TextStyle(
                        fontSize: 11.5, fontWeight: FontWeight.w800)),
              ],
            ),
          ],
          AnimatedSize(
            duration: const Duration(milliseconds: 260),
            curve: Curves.easeOutCubic,
            alignment: Alignment.topCenter,
            child: (_options.isEmpty && !_optionsLoading)
                ? const SizedBox(width: double.infinity)
                : Padding(
                    padding: const EdgeInsets.only(top: 10),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Text('Tùy chọn phát',
                                style: TextStyle(
                                    fontSize: 11,
                                    fontWeight: FontWeight.w800,
                                    color: cs.onSurfaceVariant)),
                            if (_optionsLoading) ...[
                              const SizedBox(width: 8),
                              const SizedBox(
                                  width: 10,
                                  height: 10,
                                  child: CircularProgressIndicator(
                                      strokeWidth: 1.6)),
                            ],
                          ],
                        ),
                        const SizedBox(height: 6),
                        Wrap(
                          spacing: 6,
                          runSpacing: 6,
                          children: [
                            if (_options.isNotEmpty)
                              _optionChip('Mặc định', ''),
                            for (final o in _options) _optionChip(o, o),
                          ],
                        ),
                      ],
                    ),
                  ),
          ),
        ],
      ),
    );
  }

  Widget _optionChip(String label, String value) {
    final selected = _pick == value;
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: () => setState(() => _pick = value),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 220),
        padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 6),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(99),
          color: selected
              ? const Color(0xFFFFD66B).withValues(alpha: 0.9)
              : Colors.white.withValues(alpha: 0.3),
          border: Border.all(
              color: Colors.white.withValues(alpha: selected ? 0.95 : 0.55)),
        ),
        child: Text(label,
            style: TextStyle(
                fontSize: 11.5,
                fontWeight: FontWeight.w800,
                color: selected
                    ? const Color(0xFF17130F)
                    : Theme.of(context).colorScheme.onSurface)),
      ),
    );
  }

  /// Ô kính chứa bìa, tên, thông tin và mô tả.
  Widget _infoBox() {
    final cs = Theme.of(context).colorScheme;
    final count = _episodes.isEmpty
        ? (item.episodeCount > 0 ? '${item.episodeCount} tập' : '')
        : '${_episodes.length} tập';
    return GlassBox(
      blur: 0,
      radius: 26,
      padding: const EdgeInsets.all(12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              CoverImage(item.cover,
                  referer: _ext?.site ?? '', width: 92, height: 132, radius: 16),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(item.title,
                        style: const TextStyle(
                            fontSize: 16, fontWeight: FontWeight.w900)),
                    const SizedBox(height: 4),
                    if (item.info.isNotEmpty)
                      Text(item.info,
                          maxLines: 4,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                              fontSize: 12, color: cs.onSurfaceVariant)),
                    const SizedBox(height: 4),
                    if (count.isNotEmpty)
                      Text(count,
                          style: const TextStyle(
                              fontWeight: FontWeight.w800, fontSize: 12.5)),
                    Text(_ext?.name ?? kExpiredSource,
                        style: TextStyle(
                            fontSize: 11.5, color: cs.onSurfaceVariant)),
                  ],
                ),
              ),
            ],
          ),
          if (item.description.isNotEmpty) ...[
            const SizedBox(height: 10),
            GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: () => setState(() => _descOpen = !_descOpen),
              child: AnimatedSize(
                duration: const Duration(milliseconds: 240),
                curve: Curves.easeOutCubic,
                alignment: Alignment.topCenter,
                child: Text(item.description,
                    maxLines: _descOpen ? null : 4,
                    overflow: _descOpen ? null : TextOverflow.ellipsis,
                    style: const TextStyle(height: 1.4, fontSize: 13)),
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _episodeChip(int index) {
    final e = _episodes[index];
    final done = item.done.contains(index);
    final current = item.watching && item.episodeIndex == index;
    return GestureDetector(
      onTapUp: (d) => _play(index, from: d.globalPosition),
      child: Container(
        constraints: const BoxConstraints(minWidth: 50),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        decoration: neoRaised(context,
            radius: 14, color: current ? AppColors.amberGold : null),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (done)
              const Padding(
                padding: EdgeInsets.only(right: 4),
                child: Icon(Icons.check_rounded,
                    size: 14, color: AppColors.emeraldGreen),
              ),
            Text(shortEpisode(e.title.isEmpty ? '${index + 1}' : e.title),
                style: TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w800,
                    color: current ? const Color(0xFF17130F) : null)),
          ],
        ),
      ),
    );
  }
}
