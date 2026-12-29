/// Phần tính toán của "dịch đè lên trang": đoán thứ tiếng, lọc chữ đáng dịch, đặt ô chữ vào đúng chỗ
/// trong ảnh. Không dính Flutter / ML Kit nên thử được bằng Dart thuần.
library;

import 'dart:math' as math;
import 'dart:typed_data';

/// Thứ tiếng nhận ra ngay từ loại chữ viết; null = chữ Latin (hoặc không có chữ), cần nhận diện thêm.
String? scriptLang(String s) {
  var kana = 0, hangul = 0, han = 0, thai = 0, cyr = 0, arab = 0, deva = 0, latin = 0;
  for (final r in s.runes) {
    if (r >= 0x3040 && r <= 0x30FF) {
      kana++;
    } else if ((r >= 0xAC00 && r <= 0xD7AF) || (r >= 0x1100 && r <= 0x11FF)) {
      hangul++;
    } else if (r >= 0x4E00 && r <= 0x9FFF) {
      han++;
    } else if (r >= 0x0E00 && r <= 0x0E7F) {
      thai++;
    } else if (r >= 0x0400 && r <= 0x04FF) {
      cyr++;
    } else if (r >= 0x0600 && r <= 0x06FF) {
      arab++;
    } else if (r >= 0x0900 && r <= 0x097F) {
      deva++;
    } else if ((r >= 0x41 && r <= 0x5A) || (r >= 0x61 && r <= 0x7A) || (r >= 0xC0 && r <= 0x24F)) {
      latin++;
    }
  }
  final cjk = kana + han;
  final other = <String, int>{'ko': hangul, 'th': thai, 'ru': cyr, 'ar': arab, 'hi': deva};
  if (kana > 0 && cjk * 2 >= latin) return 'ja';
  if (han > 0 && kana == 0 && han * 2 >= latin && han >= hangul) return 'zh';
  for (final e in other.entries) {
    if (e.value > 0 && e.value * 2 >= latin) return e.key;
  }
  return null;
}

// Chữ cái chỉ tiếng Việt mới dùng (bỏ những chữ chung với tiếng Pháp, Tây Ban Nha, Bồ Đào Nha...).
final RegExp _viOnly = RegExp(
    '[ăđơưĂĐƠƯạảấầẩẫậắằẳẵặẹẻẽếềểễệỉịọỏốồổỗộớờởỡợụủứừửữựỳỵỷỹẠẢẤẦẨẪẬẮẰẲẴẶẸẺẼẾỀỂỄỆỈỊỌỎỐỒỔỖỘỚỜỞỠỢỤỦỨỪỬỮỰỲỴỶỸ]');

/// Câu đã là tiếng Việt thì để nguyên.
bool looksVietnamese(String s) {
  final marks = _viOnly.allMatches(s).length;
  if (marks == 0) return false;
  final words = s.trim().split(RegExp(r'\s+')).length;
  return marks * 4 >= words; // cứ khoảng bốn chữ có ít nhất một dấu riêng của tiếng Việt
}

final RegExp _letter = RegExp(r'\p{L}', unicode: true);
final RegExp _cjkLetter = RegExp(r'[぀-ヿ㐀-鿿가-힯]');

/// Bỏ số, dấu câu, chữ cái lẻ.
bool worthTranslating(String s) {
  if (_cjkLetter.hasMatch(s)) return true;
  return _letter.allMatches(s).length >= 2;
}

/// Ghép các dòng nhận diện được thành câu để dịch. Truyện hay viết HOA toàn bộ, bộ dịch hiểu kém:
/// đổi về viết thường đầu câu.
String tidyOcr(List<String> lines, {required bool cjk}) {
  var out = '';
  for (final raw in lines) {
    final line = raw.trim();
    if (line.isEmpty) continue;
    if (out.isEmpty) {
      out = line;
    } else if (cjk) {
      out = '$out$line';
    } else if (out.endsWith('-')) {
      out = '${out.substring(0, out.length - 1)}$line';
    } else {
      out = '$out $line';
    }
  }
  if (cjk) return out;
  final letters = _letter.allMatches(out).length;
  final upper = out.runes.where((r) {
    final c = String.fromCharCode(r);
    return c.toLowerCase() != c;
  }).length;
  if (letters == 0 || upper * 10 < letters * 8) return out;
  var t = out.toLowerCase();
  t = t.replaceAllMapped(RegExp(r'(^|[.!?…]\s+)(\p{Ll})', unicode: true), (m) => '${m[1]}${m[2]!.toUpperCase()}');
  t = t.replaceAllMapped(RegExp(r"\bi\b(?=$|[\s',.!?])"), (_) => 'I');
  return t;
}

/// Màu nền quanh khung chữ (ARGB): lấy trung vị các điểm trên viền ngoài khung.
int sampleBackground(Uint8List rgba, int width, int height, int left, int top, int right, int bottom) {
  final pad = math.max(2, ((bottom - top) * 0.08).round());
  final l = (left - pad).clamp(0, width - 1), r = (right + pad).clamp(0, width - 1);
  final t = (top - pad).clamp(0, height - 1), b = (bottom + pad).clamp(0, height - 1);
  final rs = <int>[], gs = <int>[], bs = <int>[];
  void take(int x, int y) {
    final i = (y * width + x) * 4;
    if (i + 2 >= rgba.length) return;
    rs.add(rgba[i]);
    gs.add(rgba[i + 1]);
    bs.add(rgba[i + 2]);
  }

  final stepX = math.max(1, (r - l) ~/ 24), stepY = math.max(1, (b - t) ~/ 24);
  for (var x = l; x <= r; x += stepX) {
    take(x, t);
    take(x, b);
  }
  for (var y = t; y <= b; y += stepY) {
    take(l, y);
    take(r, y);
  }
  if (rs.isEmpty) return 0xFFFFFFFF;
  int mid(List<int> v) => (v..sort())[v.length ~/ 2];
  return 0xFF000000 | (mid(rs) << 16) | (mid(gs) << 8) | mid(bs);
}

bool isDark(int argb) {
  final r = (argb >> 16) & 255, g = (argb >> 8) & 255, b = argb & 255;
  return r * 299 + g * 587 + b * 114 < 128000;
}

/// Liên hệ giữa ảnh chụp màn (điểm ảnh) và trang (đơn vị CSS).
class ViewMap {
  const ViewMap({required this.shotW, required this.vvX, required this.vvY, required this.vvW, required this.vvH});
  final double shotW, vvX, vvY, vvW, vvH;
  double get scale => shotW / vvW;
}

/// Một ảnh trên trang (toạ độ CSS theo màn đang xem).
class ImgRect {
  const ImgRect({required this.id, required this.left, required this.top, required this.right, required this.bottom});
  final int id;
  final double left, top, right, bottom;
}

/// Vị trí ô chữ theo tỉ lệ 0..1 trong ảnh [id].
class Placed {
  const Placed(this.id, this.x, this.y, this.w, this.h);
  final int id;
  final double x, y, w, h;
}

/// Đặt khung chữ (điểm ảnh trên ảnh chụp) vào ảnh chứa nó. Khung bị mép màn hình cắt ngang thì bỏ,
/// để lúc cuộn tới sẽ nhận diện lại cho đủ chữ.
Placed? placeInImage(ViewMap v, List<ImgRect> images, double left, double top, double right, double bottom,
    {required double shotH}) {
  final s = v.scale;
  final cl = left / s + v.vvX, ct = top / s + v.vvY, cr = right / s + v.vvX, cb = bottom / s + v.vvY;
  final cx = (cl + cr) / 2, cy = (ct + cb) / 2;
  ImgRect? best;
  for (final i in images) {
    if (cx < i.left || cx > i.right || cy < i.top || cy > i.bottom) continue;
    // Ảnh lồng nhau (ảnh nền lớn chứa ảnh nhỏ): chọn ảnh nhỏ nhất chứa chữ.
    if (best == null ||
        (i.right - i.left) * (i.bottom - i.top) < (best.right - best.left) * (best.bottom - best.top)) {
      best = i;
    }
  }
  if (best == null) return null;
  final edge = 6.0;
  // Chữ chạm mép màn mà ảnh còn kéo dài ra ngoài màn: chữ đang bị cắt.
  if (top <= edge && best.top < v.vvY - 1) return null;
  if (bottom >= shotH - edge && best.bottom > v.vvY + v.vvH + 1) return null;
  final w = best.right - best.left, h = best.bottom - best.top;
  if (w <= 0 || h <= 0) return null;
  return Placed(best.id, (cl - best.left) / w, (ct - best.top) / h, (cr - cl) / w, (cb - ct) / h);
}
