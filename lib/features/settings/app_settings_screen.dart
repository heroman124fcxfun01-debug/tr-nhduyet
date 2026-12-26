import 'dart:convert';
import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../core/app_settings.dart';
import '../macro/library/film_export.dart';
import '../macro/library/macro_store.dart';
import '../macro/youtube/yt_bg.dart';
import 'accounts_card.dart';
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
                    RiseIn(index: n++, child: _transition()),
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
                    RiseIn(index: n++, child: _ytSync()),
                    RiseIn(index: n++, child: _ytProbe()),
                    const SizedBox(height: 12),
                    RiseIn(index: n++, child: _exportFilms()),
                    const SizedBox(height: 12),
                    RiseIn(index: n++, child: const AccountsCard()),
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

  Widget _transition() {
    return _card('Chuyển cảnh', [
      Wrap(
        spacing: 8,
        runSpacing: 8,
        children: [
          for (final e in const [
            (0, 'Mặc định'),
            (1, 'Lò xo'),
            (2, 'Trục chung'),
            (3, 'Lật 3D'),
            (4, 'Phóng sâu'),
          ])
            _chip(e.$2, st.transStyle == e.$1,
                () => st.update(() => st.transStyle = e.$1)),
        ],
      ),
    ]);
  }

  Widget _glass() {
    return _card('Thanh kính', [
      // Xem trước ngay khi chỉnh.
      Center(
        child: GlassBox(
          liquid: true,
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
      GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: _pickTint,
        child: GlassBox(
          blur: 0,
          height: 44,
          radius: 22,
          padding: const EdgeInsets.symmetric(horizontal: 14),
          child: Row(
            children: [
              _dot(st.glassTint, 24),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                    st.glassTint == 0 ? 'Không pha màu' : 'Loang màu nhẹ',
                    style: const TextStyle(
                        fontSize: 13, fontWeight: FontWeight.w700)),
              ),
              const Icon(Icons.palette_outlined, size: 20),
            ],
          ),
        ),
      ),
    ]);
  }

  static final List<int> _palette = _buildPalette();

  static List<int> _buildPalette() {
    final out = <int>[];
    // 12 màu chính x 4 độ sáng + dải xám.
    for (final l in const [0.78, 0.64, 0.52, 0.38]) {
      for (var h = 0; h < 360; h += 30) {
        out.add(HSLColor.fromAHSL(1, h.toDouble(), 0.85, l).toColor().toARGB32());
      }
    }
    for (final g in const [0xFFFFFFFF, 0xFFE0E0E0, 0xFFB0B0B0, 0xFF808080,
        0xFF505050, 0xFF2A2A2E, 0xFF101418, 0xFFF3E3C8, 0xFFFFD6E0,
        0xFFD6EEFF, 0xFFD9F5E3, 0xFFE9DDFF]) {
      out.add(g);
    }
    return out;
  }

  Widget _dot(int color, double size, {bool on = false}) {
    final c = color == 0 ? Colors.white : Color(color);
    return AnimatedContainer(
      duration: const Duration(milliseconds: 200),
      width: size,
      height: size,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: c,
        border: Border.all(
          color: on ? const Color(0xFFFFB400) : Colors.black26,
          width: on ? 3 : 1,
        ),
      ),
      child: color == 0
          ? Icon(Icons.block_rounded, size: size * 0.5, color: Colors.black38)
          : null,
    );
  }

  Future<void> _pickTint() async {
    await showModalBottomSheet<void>(
      context: context,
      backgroundColor: Colors.transparent,
      isScrollControlled: true,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setSheet) => Padding(
          padding: const EdgeInsets.fromLTRB(12, 0, 12, 16),
          child: GlassBox(
            blur: 0,
            radius: 28,
            padding: const EdgeInsets.all(16),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('Chọn màu pha vào kính',
                    style:
                        TextStyle(fontSize: 14, fontWeight: FontWeight.w900)),
                const SizedBox(height: 12),
                Wrap(
                  spacing: 10,
                  runSpacing: 10,
                  children: [
                    for (final c in [0, ..._palette])
                      GestureDetector(
                        behavior: HitTestBehavior.opaque,
                        onTap: () {
                          st.update(() => st.glassTint = c);
                          setSheet(() {});
                        },
                        child: _dot(c, 34, on: st.glassTint == c),
                      ),
                  ],
                ),
              ],
            ),
          ),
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

  Future<void> _saveFilms() async {
    try {
      await MacroStore.instance.load();
      final lines = filmLines(MacroStore.instance.shelf);
      if (lines.isEmpty) {
        if (mounted) showToast(context, 'Tủ phim chưa có phim nào.');
        return;
      }
      final now = DateTime.now();
      String two(int v) => v.toString().padLeft(2, '0');
      // Dấu BOM đầu tệp để Notepad và các app đọc đúng tiếng Việt.
      final text = '\uFEFFTất cả phim (${lines.length}) - ${two(now.day)}/${two(now.month)}/${now.year}\r\n\r\n'
          '${lines.join('\r\n')}\r\n';
      final path = await FilePicker.platform.saveFile(
        dialogTitle: 'Lưu danh sách phim',
        fileName: 'danh-sach-phim-${now.year}-${two(now.month)}-${two(now.day)}.txt',
        bytes: Uint8List.fromList(utf8.encode(text)),
      );
      if (mounted) showToast(context, path == null ? 'Đã hủy.' : 'Đã lưu ${lines.length} phim ra tệp.');
    } catch (e) {
      if (mounted) showToast(context, 'Không lưu được: $e');
    }
  }

  Widget _exportFilms() {
    return _card('Danh sách phim', [
      Text('Xuất tên tất cả phim trong tủ và tập đang xem đến ra tệp .txt, phim yêu thích có ghi chú. Để sau mở xem lại.',
          style: TextStyle(fontSize: 11.5, color: Theme.of(context).colorScheme.onSurfaceVariant)),
      const SizedBox(height: 10),
      GestureDetector(
        onTap: _saveFilms,
        child: const GlassBox(
          blur: 0,
          height: 40,
          padding: EdgeInsets.symmetric(horizontal: 16),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(Icons.description_outlined, size: 18),
              SizedBox(width: 8),
              Text('Xuất file txt', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w800)),
            ],
          ),
        ),
      ),
    ]);
  }

  bool _probing = false;

  /// Thử lấy luồng YouTube trực tiếp bằng NewPipeExtractor (phần Kotlin [KOTLIN-IOS-8]).
  Future<void> _probeYt() async {
    if (_probing) return;
    setState(() => _probing = true);
    String report;
    try {
      report = await const MethodChannel('cubix/newpipe').invokeMethod<String>('probe') ?? 'Không có kết quả.';
    } catch (e) {
      report = 'Lỗi: $e';
    }
    if (!mounted) return;
    setState(() => _probing = false);
    await showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Kết quả thử'),
        content: SingleChildScrollView(child: SelectableText(report, style: const TextStyle(fontSize: 13))),
        actions: [TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Đóng'))],
      ),
    );
  }

  Widget _ytProbe() {
    return _card('YouTube trực tiếp (thử)', [
      const Text('Thử lấy video thẳng bằng NewPipeExtractor, không qua trang web. Chụp kết quả gửi lại.'),
      const SizedBox(height: 10),
      GestureDetector(
        onTap: _probeYt,
        child: GlassBox(
          blur: 0,
          height: 40,
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              const Icon(Icons.science_rounded, size: 18),
              const SizedBox(width: 8),
              Text(_probing ? 'Đang thử...' : 'Kiểm tra',
                  style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w800)),
            ],
          ),
        ),
      ),
    ]);
  }

  Widget _ytSync() {
    return _card('Đồng bộ YouTube', [
      ValueListenableBuilder<int>(
        valueListenable: YtBg.tick,
        builder: (_, __, ___) => Row(
          children: [
            const Expanded(
              child: Text('Đồng bộ tự động và chạy nền',
                  style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700)),
            ),
            Switch(value: YtBg.auto, onChanged: (v) => YtBg.setAuto(v)),
          ],
        ),
      ),
      Text(
          'Bật: khi đã đăng nhập Google trong mục YouTube, thư viện tự khớp với danh sách phát của bạn. Thoát ra màn hình chính (chưa tắt hẳn app) thì app vẫn đồng bộ nền, có thông báo. Vuốt tắt app thì dừng; mở lại có mạng là tự đồng bộ.',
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
      const SizedBox(height: 6),
      Row(
        children: [
          const Expanded(
            child: Text('Dùng trình phát riêng của app',
                style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700)),
          ),
          Switch(
            value: st.nativePlayer,
            onChanged: (v) => st.update(() => st.nativePlayer = v),
          ),
        ],
      ),
      Text(
          'Bật: app tự lấy link video và phát bằng trình phát riêng (chạm đúp để tua, tốc độ, nhớ tiến độ). Không lấy được link thì tự mở trang web. Tắt: luôn mở trang web.',
          style: TextStyle(
              fontSize: 11.5,
              color: Theme.of(context).colorScheme.onSurfaceVariant)),
    ]);
  }
}
