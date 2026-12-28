/// Đổi ảnh bìa hàng loạt: chọn nhiều mục rồi đặt một lượt.
library;

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:phosphor_flutter/phosphor_flutter.dart';

import '../theme/lux.dart';
import 'cover_art.dart';
import 'lumia_dots.dart';
import 'lux_widgets.dart';

/// Một mục trong bảng đổi bìa hàng loạt.
class CoverTarget {
  const CoverTarget(
      {required this.name, required this.preview, required this.apply, this.original, this.images});

  final String name;

  /// Bìa đang dùng.
  final Widget Function() preview;

  /// Ảnh gốc, để các mẫu phủ vẽ thử lên.
  final Widget Function()? original;

  /// Ảnh của các mục trong bộ (để ghép).
  final List<Widget> Function()? images;

  /// '' = bìa gốc, 't:n' / 'o:n' / 'c:n' = mẫu, 'f:<đường dẫn>' = ảnh đã chép vào app cho riêng mục này.
  final Future<void> Function(String cover) apply;
}

/// Mở bảng đổi bìa cho [targets]. Ảnh lấy từ máy được chép vào thư mục [folder].
Future<void> showBatchCover(
  BuildContext context, {
  required List<CoverTarget> targets,
  required String folder,
  double aspect = 2 / 3,
}) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    builder: (_) => _BatchCover(targets: targets, folder: folder, aspect: aspect),
  );
}

class _BatchCover extends StatefulWidget {
  const _BatchCover({required this.targets, required this.folder, required this.aspect});

  final List<CoverTarget> targets;
  final String folder;
  final double aspect;

  @override
  State<_BatchCover> createState() => _BatchCoverState();
}

class _BatchCoverState extends State<_BatchCover> {
  late final Set<int> _picked = {for (var i = 0; i < widget.targets.length; i++) i};
  bool _busy = false;
  String _note = '';

  bool get _all => _picked.length == widget.targets.length;

  /// Đặt bìa cho các mục đang chọn; [code] nhận số thứ tự trong nhóm được chọn và mục đó.
  Future<void> _applyEach(Future<String> Function(int n, CoverTarget t) code) async {
    final chosen = _picked.toList()..sort();
    setState(() {
      _busy = true;
      _note = '';
    });
    var done = 0;
    for (var n = 0; n < chosen.length; n++) {
      try {
        final t = widget.targets[chosen[n]];
        await t.apply(await code(n, t));
        done++;
      } catch (_) {}
    }
    if (!mounted) return;
    setState(() {
      _busy = false;
      _note = done == chosen.length ? 'Đã đổi $done bìa.' : 'Đổi được $done/${chosen.length} bìa.';
    });
  }

  /// Chọn một hay nhiều ảnh; ít ảnh hơn số mục thì quay vòng lại từ ảnh đầu.
  Future<void> _fromDevice() async {
    final res = await FilePicker.platform.pickFiles(type: FileType.image, allowMultiple: true, compressionQuality: 0);
    final paths = [for (final f in res?.files ?? const <PlatformFile>[]) if (f.path != null) f.path!];
    if (paths.isEmpty || !mounted) return;
    await _applyEach((n, _) => copyCoverImage(widget.folder, paths[n % paths.length]));
  }

  Future<void> _oneTemplate() async {
    final first = widget.targets[(_picked.toList()..sort()).first];
    final r = await showCoverPicker(context,
        original: first.original?.call(),
        images: first.images?.call() ?? const [],
        aspect: widget.aspect,
        current: '-');
    if (r == null || !mounted) return;
    if (r == 'import') return _fromDevice();
    await _applyEach((_, __) async => r);
  }

  /// Mỗi mục một kiểu khác nhau dựng từ ảnh của chính nó.
  Future<void> _randomOwn() {
    final one = [for (var i = 0; i < CoverTemplate.overlayCount; i++) 'o:$i']..shuffle();
    final many = [...one, for (var i = 0; i < CoverTemplate.collageCount; i++) 'c:$i']..shuffle();
    return _applyEach((n, t) async {
      final pool = (t.images?.call().length ?? 0) > 1 ? many : one;
      return pool[n % pool.length];
    });
  }

  /// Mỗi mục một mẫu màu khác nhau.
  Future<void> _randomColor() {
    final pool = [for (var i = 0; i < CoverTemplate.plainCount; i++) 't:$i']..shuffle();
    return _applyEach((n, _) async => pool[n % pool.length]);
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final off = _busy || _picked.isEmpty;
    Widget action(String label, PhosphorDuotoneIconData icon, VoidCallback run, {bool black = false}) => Opacity(
          opacity: off ? 0.45 : 1,
          child: LuxButton(label: label, icon: icon, black: black, height: 40, onTap: off ? () {} : run),
        );
    return SafeArea(
      child: SizedBox(
        height: MediaQuery.sizeOf(context).height * 0.84,
        child: Column(children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 14, 8, 6),
            child: Row(children: [
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  const Text('Đổi ảnh bìa hàng loạt', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w900)),
                  Text(_note.isNotEmpty ? _note : 'Đã chọn ${_picked.length}/${widget.targets.length}',
                      style: TextStyle(fontSize: 12.5, color: cs.onSurfaceVariant)),
                ]),
              ),
              TextButton(
                onPressed: _busy
                    ? null
                    : () => setState(() {
                          _note = '';
                          if (_all) {
                            _picked.clear();
                          } else {
                            _picked.addAll([for (var i = 0; i < widget.targets.length; i++) i]);
                          }
                        }),
                child: Text(_all ? 'Bỏ chọn hết' : 'Chọn hết'),
              ),
            ]),
          ),
          Expanded(
            child: LayoutBuilder(builder: (context, box) => GridView.builder(
              padding: const EdgeInsets.fromLTRB(14, 4, 14, 8),
              // Ô cao theo tỷ lệ bìa (bài nhạc vuông, phim và video dọc) cộng 2 dòng tên.
              gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                  crossAxisCount: 3,
                  mainAxisSpacing: 10,
                  crossAxisSpacing: 10,
                  mainAxisExtent: (box.maxWidth - 48) / 3 / widget.aspect +
                      MediaQuery.textScalerOf(context).scale(30) +
                      6),
              itemCount: widget.targets.length,
              itemBuilder: (_, i) {
                final t = widget.targets[i];
                final on = _picked.contains(i);
                return GestureDetector(
                  onTap: _busy
                      ? null
                      : () => setState(() {
                            _note = '';
                            on ? _picked.remove(i) : _picked.add(i);
                          }),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                    Expanded(
                      child: Container(
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(color: on ? Lux.thread : Colors.transparent, width: 3),
                        ),
                        child: Stack(fit: StackFit.expand, children: [
                          ClipRRect(borderRadius: BorderRadius.circular(9), child: t.preview()),
                          Positioned(
                            left: 5,
                            top: 5,
                            child: Container(
                              width: 22,
                              height: 22,
                              decoration: BoxDecoration(
                                shape: BoxShape.circle,
                                color: on ? Lux.thread : Colors.black45,
                                border: Border.all(color: Colors.white, width: 1.5),
                              ),
                              child: on
                                  ? const PhosphorIcon(PhosphorIconsDuotone.check, size: 14, color: Colors.white)
                                  : null,
                            ),
                          ),
                        ]),
                      ),
                    ),
                    const SizedBox(height: 4),
                    // Cao cố định để tên 1 dòng hay 2 dòng thì ô ảnh vẫn bằng nhau, không hở đáy.
                    SizedBox(
                      height: MediaQuery.textScalerOf(context).scale(30),
                      child: Text(t.name,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          textAlign: TextAlign.center,
                          style: const TextStyle(fontSize: 11.5, height: 1.2, fontWeight: FontWeight.w700)),
                    ),
                  ]),
                );
              },
            )),
          ),
          if (_busy)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: LumiaDots(color: cs.onSurface, dot: 5, width: 140),
            ),
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
            child: Wrap(alignment: WrapAlignment.center, spacing: 8, runSpacing: 8, children: [
              action('Ảnh từ máy', PhosphorIconsDuotone.images, _fromDevice, black: true),
              action('Một mẫu chung', PhosphorIconsDuotone.sparkle, _oneTemplate),
              action('Ngẫu nhiên từ ảnh', PhosphorIconsDuotone.shuffle, _randomOwn),
              action('Màu ngẫu nhiên', PhosphorIconsDuotone.palette, _randomColor),
              action('Bìa gốc', PhosphorIconsDuotone.arrowCounterClockwise, () => _applyEach((_, __) async => '')),
            ]),
          ),
        ]),
      ),
    );
  }
}
