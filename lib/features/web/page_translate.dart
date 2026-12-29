/// Dịch đè lên trang đang xem, chạy hoàn toàn trên máy (Google ML Kit): chữ trên trang được thay tại chỗ,
/// chữ trong ảnh (truyện) được nhận diện từ ảnh chụp màn rồi đắp ô tiếng Việt lên đúng chỗ.
/// Không gửi nội dung trang đi đâu.
library;

import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter_inappwebview/flutter_inappwebview.dart';
import 'package:google_mlkit_language_id/google_mlkit_language_id.dart';
import 'package:google_mlkit_text_recognition/google_mlkit_text_recognition.dart';
import 'package:google_mlkit_translation/google_mlkit_translation.dart';
import 'package:path_provider/path_provider.dart';

import 'page_translate_js.dart';
import 'translate_core.dart';

/// Các thứ tiếng nguồn chọn tay được.
const Map<String, String> trSources = {
  'en': 'Anh',
  'ja': 'Nhật',
  'ko': 'Hàn',
  'zh': 'Trung',
  'th': 'Thái',
  'id': 'Indonesia',
  'fr': 'Pháp',
  'es': 'Tây Ban Nha',
  'ru': 'Nga',
};

class PageTranslator extends ChangeNotifier {
  PageTranslator({required this.controller, required this.say, required this.canShoot});

  final InAppWebViewController? Function() controller;
  final void Function(String message) say;

  /// Chỉ chụp màn khi trang này đang thực sự hiện ra.
  final bool Function() canShoot;

  bool _on = false;
  bool get on => _on;

  /// Thứ tiếng người dùng chọn; null = tự nhận.
  String? chosen;
  String? _detected;
  String? get source => chosen ?? _detected;

  int _gen = 0;
  bool _dead = false;
  bool _ocrBusy = false, _ocrAgain = false;
  bool _warned = false;
  TextRecognitionScript? _imgScript;
  final Map<String, OnDeviceTranslator> _translators = {};
  final Map<TextRecognitionScript, TextRecognizer> _recognizers = {};
  final Map<String, String> _cache = {};
  LanguageIdentifier? _identifier;

  static final Map<String, Future<void>> _models = {};

  String get label {
    final s = source;
    return s == null ? 'Google dịch' : 'Google dịch: ${trSources[s] ?? s.toUpperCase()} → Việt';
  }

  void start() {
    _on = true;
    _reset();
    _inject();
    _notify();
  }

  void stop() {
    _on = false;
    _gen++;
    controller()?.evaluateJavascript(source: 'window.__cwtr && window.__cwtr.stop()');
    _notify();
  }

  /// Trang mới bắt đầu tải: bỏ kết quả đang làm dở cho trang cũ.
  void pageStarted() {
    _gen++;
    _detected = null;
    _imgScript = null;
  }

  /// Trang tải xong khi đang bật dịch (sang chương mới): dịch tiếp.
  void pageLoaded() {
    if (_on) _inject();
  }

  void choose(String? code) {
    chosen = code;
    _reset();
    controller()?.evaluateJavascript(source: 'window.__cwtr && window.__cwtr.redo()');
    _notify();
  }

  void _reset() {
    _gen++;
    _detected = null;
    _imgScript = null;
    _warned = false;
  }

  void _inject() => controller()?.evaluateJavascript(source: pageTranslateJs);

  void _notify() {
    if (!_dead) notifyListeners();
  }

  /// Tin nhắn từ script trong trang.
  Future<String?> handle(List<dynamic> args) async {
    if (!_on || args.isEmpty) return null;
    try {
      final msg = jsonDecode(args.first as String) as Map<String, dynamic>;
      if (msg['t'] == 'idle') {
        unawaited(_images());
        return null;
      }
      if (msg['t'] != 'text') return null;
      final items = [for (final x in (msg['items'] as List).take(60)) '$x'];
      return jsonEncode(await _texts(items, '${msg['lang'] ?? ''}'));
    } catch (_) {
      return null;
    }
  }

  // ---------------------------------------------------------------- chữ

  Future<List<String?>> _texts(List<String> items, String htmlLang) async {
    final gen = _gen;
    final none = List<String?>.filled(items.length, null);
    final sample = items.where((s) => !looksVietnamese(s)).join(' ');
    if (sample.isEmpty) return none;
    final from = await _detect(sample, htmlLang);
    if (from == null || from == 'vi') return none;
    final out = <String?>[];
    for (final s in items) {
      if (!worthTranslating(s) || looksVietnamese(s)) {
        out.add(null);
        continue;
      }
      out.add(await _translate(scriptLang(s) ?? from, s));
      if (gen != _gen) return none;
    }
    return out;
  }

  Future<String?> _detect(String sample, String htmlLang) async {
    final picked = chosen;
    if (picked != null) return picked;
    final byScript = scriptLang(sample);
    if (byScript != null) {
      _setDetected(byScript);
      return byScript;
    }
    if (_detected != null) return _detected;
    final page = htmlLang.toLowerCase().split(RegExp('[-_]')).first;
    final fallback = page.isEmpty || const {'vi', 'ja', 'ko', 'zh'}.contains(page) ? 'en' : page;
    if (sample.length < 24) return fallback;
    var id = 'und';
    try {
      final lid = _identifier ??= LanguageIdentifier(confidenceThreshold: 0.4);
      id = await lid.identifyLanguage(sample.substring(0, sample.length > 800 ? 800 : sample.length));
    } catch (_) {}
    if (id == 'vi') return 'vi';
    final code = id == 'und' || id.contains('-') ? fallback : id;
    _setDetected(code);
    return code;
  }

  void _setDetected(String code) {
    if (_detected == code) return;
    _detected = code;
    _notify();
  }

  static TranslateLanguage? _language(String code) {
    for (final l in TranslateLanguage.values) {
      if (l.bcpCode == code) return l;
    }
    return null;
  }

  Future<String?> _translate(String code, String text) async {
    final from = _language(code);
    if (from == null || from == TranslateLanguage.vietnamese) return null;
    final key = '$code|$text';
    final have = _cache[key];
    if (have != null) return have;
    try {
      await _model(from);
      final t = _translators[code] ??=
          OnDeviceTranslator(sourceLanguage: from, targetLanguage: TranslateLanguage.vietnamese);
      final vi = (await t.translateText(text)).trim();
      if (vi.isEmpty) return null;
      if (_cache.length > 1500) _cache.clear();
      return _cache[key] = vi;
    } catch (_) {
      if (!_warned) {
        _warned = true;
        say('Chưa chạy được bộ dịch. Kiểm tra mạng (lần đầu cần tải) rồi tắt, bật dịch lại.');
      }
      return null;
    }
  }

  /// Tải bộ dịch của Google về máy (mỗi thứ tiếng một lần; tiếng Anh có sẵn).
  Future<void> _model(TranslateLanguage from) async {
    for (final lang in [from, TranslateLanguage.vietnamese]) {
      if (lang == TranslateLanguage.english) continue;
      final code = lang.bcpCode;
      await (_models[code] ??= () async {
        final manager = OnDeviceTranslatorModelManager();
        if (await manager.isModelDownloaded(code)) return;
        say('Đang tải bộ dịch của Google (khoảng 30 MB, chỉ tải một lần)…');
        await manager.downloadModel(code, isWifiRequired: false).timeout(const Duration(minutes: 3));
      }()
          .catchError((Object e) {
        _models.remove(code);
        throw e;
      }));
    }
  }

  // ---------------------------------------------------------------- chữ trong ảnh

  Future<void> _images() async {
    if (_ocrBusy) {
      _ocrAgain = true;
      return;
    }
    _ocrBusy = true;
    try {
      await _readScreen();
    } catch (_) {
      // Chụp hay nhận diện lỗi: lần dừng cuộn sau thử lại.
    } finally {
      _ocrBusy = false;
      if (_ocrAgain) {
        _ocrAgain = false;
        if (_on && !_dead) unawaited(_images());
      }
    }
  }

  Future<void> _readScreen() async {
    final c = controller();
    if (!_on || c == null || !canShoot()) return;
    final gen = _gen;
    final raw = await c.evaluateJavascript(source: 'window.__cwtr ? window.__cwtr.shotInfo() : null');
    if (raw is! String) return;
    final info = jsonDecode(raw) as Map<String, dynamic>;
    final found = (info['imgs'] as List).cast<Map<String, dynamic>>();
    if (found.isEmpty || !canShoot()) return;
    final shot = await c.takeScreenshot(
        screenshotConfiguration: ScreenshotConfiguration(compressFormat: CompressFormat.JPEG, quality: 95));
    if (shot == null || gen != _gen) return;

    final codec = await ui.instantiateImageCodec(shot);
    final picture = (await codec.getNextFrame()).image;
    final width = picture.width, height = picture.height;
    final data = await picture.toByteData(format: ui.ImageByteFormat.rawRgba);
    picture.dispose();
    codec.dispose();
    if (data == null) return;
    final rgba = data.buffer.asUint8List();

    final vv = info['vv'] as Map<String, dynamic>;
    double n(Object? x) => (x as num).toDouble();
    final view =
        ViewMap(shotW: width.toDouble(), vvX: n(vv['x']), vvY: n(vv['y']), vvW: n(vv['w']), vvH: n(vv['h']));
    final images = [
      for (final m in found)
        ImgRect(id: (m['id'] as num).toInt(), left: n(m['l']), top: n(m['t']), right: n(m['r']), bottom: n(m['b']))
    ];

    final dir = await getTemporaryDirectory();
    final file = File('${dir.path}/cw_dich_${identityHashCode(this)}.jpg');
    await file.writeAsBytes(shot);
    final List<TextBlock> blocks;
    try {
      blocks = await _recognize(file.path, (b) {
        final r = b.boundingBox;
        return imageAt(view, images, r.left, r.top, r.right, r.bottom) != null;
      });
    } finally {
      unawaited(file.delete().then<void>((_) {}, onError: (Object _) {}));
    }

    // Gom dòng theo từng ảnh rồi theo từng bong bóng, để mỗi câu được dịch trọn.
    final inImages = <int, List<OcrLine>>{};
    for (final block in blocks) {
      for (final l in block.lines) {
        final r = l.boundingBox;
        final id = imageAt(view, images, r.left, r.top, r.right, r.bottom);
        if (id != null) (inImages[id] ??= []).add(OcrLine(l.text, r.left, r.top, r.right, r.bottom));
      }
    }

    final boxes = <Map<String, Object>>[];
    for (final lines in inImages.values) {
      for (final para in groupLines(lines)) {
        final texts = para.texts;
        final cjk = scriptLang(texts.join());
        final text = tidyOcr(texts, cjk: cjk == 'ja' || cjk == 'zh');
        if (!worthTranslating(text) || looksVietnamese(text) || para.size / view.scale < 8) continue;
        final bg = sampleBackground(
            rgba, width, height, para.left.round(), para.top.round(), para.right.round(), para.bottom.round());
        final (left, right) =
            growOverInk(rgba, width, height, para.left, para.top, para.right, para.bottom, bg, para.size);
        final at = placeInImage(view, images, left, para.top, right, para.bottom, shotH: height.toDouble());
        if (at == null) continue;
        var from = chosen ?? scriptLang(text);
        if (from == null) {
          final page = _detected;
          from = page == null || const {'ja', 'ko', 'zh', 'th'}.contains(page) ? 'en' : page;
        }
        final vi = await _translate(from, text);
        if (gen != _gen) return;
        if (vi == null || vi.toLowerCase() == text.toLowerCase()) continue;
        // Nới ô ra theo cỡ chữ cho phủ hết chữ gốc (dấu, nét thò ra ngoài khung nhận diện).
        final img = images.firstWhere((i) => i.id == at.id);
        final line = para.size / view.scale;
        final px = math.max(3.0, line * 0.35) / (img.right - img.left);
        final py = math.max(2.0, line * 0.18) / (img.bottom - img.top);
        boxes.add({
          'id': at.id,
          'x': at.x - px,
          'y': at.y - py,
          'w': at.w + px * 2,
          'h': at.h + py * 2,
          'text': vi,
          'bg': '#${(bg & 0xFFFFFF).toRadixString(16).padLeft(6, '0')}',
          'fg': isDark(bg) ? '#f5f5f5' : '#151515',
        });
      }
    }
    if (gen != _gen || !_on || _warned) return;
    final done = [
      for (final m in found) {'id': m['id'], 'from': m['from'], 'to': m['to']}
    ];
    await c.evaluateJavascript(
        source: 'window.__cwtr && window.__cwtr.paint(${jsonEncode({'boxes': boxes, 'done': done})})');
  }

  Future<List<TextBlock>> _read(TextRecognitionScript script, String path) async {
    final r = _recognizers[script] ??= TextRecognizer(script: script);
    return (await r.processImage(InputImage.fromFilePath(path))).blocks;
  }

  /// [inImage]: chỉ chữ nằm trong ảnh mới tính khi đoán loại chữ, không tính chữ chung quanh của trang.
  Future<List<TextBlock>> _recognize(String path, bool Function(TextBlock) inImage) async {
    final known = switch (source) {
      'ja' => TextRecognitionScript.japanese,
      'ko' => TextRecognitionScript.korean,
      'zh' => TextRecognitionScript.chinese,
      _ => _imgScript,
    };
    if (known != null) return _read(known, path);
    // Chưa biết chữ trong ảnh là loại nào: thử Latin trước, gần như không đọc được gì thì thử CJK.
    final latin = await _read(TextRecognitionScript.latin, path);
    int count(List<TextBlock> l, RegExp re) =>
        l.fold(0, (n, b) => inImage(b) ? n + re.allMatches(b.text).length : n);
    if (count(latin, RegExp(r'[A-Za-z]')) >= 24) return latin;
    for (final (script, re) in [
      (TextRecognitionScript.japanese, RegExp(r'[぀-ヿ]')),
      (TextRecognitionScript.korean, RegExp(r'[가-힯]')),
      (TextRecognitionScript.chinese, RegExp(r'[一-鿿]')),
    ]) {
      final got = await _read(script, path);
      if (count(got, re) >= 6) {
        _imgScript = script;
        return got;
      }
    }
    return latin;
  }

  @override
  void dispose() {
    _dead = true;
    _on = false;
    _gen++;
    for (final t in _translators.values) {
      unawaited(t.close());
    }
    for (final r in _recognizers.values) {
      unawaited(r.close());
    }
    final lid = _identifier;
    if (lid != null) unawaited(lid.close());
    super.dispose();
  }
}
