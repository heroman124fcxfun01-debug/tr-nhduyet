import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:path_provider/path_provider.dart';
import 'package:phosphor_flutter/phosphor_flutter.dart';

import '../theme/lux.dart';

/// Mẫu ảnh bìa vẽ sẵn trong app (không kèm tệp ảnh, không nặng thêm APK).
/// Mã lưu: 't:<n>' = mẫu màu riêng (không dùng ảnh gốc), 'o:<n>' = hiệu ứng phủ lên ảnh gốc.

// Ảnh bìa vẽ sẵn giữ nguyên hình như trước (không đổi sang bộ icon mới).
const List<IconData> _icons = [
  Icons.music_note_rounded,
  Icons.headphones_rounded,
  Icons.favorite_rounded,
  Icons.local_fire_department_rounded,
  Icons.nightlight_round,
  Icons.wb_sunny_rounded,
  Icons.spa_rounded,
  Icons.local_cafe_rounded,
  Icons.water_drop_rounded,
  Icons.bolt_rounded,
  Icons.star_rounded,
  Icons.pets_rounded,
  Icons.movie_rounded,
  Icons.sports_esports_rounded,
  Icons.menu_book_rounded,
];

const List<(int, int)> _grads = [
  (0xFFFF5F6D, 0xFFFFC371), (0xFF2193B0, 0xFF6DD5ED), (0xFF8E2DE2, 0xFF4A00E0), (0xFF11998E, 0xFF38EF7D),
  (0xFFEE0979, 0xFFFF6A00), (0xFF0F2027, 0xFF2C5364), (0xFFF857A6, 0xFFFF5858), (0xFF56AB2F, 0xFFA8E063),
  (0xFF4776E6, 0xFF8E54E9), (0xFF232526, 0xFF6B6F75), (0xFFFFB75E, 0xFFED8F03), (0xFF614385, 0xFF516395),
  (0xFF00C6FF, 0xFF0072FF), (0xFFDA4453, 0xFF89216B), (0xFF134E5E, 0xFF71B280), (0xFFFF9A9E, 0xFFFAD0C4),
  (0xFF141E30, 0xFF243B55), (0xFFF7971E, 0xFFFFD200), (0xFF5F2C82, 0xFF49A09D), (0xFFCB356B, 0xFFBD3F32),
  (0xFF1D976C, 0xFF93F9B9), (0xFF373B44, 0xFF4286F4), (0xFFB24592, 0xFFF15F79), (0xFF3E5151, 0xFFDECBA4),
  (0xFF000428, 0xFF004E92), (0xFFE65C00, 0xFFF9D423), (0xFF7F00FF, 0xFFE100FF), (0xFF16222A, 0xFF3A6073),
  (0xFFFC466B, 0xFF3F5EFB), (0xFF0BA360, 0xFF3CBA92),
];

const List<Color> _tints = [
  Color(0xFFFF3D71), Color(0xFF2979FF), Color(0xFF8E24AA), Color(0xFF00BFA5),
  Color(0xFFFF9100), Color(0xFF000000),
];

/// Số mẫu phủ: 6 dải màu đáy, 4 nhuộm màu, đĩa than, khung ảnh.
const int _kOverlays = 12;

class CoverTemplate extends StatelessWidget {
  const CoverTemplate(this.code, {super.key, this.original});
  final String code;
  final Widget? original;

  static bool isTemplate(String c) => c.startsWith('t:') || c.startsWith('o:');

  @override
  Widget build(BuildContext context) {
    final n = int.tryParse(code.substring(2)) ?? 0;
    return LayoutBuilder(builder: (context, box) {
      final s = box.biggest.shortestSide.isFinite ? box.biggest.shortestSide : 100.0;
      if (code.startsWith('t:')) return _gradient(n, s);
      final base = original ?? _gradient(0, s);
      return _overlay(n, s, base);
    });
  }

  Widget _gradient(int n, double s) {
    final g = _grads[n % _grads.length];
    // Ba kiểu hướng màu cho đỡ giống nhau.
    final (a, b) = switch (n % 3) {
      0 => (Alignment.topLeft, Alignment.bottomRight),
      1 => (Alignment.topCenter, Alignment.bottomCenter),
      _ => (Alignment.bottomLeft, Alignment.topRight),
    };
    return DecoratedBox(
      decoration: BoxDecoration(
          gradient: LinearGradient(begin: a, end: b, colors: [Color(g.$1), Color(g.$2)])),
      child: Center(
          child: Icon(_icons[n % _icons.length], size: s * 0.46, color: Colors.white.withValues(alpha: 0.92))),
    );
  }

  Widget _overlay(int n, double s, Widget base) {
    final k = n % _kOverlays;
    if (k < 6) {
      final c = _tints[k];
      return Stack(fit: StackFit.expand, children: [
        base,
        DecoratedBox(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [c.withValues(alpha: 0.05), c.withValues(alpha: 0.82)],
            ),
          ),
        ),
      ]);
    }
    if (k < 10) {
      final c = _tints[k - 6];
      return ColorFiltered(colorFilter: ColorFilter.mode(c, BlendMode.color), child: base);
    }
    if (k == 10) {
      // Đĩa than: ảnh gốc nằm giữa đĩa đen.
      return ColoredBox(
        color: const Color(0xFF1B1B1F),
        child: Center(
          child: Container(
            width: s * 0.9,
            height: s * 0.9,
            decoration: const BoxDecoration(shape: BoxShape.circle, color: Colors.black),
            padding: EdgeInsets.all(s * 0.17),
            child: ClipOval(child: base),
          ),
        ),
      );
    }
    // Khung ảnh lấy liền.
    return ColoredBox(
      color: const Color(0xFFF5F1E8),
      child: Padding(
        padding: EdgeInsets.fromLTRB(s * 0.07, s * 0.07, s * 0.07, s * 0.18),
        child: SizedBox.expand(child: base),
      ),
    );
  }
}

/// Bảng chọn ảnh bìa. Trả về: null = đóng, '' = ảnh gốc, 't:n' / 'o:n' = mẫu, 'import' = chọn ảnh từ máy.
Future<String?> showCoverPicker(BuildContext context, {Widget? original, required String current}) {
  return showModalBottomSheet<String>(
    context: context,
    isScrollControlled: true,
    builder: (ctx) {
      final cs = Theme.of(ctx).colorScheme;
      Widget tile(String code, Widget child) => GestureDetector(
            onTap: () => Navigator.pop(ctx, code),
            child: Container(
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: code == current ? Lux.thread : Colors.transparent, width: 3),
              ),
              child: ClipRRect(borderRadius: BorderRadius.circular(11), child: child),
            ),
          );
      Widget title(String t) => SliverToBoxAdapter(
          child: Padding(
              padding: const EdgeInsets.fromLTRB(2, 12, 2, 8),
              child: Text(t, style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w800))));
      SliverGrid grid(List<Widget> items) =>
          SliverGrid.count(crossAxisCount: 4, mainAxisSpacing: 8, crossAxisSpacing: 8, children: items);
      return SafeArea(
        child: SizedBox(
          height: MediaQuery.sizeOf(ctx).height * 0.72,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14),
            child: CustomScrollView(slivers: [
              SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.only(top: 14),
                  child: Wrap(spacing: 8, runSpacing: 8, children: [
                    FilledButton.icon(
                        onPressed: () => Navigator.pop(ctx, 'import'),
                        icon: const PhosphorIcon(PhosphorIconsDuotone.images, size: 18),
                        label: const Text('Nhập ảnh từ máy')),
                    OutlinedButton.icon(
                        onPressed: () => Navigator.pop(ctx, ''),
                        icon: const PhosphorIcon(PhosphorIconsDuotone.arrowCounterClockwise, size: 18),
                        label: const Text('Dùng ảnh gốc')),
                  ]),
                ),
              ),
              title('Mẫu phủ lên ảnh gốc'),
              grid([
                for (var i = 0; i < _kOverlays; i++) tile('o:$i', CoverTemplate('o:$i', original: original)),
              ]),
              title('Mẫu riêng, không dùng ảnh gốc'),
              grid([for (var i = 0; i < _grads.length; i++) tile('t:$i', CoverTemplate('t:$i'))]),
              const SliverToBoxAdapter(child: SizedBox(height: 16)),
            ]),
          ),
        ),
      );
    },
  );
}

/// Chọn một ảnh trong máy và chép vào thư mục riêng của app. Trả về 'f:<đường dẫn>' hoặc null.
Future<String?> importCoverImage(String folder) async {
  final res = await FilePicker.platform.pickFiles(type: FileType.image);
  final src = res?.files.single.path;
  if (src == null) return null;
  final docs = await getApplicationDocumentsDirectory();
  final dir = Directory('${docs.path}/$folder');
  if (!dir.existsSync()) dir.createSync(recursive: true);
  final dot = src.lastIndexOf('.');
  final ext = dot > src.lastIndexOf('/') ? src.substring(dot) : '.jpg';
  final dest = '${dir.path}/${DateTime.now().millisecondsSinceEpoch}$ext';
  await File(src).copy(dest);
  return 'f:$dest';
}

/// Xóa tệp ảnh bìa cũ (nếu là ảnh nhập từ máy).
void dropCoverImage(String cover) {
  if (!cover.startsWith('f:')) return;
  try {
    final f = File(cover.substring(2));
    if (f.existsSync()) f.deleteSync();
  } catch (_) {}
}
