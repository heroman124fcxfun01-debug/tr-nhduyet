// Vẽ thử mọi mẫu bìa và bảng đổi bìa hàng loạt ra ảnh để xem bằng mắt (chỉ trên nhánh thử).
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:cubix/core/theme/app_theme.dart';
import 'package:cubix/core/widgets/batch_cover.dart';
import 'package:cubix/core/widgets/cover_art.dart';

/// "Ảnh" giả: trời, mặt trời, núi, số thứ tự bằng các vạch.
class _Scene extends CustomPainter {
  _Scene(this.n);
  final int n;
  @override
  void paint(Canvas c, Size s) {
    const sky = [0xFF3A7BD5, 0xFFDA4453, 0xFF11998E, 0xFF8E54E9, 0xFFF7971E, 0xFF373B44];
    c.drawRect(Offset.zero & s, Paint()..color = Color(sky[n % sky.length]));
    c.drawCircle(Offset(s.width * 0.68, s.height * 0.3), s.shortestSide * 0.17, Paint()..color = const Color(0xFFFFE08A));
    c.drawPath(
        Path()
          ..moveTo(0, s.height)
          ..lineTo(s.width * 0.35, s.height * 0.45)
          ..lineTo(s.width * 0.6, s.height * 0.75)
          ..lineTo(s.width * 0.78, s.height * 0.55)
          ..lineTo(s.width, s.height)
          ..close(),
        Paint()..color = const Color(0xFF1E3A2F));
    for (var i = 0; i <= n; i++) {
      c.drawRect(Rect.fromLTWH(s.width * (0.08 + i * 0.09), s.height * 0.08, s.width * 0.05, s.height * 0.14),
          Paint()..color = Colors.white);
    }
  }

  @override
  bool shouldRepaint(_Scene old) => old.n != n;
}

Widget scene(int n) => CustomPaint(painter: _Scene(n), child: const SizedBox.expand());

Future<void> _fonts() async {
  for (final (family, files) in [
    ('BeVietnamPro', ['be_vietnam_pro', 'be_vietnam_pro_semibold', 'be_vietnam_pro_bold']),
    ('CrimsonPro', ['crimson_pro', 'crimson_pro_semibold', 'crimson_pro_bold']),
  ]) {
    final l = FontLoader(family);
    for (final f in files) {
      l.addFont(Future.value(ByteData.sublistView(File('assets/fonts/$f.ttf').readAsBytesSync())));
    }
    await l.load();
  }
}

void main() {
  setUpAll(_fonts);
  testWidgets('mọi mẫu bìa', (t) async {
    t.view.physicalSize = const Size(1560, 2000);
    t.view.devicePixelRatio = 2;
    final codes = [
      for (var i = 0; i < CoverTemplate.overlayCount; i++) 'o:$i',
      for (var i = 0; i < CoverTemplate.collageCount; i++) 'c:$i',
    ];
    await t.pumpWidget(MaterialApp(
      theme: AppTheme.light(),
      home: Scaffold(
        body: GridView.count(
          crossAxisCount: 7,
          childAspectRatio: 2 / 3,
          mainAxisSpacing: 6,
          crossAxisSpacing: 6,
          padding: const EdgeInsets.all(6),
          children: [
            for (final c in codes)
              Stack(fit: StackFit.expand, children: [
                CoverTemplate(c, original: scene(0), images: [for (var i = 0; i < 6; i++) scene(i)]),
                Align(
                    alignment: Alignment.bottomLeft,
                    child: Container(
                        color: Colors.white,
                        padding: const EdgeInsets.all(2),
                        child: Text(c, style: const TextStyle(fontSize: 9, color: Colors.black)))),
              ]),
          ],
        ),
      ),
    ));
    await t.pumpAndSettle();
    await expectLater(find.byType(MaterialApp), matchesGoldenFile('goldens/covers.png'));
  });

  testWidgets('bảng đổi bìa hàng loạt', (t) async {
    t.view.physicalSize = const Size(780, 1700);
    t.view.devicePixelRatio = 2;
    final applied = <int, String>{};
    await t.pumpWidget(MaterialApp(
      theme: AppTheme.light(),
      home: Scaffold(
        body: Builder(
          builder: (context) => TextButton(
            onPressed: () => showBatchCover(context, folder: 'x', targets: [
              for (var i = 0; i < 5; i++)
                CoverTarget(
                  name: 'Bộ số ${i + 1}',
                  preview: () => applied[i] == null || applied[i]!.isEmpty
                      ? scene(i)
                      : CoverTemplate(applied[i]!, original: scene(i), images: [scene(i), scene(i + 1)]),
                  original: () => scene(i),
                  images: () => [scene(i), scene(i + 1)],
                  apply: (c) async => applied[i] = c,
                ),
            ]),
            child: const Text('mở'),
          ),
        ),
      ),
    ));
    await t.tap(find.text('mở'));
    await t.pumpAndSettle();
    await expectLater(find.byType(MaterialApp), matchesGoldenFile('goldens/batch.png'));
    await t.tap(find.text('Ngẫu nhiên từ ảnh'));
    await t.pumpAndSettle();
    await expectLater(find.byType(MaterialApp), matchesGoldenFile('goldens/batch_random.png'));
    expect(applied.length, 5);
    await t.tap(find.text('Một mẫu chung'));
    await t.pumpAndSettle();
    await expectLater(find.byType(MaterialApp), matchesGoldenFile('goldens/picker.png'));
  });
}
