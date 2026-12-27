/// Bình luận YouTube hiện ngay trong app (chỉ để đọc), lấy bằng NewPipeExtractor [KOTLIN-IOS-8].
library;

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:phosphor_flutter/phosphor_flutter.dart';

import '../../../core/theme/lux.dart';

const MethodChannel _data = MethodChannel('cubix/newpipe'); // [KOTLIN-IOS-8]

/// Mở bảng bình luận của video [url]. [height] là chiều cao bảng (mặc định ba phần tư màn hình).
Future<void> showYtComments(BuildContext context,
    {required String url, ThemeData? theme, Color? color, double? height}) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    barrierColor: Colors.black.withValues(alpha: 0.2),
    builder: (ctx) {
      final t = theme ?? Theme.of(context);
      return Theme(
        data: t,
        child: _Comments(
          url: url,
          color: (color ?? t.colorScheme.surface).withValues(alpha: 1),
          height: height ?? MediaQuery.sizeOf(ctx).height * 0.74,
        ),
      );
    },
  );
}

class _C {
  _C(Map m)
      : id = m['id'] as String? ?? '',
        name = m['name'] as String? ?? '',
        avatar = m['avatar'] as String? ?? '',
        text = m['text'] as String? ?? '',
        date = m['date'] as String? ?? '',
        likes = m['likes'] as String? ?? '',
        pinned = m['pinned'] == true,
        replies = (m['replies'] as num?)?.toInt() ?? -1;

  final String id, name, avatar, text, date, likes;
  final bool pinned;

  /// Số câu trả lời (-1 = không có).
  final int replies;

  final List<_C> shown = [];
  bool open = false, loading = false, more = false, full = false;
}

class _Comments extends StatefulWidget {
  const _Comments({required this.url, required this.color, required this.height});
  final String url;
  final Color color;
  final double height;

  @override
  State<_Comments> createState() => _CommentsState();
}

class _CommentsState extends State<_Comments> {
  final ScrollController _sc = ScrollController();
  final List<_C> _items = [];
  bool _busy = false;
  bool _more = false;
  bool _disabled = false;
  int _count = -1;
  String _err = '';

  @override
  void initState() {
    super.initState();
    _sc.addListener(() {
      if (_sc.position.pixels > _sc.position.maxScrollExtent - 600) unawaited(_load(next: true));
    });
    unawaited(_load());
  }

  @override
  void dispose() {
    _sc.dispose();
    super.dispose();
  }

  Future<void> _load({bool next = false}) async {
    if (_busy || (next && (!_more || _err.isNotEmpty))) return;
    setState(() {
      _busy = true;
      _err = '';
    });
    try {
      final m = await _data
          .invokeMapMethod<String, dynamic>(next ? 'moreComments' : 'comments', {'query': widget.url})
          .timeout(const Duration(seconds: 45));
      if (!mounted) return;
      setState(() {
        _items.addAll([for (final x in (m?['items'] as List? ?? const [])) _C(x as Map)]);
        _more = m?['more'] == true;
        if (!next) {
          _disabled = m?['disabled'] == true;
          _count = (m?['count'] as num?)?.toInt() ?? -1;
        }
      });
    } catch (e) {
      final why = e is PlatformException ? (e.message ?? '$e') : '$e';
      if (mounted) setState(() => _err = 'Không tải được bình luận. $why');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _replies(_C c) async {
    if (c.loading) return;
    setState(() {
      c.loading = true;
      c.open = true;
    });
    try {
      final m = await _data
          .invokeMapMethod<String, dynamic>('replies', {'query': widget.url, 'id': c.id})
          .timeout(const Duration(seconds: 45));
      c.shown.addAll([for (final x in (m?['items'] as List? ?? const [])) _C(x as Map)]);
      c.more = m?['more'] == true;
    } catch (_) {
      if (c.shown.isEmpty) c.open = false; // bấm lại để thử
    } finally {
      if (mounted) setState(() => c.loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Container(
      height: widget.height,
      decoration: BoxDecoration(
        color: widget.color,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(20)),
        border: Border.all(color: Lux.thread.withValues(alpha: 0.5)),
      ),
      child: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 6, 6, 0),
            child: Row(
              children: [
                Text(_count > 0 ? 'Bình luận · $_count' : 'Bình luận',
                    style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800, color: cs.onSurface)),
                const Spacer(),
                IconButton(
                  tooltip: 'Đóng bình luận',
                  onPressed: () => Navigator.of(context).pop(),
                  icon: PhosphorIcon(PhosphorIconsDuotone.x, size: 22, color: cs.onSurface),
                ),
              ],
            ),
          ),
          Divider(height: 1, color: cs.onSurface.withValues(alpha: 0.12)),
          Expanded(child: _body(cs)),
        ],
      ),
    );
  }

  Widget _body(ColorScheme cs) {
    Widget note(String text, {Widget? action}) => Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(text, textAlign: TextAlign.center, style: TextStyle(color: cs.onSurfaceVariant)),
                if (action != null) action,
              ],
            ),
          ),
        );

    if (_items.isEmpty) {
      if (_busy) return const Center(child: CircularProgressIndicator(strokeWidth: 3));
      if (_err.isNotEmpty) {
        return note(_err, action: TextButton(onPressed: () => unawaited(_load()), child: const Text('Thử lại')));
      }
      return note(_disabled ? 'Người đăng đã tắt bình luận.' : 'Chưa có bình luận nào.');
    }
    return ListView.builder(
      controller: _sc,
      padding: EdgeInsets.fromLTRB(14, 6, 14, MediaQuery.paddingOf(context).bottom + 14),
      itemCount: _items.length + 1,
      itemBuilder: (context, i) {
        if (i == _items.length) {
          if (_busy) {
            return const Padding(
                padding: EdgeInsets.all(14), child: Center(child: CircularProgressIndicator(strokeWidth: 2)));
          }
          if (_more) {
            return TextButton(
                onPressed: () {
                  _err = '';
                  unawaited(_load(next: true));
                },
                child: const Text('Xem thêm bình luận'));
          }
          return const SizedBox.shrink();
        }
        final c = _items[i];
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _tile(c, cs, 32),
            if (c.replies >= 0)
              Padding(
                padding: const EdgeInsets.only(left: 42),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if (!c.open)
                      TextButton(
                          onPressed: () => unawaited(_replies(c)),
                          child: Text(c.replies > 0 ? '${c.replies} câu trả lời' : 'Xem câu trả lời')),
                    if (c.open) ...[
                      for (final r in c.shown) _tile(r, cs, 24),
                      if (c.loading)
                        const Padding(
                            padding: EdgeInsets.all(8),
                            child: SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2)))
                      else if (c.more)
                        TextButton(
                            onPressed: () => unawaited(_replies(c)), child: const Text('Xem thêm câu trả lời')),
                    ],
                  ],
                ),
              ),
          ],
        );
      },
    );
  }

  Widget _tile(_C c, ColorScheme cs, double size) {
    final head = [c.name, c.date].where((s) => s.isNotEmpty).join(' · ');
    final blank = CircleAvatar(
        radius: size / 2,
        backgroundColor: cs.onSurface.withValues(alpha: 0.12),
        child: PhosphorIcon(PhosphorIconsDuotone.user, size: size * 0.6, color: cs.onSurfaceVariant));
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          ClipOval(
            child: c.avatar.isEmpty
                ? blank
                : Image.network(c.avatar,
                    width: size,
                    height: size,
                    cacheWidth: (size * 3).round(),
                    fit: BoxFit.cover,
                    errorBuilder: (_, __, ___) => blank),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (c.pinned)
                  Text('Đã ghim', style: TextStyle(fontSize: 11.5, color: cs.primary, fontWeight: FontWeight.w700)),
                Text(head, style: TextStyle(fontSize: 12, color: cs.onSurfaceVariant)),
                const SizedBox(height: 3),
                GestureDetector(
                  onTap: () => setState(() => c.full = !c.full),
                  child: Text(c.text,
                      maxLines: c.full ? null : 5,
                      overflow: c.full ? null : TextOverflow.ellipsis,
                      style: TextStyle(fontSize: 14, height: 1.35, color: cs.onSurface)),
                ),
                if (c.likes.isNotEmpty && c.likes != '0')
                  Padding(
                    padding: const EdgeInsets.only(top: 4),
                    child: Row(
                      children: [
                        PhosphorIcon(PhosphorIconsDuotone.thumbsUp, size: 14, color: cs.onSurfaceVariant),
                        const SizedBox(width: 4),
                        Text(c.likes, style: TextStyle(fontSize: 12, color: cs.onSurfaceVariant)),
                      ],
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
