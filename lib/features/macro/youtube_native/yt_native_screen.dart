import 'dart:async';

import 'package:flutter/material.dart';

import '../../../core/widgets/cat_route.dart';
import 'yt_native_player.dart';
import 'yt_native_service.dart';

/// Màn YouTube bản thử: tìm kiếm và phát bằng danh sách/trình phát gốc, không dùng WebView.
class YtNativeScreen extends StatefulWidget {
  const YtNativeScreen({super.key});

  @override
  State<YtNativeScreen> createState() => _YtNativeScreenState();
}

class _YtNativeScreenState extends State<YtNativeScreen> {
  final TextEditingController _q = TextEditingController();
  final FocusNode _focus = FocusNode();
  Timer? _debounce;
  List<YtResult> _results = const [];
  List<String> _suggest = const [];
  bool _loading = false;
  bool _searched = false;
  String? _error;
  int _gen = 0;

  @override
  void dispose() {
    _debounce?.cancel();
    _q.dispose();
    _focus.dispose();
    super.dispose();
  }

  void _onChanged(String text) {
    _debounce?.cancel();
    final t = text.trim();
    if (t.isEmpty) {
      setState(() => _suggest = const []);
      return;
    }
    _debounce = Timer(const Duration(milliseconds: 280), () async {
      final list = await YtNativeService.i.suggestions(t);
      if (!mounted || _q.text.trim() != t) return;
      setState(() => _suggest = list);
    });
  }

  Future<void> _submit(String text) async {
    final t = text.trim();
    if (t.isEmpty) return;
    _debounce?.cancel();
    _focus.unfocus();
    final gen = ++_gen;
    setState(() {
      _q.text = t;
      _suggest = const [];
      _loading = true;
      _searched = true;
      _error = null;
    });
    try {
      final list = await YtNativeService.i.search(t);
      if (!mounted || gen != _gen) return;
      setState(() {
        _results = list;
        _loading = false;
      });
    } catch (e) {
      if (!mounted || gen != _gen) return;
      setState(() {
        _loading = false;
        _error = 'Không tìm được: $e';
      });
    }
  }

  void _open(YtResult r) {
    Navigator.of(context).push(lumiaRoute<void>((_) => YtNativePlayer(video: r)));
  }

  Widget _card(YtResult r) {
    final d = r.duration;
    return InkWell(
      key: ValueKey(r.id),
      onTap: () => _open(r),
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
                    r.thumb,
                    fit: BoxFit.cover,
                    cacheWidth: 720,
                    errorBuilder: (_, __, ___) => const ColoredBox(color: Color(0xFF222222)),
                  ),
                  Positioned(
                    right: 8,
                    bottom: 8,
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                      decoration: BoxDecoration(
                        color: r.live ? const Color(0xFFD32F2F) : const Color(0xCC000000),
                        borderRadius: BorderRadius.circular(4),
                      ),
                      child: Text(
                        r.live ? 'TRỰC TIẾP' : (d == null ? '' : ytFmtDuration(d)),
                        style: const TextStyle(color: Colors.white, fontSize: 12),
                      ),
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
                  Text(r.title,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                          color: Colors.white, fontSize: 15, fontWeight: FontWeight.w600)),
                  const SizedBox(height: 4),
                  Text(r.author,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(color: Color(0xFFAAAAAA), fontSize: 13)),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _body() {
    if (_suggest.isNotEmpty) {
      return ListView.builder(
        key: const ValueKey('suggest'),
        keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
        itemCount: _suggest.length,
        itemBuilder: (context, i) => ListTile(
          key: ValueKey('s-${_suggest[i]}'),
          leading: const Icon(Icons.search_rounded, color: Color(0xFFAAAAAA)),
          title: Text(_suggest[i], style: const TextStyle(color: Colors.white)),
          onTap: () => _submit(_suggest[i]),
        ),
      );
    }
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
              FilledButton(onPressed: () => _submit(_q.text), child: const Text('Thử lại')),
            ],
          ),
        ),
      );
    }
    if (!_searched) {
      return const Center(
        key: ValueKey('hint'),
        child: Padding(
          padding: EdgeInsets.all(24),
          child: Text('Gõ để tìm video YouTube.\nBản thử: không qua trang web, không quảng cáo.',
              textAlign: TextAlign.center, style: TextStyle(color: Color(0xFFAAAAAA))),
        ),
      );
    }
    if (_results.isEmpty) {
      return const Center(
          key: ValueKey('empty'),
          child: Text('Không có kết quả.', style: TextStyle(color: Color(0xFFAAAAAA))));
    }
    return ListView.builder(
      key: const ValueKey('results'),
      keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
      padding: const EdgeInsets.only(top: 4, bottom: 24),
      itemCount: _results.length,
      itemBuilder: (context, i) => _card(_results[i]),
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
                    icon: const Icon(Icons.arrow_back_rounded),
                  ),
                  Expanded(
                    child: TextField(
                      controller: _q,
                      focusNode: _focus,
                      autofocus: true,
                      textInputAction: TextInputAction.search,
                      style: const TextStyle(color: Colors.white, fontSize: 16),
                      cursorColor: Colors.white,
                      onChanged: _onChanged,
                      onSubmitted: _submit,
                      decoration: InputDecoration(
                        hintText: 'Tìm trên YouTube',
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
            Expanded(child: _body()),
          ],
        ),
      ),
    );
  }
}
