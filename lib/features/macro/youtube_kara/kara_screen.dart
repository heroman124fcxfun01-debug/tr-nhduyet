import 'package:flutter/material.dart';
import 'package:phosphor_flutter/phosphor_flutter.dart';

import '../../../core/widgets/cat_route.dart';
import 'kara_feed.dart';
import 'kara_models.dart';
import 'kara_player.dart';

/// YouTube + lời bài hát: tìm kiếm và trang chủ do app tự vẽ, bấm vào thì phát bằng trang YouTube thật
/// kèm lời chạy theo video.
class KaraScreen extends StatefulWidget {
  const KaraScreen({super.key});

  @override
  State<KaraScreen> createState() => _KaraScreenState();
}

class _KaraScreenState extends State<KaraScreen> {
  static const _chips = ['Karaoke', 'Nhạc trẻ', 'Bolero', 'Nhạc không lời'];

  final TextEditingController _q = TextEditingController();
  final FocusNode _focus = FocusNode();
  final ScrollController _sc = ScrollController();

  List<KVideo> _items = const [];
  String _next = '';
  String _query = ''; // rỗng: đang xem trang chủ
  bool _loading = false;
  bool _more = false;
  String? _error;
  int _gen = 0;

  @override
  void initState() {
    super.initState();
    _sc.addListener(_onScroll);
    _load('');
  }

  @override
  void dispose() {
    _sc.dispose();
    _q.dispose();
    _focus.dispose();
    super.dispose();
  }

  void _onScroll() {
    if (!_sc.hasClients) return;
    final p = _sc.position;
    if (p.pixels > p.maxScrollExtent - 600) _loadMore();
  }

  Future<void> _load(String q) async {
    final gen = ++_gen;
    setState(() {
      _query = q;
      _loading = true;
      _error = null;
      _items = const [];
      _next = '';
    });
    try {
      final page = q.isEmpty ? await KaraFeed.i.home() : await KaraFeed.i.search(q);
      if (!mounted || gen != _gen) return;
      setState(() {
        _items = page.items;
        _next = page.next;
        _loading = false;
      });
    } catch (e) {
      if (!mounted || gen != _gen) return;
      setState(() {
        _loading = false;
        _error = KaraFeed.friendly(e);
      });
    }
  }

  Future<void> _loadMore() async {
    if (_more || _loading || _next.isEmpty) return;
    final gen = _gen;
    _more = true;
    try {
      final page = _query.isEmpty
          ? await KaraFeed.i.home(token: _next)
          : await KaraFeed.i.search(_query, token: _next);
      if (!mounted || gen != _gen) return;
      final have = _items.map((e) => e.id).toSet();
      setState(() {
        _items = [..._items, ...page.items.where((e) => !have.contains(e.id))];
        _next = page.next;
      });
    } catch (_) {
      // lỗi khi tải thêm: giữ nguyên danh sách, lần cuộn sau thử lại
    } finally {
      _more = false;
    }
  }

  void _submit(String text) {
    final t = text.trim();
    _focus.unfocus();
    _load(t);
  }

  void _open(KVideo v) {
    Navigator.of(context).push(lumiaRoute<void>((_) => KaraPlayer(video: v)));
  }

  Widget _card(KVideo v) {
    final sub = [v.author, v.views, v.pub].where((e) => e.isNotEmpty).join(' · ');
    return InkWell(
      key: ValueKey(v.id),
      onTap: () => _open(v),
      child: Padding(
        padding: const EdgeInsets.only(bottom: 18),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            AspectRatio(
              aspectRatio: 16 / 9,
              child: Stack(
                fit: StackFit.expand,
                children: [
                  Image.network(
                    v.thumb,
                    fit: BoxFit.cover,
                    cacheWidth: 720,
                    gaplessPlayback: true,
                    errorBuilder: (_, __, ___) => const ColoredBox(color: Color(0xFF222222)),
                  ),
                  if (v.dur.isNotEmpty || v.live)
                    Positioned(
                      right: 8,
                      bottom: 8,
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                        decoration: BoxDecoration(
                          color: v.live ? const Color(0xFFD32F2F) : const Color(0xCC000000),
                          borderRadius: BorderRadius.circular(4),
                        ),
                        child: Text(v.live ? 'TRỰC TIẾP' : v.dur,
                            style: const TextStyle(color: Colors.white, fontSize: 12)),
                      ),
                    ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(14, 10, 14, 0),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(v.title,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                          color: Colors.white, fontSize: 15, fontWeight: FontWeight.w600)),
                  if (sub.isNotEmpty) ...[
                    const SizedBox(height: 4),
                    Text(sub,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(color: Color(0xFFAAAAAA), fontSize: 13)),
                  ],
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _body() {
    if (_loading) {
      return const Center(
          key: ValueKey('loading'), child: CircularProgressIndicator(color: Colors.white));
    }
    if (_error != null) {
      return Center(
        key: const ValueKey('error'),
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(_error!,
                  textAlign: TextAlign.center, style: const TextStyle(color: Colors.white)),
              const SizedBox(height: 12),
              FilledButton(onPressed: () => _load(_query), child: const Text('Thử lại')),
            ],
          ),
        ),
      );
    }
    if (_items.isEmpty) {
      return const Center(
          key: ValueKey('empty'),
          child: Text('Không có kết quả.', style: TextStyle(color: Color(0xFFAAAAAA))));
    }
    return ListView.builder(
      key: const ValueKey('list'),
      controller: _sc,
      keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
      padding: const EdgeInsets.only(top: 4, bottom: 24),
      itemCount: _items.length,
      itemBuilder: (context, i) => _card(_items[i]),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFF0F0F0F),
      body: SafeArea(
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(4, 6, 12, 6),
              child: Row(
                children: [
                  IconButton(
                    color: Colors.white,
                    onPressed: () => Navigator.of(context).maybePop(),
                    icon: const PhosphorIcon(PhosphorIconsDuotone.arrowLeft),
                  ),
                  Expanded(
                    child: TextField(
                      controller: _q,
                      focusNode: _focus,
                      textInputAction: TextInputAction.search,
                      style: const TextStyle(color: Colors.white, fontSize: 16),
                      cursorColor: Colors.white,
                      onSubmitted: _submit,
                      decoration: InputDecoration(
                        hintText: 'Tìm bài hát, karaoke…',
                        hintStyle: const TextStyle(color: Color(0xFF888888)),
                        filled: true,
                        fillColor: const Color(0xFF272727),
                        isDense: true,
                        contentPadding:
                            const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(24),
                          borderSide: BorderSide.none,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
            SizedBox(
              height: 40,
              child: ListView(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.symmetric(horizontal: 12),
                children: [
                  Padding(
                    padding: const EdgeInsets.only(right: 8),
                    child: ChoiceChip(
                      label: const Text('Trang chủ'),
                      selected: _query.isEmpty,
                      onSelected: (_) {
                        _q.clear();
                        _load('');
                      },
                    ),
                  ),
                  for (final c in _chips)
                    Padding(
                      padding: const EdgeInsets.only(right: 8),
                      child: ChoiceChip(
                        label: Text(c),
                        selected: _query == c,
                        onSelected: (_) {
                          _q.text = c;
                          _submit(c);
                        },
                      ),
                    ),
                ],
              ),
            ),
            Expanded(child: _body()),
          ],
        ),
      ),
    );
  }
}
