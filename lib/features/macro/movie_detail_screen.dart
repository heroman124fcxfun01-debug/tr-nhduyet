import 'package:flutter/material.dart';

import '../../core/theme/app_colors.dart';
import '../../core/theme/app_theme.dart';
import '../../core/widgets/neo_components.dart';
import '../../core/widgets/neo_controls.dart';
import 'macro_models.dart';
import 'macro_store.dart';
import 'macro_widgets.dart';
import 'player_screen.dart';

/// Chi tiết một phim: ảnh bìa, mô tả, nút xem tiếp, lưới tập.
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
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = '$e';
      });
      await _store.markLink(item, lost: true);
    }
  }

  void _play(int index) async {
    final ext = _ext;
    if (ext == null || _episodes.isEmpty) return;
    final resume = index == item.episodeIndex && !item.done.contains(index);
    await Navigator.of(context).push(MaterialPageRoute<void>(
      builder: (_) => PlayerScreen(
        item: item,
        ext: ext,
        episodes: _episodes,
        index: index,
        resume: resume,
      ),
    ));
    if (mounted) setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final eps = _reverse ? _episodes.reversed.toList() : _episodes;
    final hasProgress = item.watching && _episodes.isNotEmpty;
    return Scaffold(
      body: SafeArea(
        child: Column(
          children: [
            MacroHeader(
              title: item.title,
              actions: [
                NeoCircleIconButton(
                  size: 36,
                  highlighted: item.favorite,
                  onTap: () => _store.toggleFavorite(item),
                  child: Icon(
                      item.favorite ? Icons.star_rounded : Icons.star_outline_rounded,
                      size: 20),
                ),
              ],
            ),
            Expanded(
              child: ListView(
                padding: const EdgeInsets.fromLTRB(14, 4, 14, 24),
                children: [
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      CoverImage(item.cover,
                          referer: _ext?.site ?? '', width: 110, height: 156, radius: 12),
                      const SizedBox(width: 14),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(item.title,
                                style: const TextStyle(
                                    fontSize: 17, fontWeight: FontWeight.w900)),
                            const SizedBox(height: 6),
                            if (item.info.isNotEmpty)
                              Text(item.info,
                                  maxLines: 6,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                      fontSize: 12.5, color: cs.onSurfaceVariant)),
                            const SizedBox(height: 6),
                            Text(
                                _episodes.isEmpty
                                    ? (item.episodeCount > 0
                                        ? '${item.episodeCount} tập'
                                        : '')
                                    : '${_episodes.length} tập',
                                style: const TextStyle(
                                    fontWeight: FontWeight.w800, fontSize: 13)),
                            Text(_ext?.name ?? kExpiredSource,
                                style: TextStyle(
                                    fontSize: 12, color: cs.onSurfaceVariant)),
                          ],
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 14),
                  if (_loading)
                    const Padding(
                      padding: EdgeInsets.symmetric(vertical: 16),
                      child: Center(child: CircularProgressIndicator()),
                    )
                  else if (_error.isNotEmpty)
                    Container(
                      padding: const EdgeInsets.all(14),
                      decoration: neoRaised(context, radius: 14),
                      child: Column(
                        children: [
                          Text(_error, textAlign: TextAlign.center),
                          const SizedBox(height: 10),
                          if (_ext != null)
                            NeoPrimaryButton(
                                text: 'Thử lại',
                                height: 38,
                                onTap: () => _load(refresh: true)),
                        ],
                      ),
                    )
                  else ...[
                    Row(
                      children: [
                        Expanded(
                          child: NeoPrimaryButton(
                            text: hasProgress
                                ? 'Xem tiếp tập ${item.episodeIndex + 1}'
                                : 'Xem từ đầu',
                            leadingIcon: const Icon(Icons.play_arrow_rounded, color: Colors.white, size: 20),
                            onTap: () => _play(hasProgress
                                ? item.episodeIndex.clamp(0, _episodes.length - 1).toInt()
                                : 0),
                          ),
                        ),
                      ],
                    ),
                    if (item.watching) ...[
                      const SizedBox(height: 10),
                      ProgressStrip(item.progress),
                    ],
                  ],
                  if (item.description.isNotEmpty) ...[
                    const SizedBox(height: 16),
                    GestureDetector(
                      onTap: () => setState(() => _descOpen = !_descOpen),
                      child: Text(item.description,
                          maxLines: _descOpen ? null : 4,
                          overflow: _descOpen ? null : TextOverflow.ellipsis,
                          style: const TextStyle(height: 1.4, fontSize: 13.5)),
                    ),
                  ],
                  if (_episodes.isNotEmpty) ...[
                    const SizedBox(height: 18),
                    Row(
                      children: [
                        const Expanded(
                          child: Text('Danh sách tập',
                              style: TextStyle(
                                  fontSize: 15, fontWeight: FontWeight.w900)),
                        ),
                        NeoCircleIconButton(
                          size: 32,
                          onTap: () => setState(() => _reverse = !_reverse),
                          child: Icon(
                              _reverse
                                  ? Icons.arrow_upward_rounded
                                  : Icons.arrow_downward_rounded,
                              size: 16),
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    Wrap(
                      spacing: 8,
                      runSpacing: 10,
                      children: [
                        for (final e in eps) _episodeChip(e),
                      ],
                    ),
                  ],
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _episodeChip(Episode e) {
    final index = _episodes.indexOf(e);
    final done = item.done.contains(index);
    final current = item.watching && item.episodeIndex == index;
    return GestureDetector(
      onTap: () => _play(index),
      child: Container(
        constraints: const BoxConstraints(minWidth: 52),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
        decoration: neoRaised(context,
            radius: 12,
            color: current
                ? AppColors.amberGold
                : done
                    ? context.neo.secondaryPaper
                    : null),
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
                    fontSize: 13,
                    fontWeight: FontWeight.w800,
                    color: current ? AppColors.neoInkLight : null)),
          ],
        ),
      ),
    );
  }
}
