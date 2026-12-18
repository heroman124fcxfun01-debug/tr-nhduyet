import 'package:flutter/material.dart';

import '../../core/app_settings.dart';
import '../../core/toast.dart';
import '../../core/widgets/glass.dart';
import '../../core/widgets/rise_in.dart';

/// Cài đặt giao diện chung của cả ứng dụng. Mọi thay đổi áp dụng và lưu ngay.
class AppSettingsScreen extends StatefulWidget {
  const AppSettingsScreen({super.key});

  @override
  State<AppSettingsScreen> createState() => _AppSettingsScreenState();
}

class _AppSettingsScreenState extends State<AppSettingsScreen> {
  final st = AppSettings.instance;
  late double _zoom = st.zoom;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Scaffold(
      body: Stack(
        children: [
          const Positioned.fill(child: GlassBackdrop()),
          SafeArea(
            child: ListenableBuilder(
              listenable: st,
              builder: (context, _) {
                var n = 0;
                return ListView(
                  padding: const EdgeInsets.fromLTRB(12, 8, 12, 28),
                  children: [
                    Row(
                      children: [
                        GestureDetector(
                          behavior: HitTestBehavior.opaque,
                          onTap: () => Navigator.of(context).pop(),
                          child: GlassBox(
                            blur: 0,
                            width: 40,
                            height: 40,
                            child: Icon(Icons.arrow_back_ios_new_rounded,
                                size: 18, color: cs.onSurface),
                          ),
                        ),
                        const SizedBox(width: 12),
                        const Text('Cài đặt giao diện',
                            style: TextStyle(
                                fontSize: 18, fontWeight: FontWeight.w900)),
                      ],
                    ),
                    const SizedBox(height: 14),
                    RiseIn(index: n++, child: _mode()),
                    const SizedBox(height: 12),
                    RiseIn(index: n++, child: _glass()),
                    const SizedBox(height: 12),
                    RiseIn(index: n++, child: _background()),
                    const SizedBox(height: 12),
                    RiseIn(index: n++, child: _text()),
                    const SizedBox(height: 12),
                    RiseIn(index: n++, child: _zoomCard()),
                    const SizedBox(height: 12),
                    RiseIn(index: n++, child: _play()),
                    const SizedBox(height: 16),
                    Center(
                      child: GestureDetector(
                        onTap: () async {
                          await st.reset();
                          if (!mounted) return;
                          setState(() => _zoom = st.zoom);
                          if (context.mounted) {
                            showToast(context, 'Đã đặt lại giao diện.');
                          }
                        },
                        child: GlassBox(
                          blur: 0,
                          height: 40,
                          padding: const EdgeInsets.symmetric(horizontal: 18),
                          child: const Text('Đặt lại mặc định',
                              style: TextStyle(
                                  fontSize: 13, fontWeight: FontWeight.w800)),
                        ),
                      ),
                    ),
                    const SizedBox(height: 14),
                    Center(
                      child: Text(
                        'Catweb · bản build ${const String.fromEnvironment('BUILD_NUMBER', defaultValue: 'thử nghiệm')}',
                        style: TextStyle(
                            fontSize: 11.5,
                            color: Theme.of(context)
                                .colorScheme
                                .onSurfaceVariant),
                      ),
                    ),
                  ],
                );
              },
            ),
          ),
        ],
      ),
    );
  }

  Widget _card(String title, List<Widget> children) {
    return GlassBox(
      blur: 0,
      radius: 24,
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(title,
              style:
                  const TextStyle(fontSize: 14, fontWeight: FontWeight.w900)),
          const SizedBox(height: 10),
          ...children,
        ],
      ),
    );
  }

  Widget _chip(String label, bool on, VoidCallback onTap) {
    final cs = Theme.of(context).colorScheme;
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 8),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(99),
          color: on
              ? const Color(0xFFFFD66B).withValues(alpha: 0.92)
              : Colors.white.withValues(alpha: 0.3),
          border: Border.all(
              color: Colors.white.withValues(alpha: on ? 0.95 : 0.55)),
        ),
        child: Text(label,
            style: TextStyle(
                fontSize: 12.5,
                fontWeight: FontWeight.w800,
                color: on ? const Color(0xFF17130F) : cs.onSurface)),
      ),
    );
  }

  Widget _slider(String label, String value, double v, double min, double max,
      ValueChanged<double> onChanged,
      {ValueChanged<double>? onEnd, int? divisions}) {
    return Column(
      children: [
        Row(
          children: [
            Expanded(
              child: Text(label,
                  style: const TextStyle(
                      fontSize: 12.5, fontWeight: FontWeight.w700)),
            ),
            Text(value,
                style: const TextStyle(
                    fontSize: 12.5, fontWeight: FontWeight.w900)),
          ],
        ),
        SliderTheme(
          data: SliderTheme.of(context).copyWith(
            trackHeight: 5,
            thumbShape:
                const RoundSliderThumbShape(enabledThumbRadius: 10, elevation: 2),
          ),
          child: Slider(
            value: v.clamp(min, max).toDouble(),
            min: min,
            max: max,
            divisions: divisions,
            onChanged: onChanged,
            onChangeEnd: onEnd,
          ),
        ),
      ],
    );
  }

  Widget _mode() {
    return _card('Chế độ sáng / tối', [
      Wrap(
        spacing: 8,
        runSpacing: 8,
        children: [
          for (final e in const [
            (0, 'Theo hệ thống'),
            (1, 'Sáng'),
            (2, 'Tối'),
          ])
            _chip(e.$2, st.themeMode == e.$1,
                () => st.update(() => st.themeMode = e.$1)),
        ],
      ),
    ]);
  }

  Widget _glass() {
    return _card('Thanh kính', [
      // Xem trước ngay khi chỉnh.
      Center(
        child: GlassBox(
          height: 42,
          width: 220,
          child: const Text('Xem trước thanh',
              style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w800)),
        ),
      ),
      const SizedBox(height: 8),
      _slider(
        'Độ trong suốt',
        '${((1 - st.glassOpacity) * 100).round()}%',
        1 - st.glassOpacity,
        0,
        1,
        (v) => st.update(() => st.glassOpacity = 1 - v),
      ),
      const Text('Màu pha vào kính',
          style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700)),
      const SizedBox(height: 8),
      Wrap(
        spacing: 10,
        runSpacing: 10,
        children: [
          for (final e in AppSettings.tints.entries) _swatch(e.key, e.value),
        ],
      ),
    ]);
  }

  Widget _swatch(int color, String name) {
    final on = st.glassTint == color;
    final c = color == 0 ? Colors.white : Color(color);
    return Tooltip(
      message: name,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () => st.update(() => st.glassTint = color),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 200),
          width: 34,
          height: 34,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: c,
            border: Border.all(
              color: on ? const Color(0xFFFFB400) : Colors.black26,
              width: on ? 3 : 1,
            ),
          ),
          child: color == 0
              ? const Icon(Icons.block_rounded, size: 16, color: Colors.black38)
              : null,
        ),
      ),
    );
  }

  Widget _background() {
    final has = st.bgPath.isNotEmpty;
    return _card('Hình nền', [
      Wrap(
        spacing: 8,
        runSpacing: 8,
        children: [
          _chip(has ? 'Đổi ảnh' : 'Chọn ảnh', false, () async {
            try {
              await st.pickBackground();
            } catch (e) {
              if (mounted) showToast(context, 'Không chọn được ảnh: $e');
            }
          }),
          if (has) _chip('Bỏ hình nền', false, st.clearBackground),
        ],
      ),
      if (has) ...[
        const SizedBox(height: 6),
        _slider(
          'Độ phủ làm mờ ảnh',
          '${(st.bgDim * 100).round()}%',
          st.bgDim,
          0,
          0.8,
          (v) => st.update(() => st.bgDim = v),
        ),
      ],
    ]);
  }

  Widget _text() {
    return _card('Chữ', [
      Wrap(
        spacing: 8,
        runSpacing: 8,
        children: [
          for (final e in AppSettings.fonts.entries)
            GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: () => st.update(() => st.font = e.key),
              child: _fontChip(e.key, e.value, st.font == e.key),
            ),
        ],
      ),
      const SizedBox(height: 8),
      _slider(
        'Cỡ chữ',
        '${(st.fontScale * 100).round()}%',
        st.fontScale,
        0.8,
        1.5,
        (v) => st.update(() => st.fontScale = (v * 20).round() / 20),
        divisions: 14,
      ),
    ]);
  }

  Widget _fontChip(String key, String label, bool on) {
    final cs = Theme.of(context).colorScheme;
    return AnimatedContainer(
      duration: const Duration(milliseconds: 200),
      padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 8),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(99),
        color: on
            ? const Color(0xFFFFD66B).withValues(alpha: 0.92)
            : Colors.white.withValues(alpha: 0.3),
        border: Border.all(
            color: Colors.white.withValues(alpha: on ? 0.95 : 0.55)),
      ),
      child: Text(label,
          style: TextStyle(
              fontFamily: key == 'default' ? null : key,
              fontSize: 13,
              fontWeight: FontWeight.w800,
              color: on ? const Color(0xFF17130F) : cs.onSurface)),
    );
  }

  Widget _zoomCard() {
    return _card('Thu phóng ứng dụng', [
      _slider(
        'Mức thu phóng',
        '${(_zoom * 100).round()}%',
        _zoom,
        0.8,
        1.3,
        (v) => setState(() => _zoom = (v * 20).round() / 20),
        // Chỉ áp dụng khi thả tay để khung không giật khi kéo.
        onEnd: (v) => st.update(() => st.zoom = (v * 20).round() / 20),
        divisions: 10,
      ),
      Text('Phóng to hoặc thu nhỏ toàn bộ giao diện.',
          style: TextStyle(
              fontSize: 11.5,
              color: Theme.of(context).colorScheme.onSurfaceVariant)),
    ]);
  }

  Widget _play() {
    return _card('Phát phim', [
      Row(
        children: [
          const Expanded(
            child: Text('Tự xoay ngang khi bấm phát',
                style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700)),
          ),
          Switch(
            value: st.autoRotate,
            onChanged: (v) => st.update(() => st.autoRotate = v),
          ),
        ],
      ),
    ]);
  }
}
