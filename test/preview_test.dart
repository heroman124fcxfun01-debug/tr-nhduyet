// Vẽ thử dock và các khối kính lên vài nền mẫu để xem bằng mắt (không có trong app).
// Chạy: flutter test test/preview_test.dart --update-goldens  → ảnh nằm trong test/goldens/.
import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:cubix/core/theme/app_theme.dart';
import 'package:cubix/core/widgets/floating_nav.dart';

Future<void> _loadIcons() async {
  final p = Platform.environment['MATERIAL_ICONS'] ?? '';
  if (p.isEmpty || !File(p).existsSync()) return;
  final loader = FontLoader('MaterialIcons')
    ..addFont(Future.value(ByteData.sublistView(File(p).readAsBytesSync())));
  await loader.load();
}

/// Nền kiểu ảnh chụp lá thông (tối, nhiều chi tiết nhỏ) để thấy rõ độ mờ và độ vênh của kính.
class _PlantBg extends CustomPainter {
  @override
  void paint(Canvas canvas, Size s) {
    canvas.drawRect(
      Offset.zero & s,
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0xFF2E4B2A), Color(0xFF6E9A3C), Color(0xFF1B3A2A)],
        ).createShader(Offset.zero & s),
    );
    final r = math.Random(7);
    for (var i = 0; i < 420; i++) {
      final x = r.nextDouble() * s.width;
      final y = r.nextDouble() * s.height;
      final a = -0.9 + r.nextDouble() * 1.8;
      final l = 24 + r.nextDouble() * 60;
      final g = 90 + r.nextInt(140);
      canvas.drawLine(
        Offset(x, y),
        Offset(x + math.cos(a) * l, y + math.sin(a) * l),
        Paint()
          ..strokeWidth = 2 + r.nextDouble() * 4
          ..strokeCap = StrokeCap.round
          ..color = Color.fromARGB(255, 40 + r.nextInt(60), g, 30 + r.nextInt(50)),
      );
    }
  }

  @override
  bool shouldRepaint(covariant CustomPainter o) => false;
}

/// Nền kiểu trang web sáng: ô ảnh nhiều màu và dòng chữ.
class _PageBg extends CustomPainter {
  _PageBg(this.dark);
  final bool dark;

  @override
  void paint(Canvas canvas, Size s) {
    canvas.drawRect(Offset.zero & s, Paint()..color = dark ? const Color(0xFF0F0F0F) : Colors.white);
    final cols = [
      const Color(0xFFE53935), const Color(0xFF1E88E5), const Color(0xFF43A047),
      const Color(0xFFFB8C00), const Color(0xFF8E24AA), const Color(0xFF00ACC1),
    ];
    var y = 20.0;
    var k = 0;
    while (y < s.height) {
      canvas.drawRRect(
        RRect.fromRectAndRadius(Rect.fromLTWH(12, y, s.width - 24, 150), const Radius.circular(12)),
        Paint()..color = cols[k % cols.length],
      );
      canvas.drawRRect(
        RRect.fromRectAndRadius(Rect.fromLTWH(12, y + 160, s.width * 0.7, 12), const Radius.circular(6)),
        Paint()..color = dark ? const Color(0xFFEEEEEE) : const Color(0xFF222222),
      );
      canvas.drawRRect(
        RRect.fromRectAndRadius(Rect.fromLTWH(12, y + 180, s.width * 0.4, 9), const Radius.circular(4)),
        Paint()..color = dark ? const Color(0xFF999999) : const Color(0xFF888888),
      );
      y += 205;
      k++;
    }
  }

  @override
  bool shouldRepaint(covariant CustomPainter o) => false;
}

Widget _scene(NavController nav, {required bool dark, required CustomPainter bg}) {
  return MaterialApp(
    debugShowCheckedModeBanner: false,
    theme: dark ? AppTheme.dark() : AppTheme.light(),
    home: Scaffold(
      backgroundColor: Colors.black,
      body: Stack(
        children: [
          Positioned.fill(child: CustomPaint(painter: bg)),
          CatDock(nav: nav),
        ],
      ),
    ),
  );
}

void main() {
  setUpAll(_loadIcons);

  Future<void> shot(WidgetTester t, String name) =>
      expectLater(find.byType(MaterialApp), matchesGoldenFile('goldens/$name.png'));

  void size(WidgetTester t) {
    t.view.physicalSize = const Size(1236, 540);
    t.view.devicePixelRatio = 3;
    addTearDown(t.view.reset);
  }

  for (final c in [
    ('plant_dark', true, _PlantBg() as CustomPainter),
    ('page_light', false, _PageBg(false)),
    ('page_dark', true, _PageBg(true)),
  ]) {
    testWidgets('dock ${c.$1}', (t) async {
      size(t);
      final nav = NavController();
      nav.tab = AppTab.macro;
      nav.hubTab = 0; // Tủ phim
      await t.pumpWidget(_scene(nav, dark: c.$2, bg: c.$3));
      await t.pump(const Duration(milliseconds: 400));
      await shot(t, '${c.$1}_1_idle');
      // Chuyển sang mục xa: chụp giữa chừng và lúc đã yên.
      nav.goDock(DockId.youtube);
      await t.pump(const Duration(milliseconds: 60));
      await shot(t, '${c.$1}_2_move_a');
      await t.pump(const Duration(milliseconds: 70));
      await shot(t, '${c.$1}_3_move_b');
      await t.pump(const Duration(milliseconds: 900));
      await shot(t, '${c.$1}_4_settled');
    });
  }
}
