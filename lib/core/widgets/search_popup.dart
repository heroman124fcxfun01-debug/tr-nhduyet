import 'package:flutter/material.dart';
import 'package:phosphor_flutter/phosphor_flutter.dart';

import '../theme/lux.dart';
import 'glass.dart';

/// Chiều cao thanh tìm kiếm nổi (để các gợi ý xếp ngay bên dưới).
const double kSearchPopupHeight = 46;

/// Thanh tìm kiếm nổi ở đầu màn hình: trượt xuống khi mở; nhập xong (Enter) hoặc chạm ra ngoài
/// thì nhảy lên trên và biến mất. Dock phía dưới đứng yên, chữ nhập chung ô với dock.
class SearchPopup extends StatefulWidget {
  const SearchPopup({
    super.key,
    required this.controller,
    required this.focusNode,
    required this.hint,
    required this.onClose,
    this.onSubmit,
    this.onChanged,
    this.keyboardType,
    this.textInputAction = TextInputAction.search,
    this.onVoice,
    this.listening = false,
  });

  final TextEditingController controller;
  final FocusNode focusNode;
  final String hint;

  /// Gọi sau khi thanh đã biến mất: cha bỏ nó khỏi cây.
  final VoidCallback onClose;
  final ValueChanged<String>? onSubmit;
  final ValueChanged<String>? onChanged;
  final TextInputType? keyboardType;
  final TextInputAction textInputAction;

  /// Nút micro tìm bằng giọng nói (null = không hiện).
  final VoidCallback? onVoice;
  final bool listening;

  @override
  State<SearchPopup> createState() => _SearchPopupState();
}

class _SearchPopupState extends State<SearchPopup>
    with SingleTickerProviderStateMixin {
  late final AnimationController _a = AnimationController(
      vsync: this, duration: const Duration(milliseconds: 300));
  late final Animation<double> _v =
      CurvedAnimation(parent: _a, curve: Curves.easeOutCubic, reverseCurve: Curves.easeInCubic);
  bool _closing = false;
  bool _hadFocus = false;

  @override
  void initState() {
    super.initState();
    widget.focusNode.addListener(_onFocus);
    _a.forward();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) widget.focusNode.requestFocus();
    });
  }

  void _onFocus() {
    if (widget.focusNode.hasFocus) {
      _hadFocus = true;
    } else if (_hadFocus) {
      _dismiss();
    }
  }

  Future<void> _dismiss() async {
    if (_closing) return;
    _closing = true;
    widget.focusNode.unfocus();
    await _a.reverse();
    if (mounted) widget.onClose();
  }

  void _submit(String v) {
    widget.onSubmit?.call(v);
    _dismiss();
  }

  @override
  void dispose() {
    widget.focusNode.removeListener(_onFocus);
    _a.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final top = MediaQuery.paddingOf(context).top + 8;
    return Positioned.fill(
      child: Stack(
        children: [
          // Chạm ra ngoài thì đóng.
          Positioned.fill(
            child: GestureDetector(
              behavior: HitTestBehavior.translucent,
              onTap: _dismiss,
            ),
          ),
          Positioned(
            left: 12,
            right: 12,
            top: top,
            child: AnimatedBuilder(
              animation: _v,
              builder: (_, child) => Opacity(
                opacity: _v.value.clamp(0.0, 1.0),
                child: Transform.translate(
                  offset: Offset(0, (1 - _v.value) * 40),
                  child: child,
                ),
              ),
              child: GlassBox(
                blur: 0,
                height: kSearchPopupHeight,
                padding: const EdgeInsets.symmetric(horizontal: 14),
                child: Row(
                  children: [
                    PhosphorIcon(PhosphorIconsDuotone.magnifyingGlass, size: 20, color: cs.onSurfaceVariant),
                    const SizedBox(width: 10),
                    Expanded(
                      child: TextField(
                        controller: widget.controller,
                        focusNode: widget.focusNode,
                        keyboardType: widget.keyboardType,
                        textInputAction: widget.textInputAction,
                        autocorrect: false,
                        enableSuggestions: false,
                        style: const TextStyle(fontSize: 14.5),
                        decoration: InputDecoration(
                          isDense: true,
                          filled: false,
                          border: InputBorder.none,
                          enabledBorder: InputBorder.none,
                          focusedBorder: InputBorder.none,
                          contentPadding: EdgeInsets.zero,
                          hintText: widget.hint,
                        ),
                        onChanged: widget.onChanged,
                        onSubmitted: _submit,
                      ),
                    ),
                    AnimatedBuilder(
                      animation: widget.controller,
                      builder: (_, __) => widget.controller.text.isEmpty
                          ? const SizedBox(width: 4)
                          : GestureDetector(
                              behavior: HitTestBehavior.opaque,
                              onTap: () {
                                widget.controller.clear();
                                widget.onChanged?.call('');
                              },
                              child: Padding(
                                padding: const EdgeInsets.all(6),
                                child: PhosphorIcon(PhosphorIconsDuotone.x,
                                    size: 18, color: cs.onSurfaceVariant),
                              ),
                            ),
                    ),
                    if (widget.onVoice != null)
                      GestureDetector(
                        behavior: HitTestBehavior.opaque,
                        onTap: widget.onVoice,
                        child: Container(
                          width: 32,
                          height: 32,
                          decoration: widget.listening
                              ? LuxDecoration(black: true, dark: Lux.isDark(context), depth: 0, shadow: false)
                              : null,
                          child: PhosphorIcon(PhosphorIconsDuotone.microphone,
                              size: 20,
                              color: widget.listening ? Lux.goldOnBlack : cs.onSurfaceVariant),
                        ),
                      ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
