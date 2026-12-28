import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Cài đặt giao diện chung của cả ứng dụng (độ trong suốt các thanh, màu kính,
/// hình nền, sáng/tối, phông chữ, cỡ chữ, thu phóng, xoay ngang khi phát).
class AppSettings extends ChangeNotifier {
  AppSettings._();
  static final AppSettings instance = AppSettings._();

  /// Phông chữ có sẵn trên Android, không cần tải thêm. Khóa -> tên hiển thị.
  static const fonts = <String, String>{
    'CrimsonPro': 'Crimson Pro (mặc định)',
    'default': 'Be Vietnam Pro',
    'sans-serif': 'Hệ thống',
    'serif': 'Có chân',
    'monospace': 'Đơn cách',
    'sans-serif-condensed': 'Hẹp',
    'casual': 'Vui nhộn',
    'cursive': 'Chữ viết',
  };

  /// Màu kính: 0 là không pha màu (trắng mặc định).
  static const tints = <int, String>{
    0: 'Không',
    0xFF4D9BFF: 'Xanh dương',
    0xFFFF7EB6: 'Hồng',
    0xFFFFC94D: 'Vàng',
    0xFF4FD08A: 'Xanh lá',
    0xFFA678FF: 'Tím',
    0xFFFF7A59: 'Cam',
    0xFF101418: 'Đen',
  };

  int themeMode = 2; // 0 hệ thống, 1 sáng, 2 tối (mặc định: tối)
  double glassOpacity = 0.5; // độ đậm của màu pha vào kính
  double panelOpacity = 1.0; // độ đục của thẻ lớn (0.4..1), mặc định đặc
  int glassTint = 0;
  String bgPath = '';
  double bgDim = 0.25;
  String font = 'CrimsonPro';
  double fontScale = 1.0;
  double zoom = 1.15;
  bool autoRotate = true;
  // Phim kiểu trang nhúng: thử lấy link video thật và phát bằng trình phát riêng của app.
  bool nativePlayer = false;
  // Kiểu khung bìa phim: 0 = kiểu hiện tại (giữ nguyên), 1.. = thư viện kiểu mới.
  int coverStyle = 0;
  // Kiểu chuyển cảnh: 0 = mặc định, 1 = lò xo, 2 = trục chung, 3 = lật 3D, 4 = phóng sâu.
  int transStyle = 0;
  // Kính của dock và các thanh nổi làm mờ cả khi phía sau là trang web / YouTube (đẹp hơn, nặng hơn một chút).
  bool glassWebBlur = true;
  // Giao diện riêng của mục YouTube và YouTube Music (bit 0: tối, bit 1: trong suốt thấy ảnh nền).
  // Mặc định: sáng + trong suốt.
  int ytLook = 2;
  int ytmLook = 2;

  bool loaded = false;

  ThemeMode get mode => switch (themeMode) {
        1 => ThemeMode.light,
        2 => ThemeMode.dark,
        _ => ThemeMode.system,
      };

  /// null = dùng phông mặc định của ứng dụng.
  String? get fontFamily => font == 'default' ? null : font;

  Future<void> load() async {
    final p = await SharedPreferences.getInstance();
    themeMode = (p.getInt('as_theme') ?? 2).clamp(0, 2).toInt();
    glassOpacity = (p.getDouble('as_glass') ?? 0.5).clamp(0.0, 1.0).toDouble();
    glassTint = p.getInt('as_tint') ?? 0;
    panelOpacity = (p.getDouble('as_panel') ?? 1.0).clamp(0.4, 1.0).toDouble();
    bgPath = p.getString('as_bg') ?? '';
    bgDim = (p.getDouble('as_bgdim') ?? 0.25).clamp(0.0, 0.8).toDouble();
    font = p.getString('as_font') ?? 'CrimsonPro';
    if (!fonts.containsKey(font)) font = 'CrimsonPro';
    fontScale = (p.getDouble('as_fscale') ?? 1.0).clamp(0.8, 1.5).toDouble();
    zoom = (p.getDouble('as_zoom') ?? 1.15).clamp(0.8, 1.3).toDouble();
    // Một lần: nâng chữ và icon toàn app lên 1,15 lần (chỉnh lại được trong Cài đặt).
    if (!(p.getBool('as_zoom115') ?? false)) {
      zoom = 1.15;
      await p.setBool('as_zoom115', true);
      await p.setDouble('as_zoom', zoom);
    }
    autoRotate = p.getBool('as_rotate') ?? true;
    nativePlayer = p.getBool('as_native2') ?? false;
    coverStyle = (p.getInt('as_cover') ?? 0).clamp(0, 40).toInt();
    transStyle = (p.getInt('as_trans') ?? 0).clamp(0, 4).toInt();
    glassWebBlur = p.getBool('as_gwb') ?? true;
    ytLook = (p.getInt('as_ytlook') ?? 2).clamp(0, 3).toInt();
    ytmLook = (p.getInt('as_ytmlook') ?? 2).clamp(0, 7).toInt();
    if (bgPath.isNotEmpty && !File(bgPath).existsSync()) bgPath = '';
    loaded = true;
    notifyListeners();
  }

  Future<void> _save() async {
    final p = await SharedPreferences.getInstance();
    await p.setInt('as_theme', themeMode);
    await p.setDouble('as_glass', glassOpacity);
    await p.setInt('as_tint', glassTint);
    await p.setDouble('as_panel', panelOpacity);
    await p.setString('as_bg', bgPath);
    await p.setDouble('as_bgdim', bgDim);
    await p.setString('as_font', font);
    await p.setDouble('as_fscale', fontScale);
    await p.setDouble('as_zoom', zoom);
    await p.setBool('as_rotate', autoRotate);
    await p.setBool('as_native2', nativePlayer);
    await p.setInt('as_cover', coverStyle);
    await p.setInt('as_trans', transStyle);
    await p.setBool('as_gwb', glassWebBlur);
    await p.setInt('as_ytlook', ytLook);
    await p.setInt('as_ytmlook', ytmLook);
  }

  /// Đổi một giá trị rồi lưu và báo cho giao diện vẽ lại.
  void update(VoidCallback change) {
    change();
    notifyListeners();
    _save();
  }

  Future<void> reset() async {
    themeMode = 2;
    glassOpacity = 0.5;
    panelOpacity = 1.0;
    glassTint = 0;
    bgDim = 0.25;
    font = 'CrimsonPro';
    fontScale = 1.0;
    zoom = 1.15;
    autoRotate = true;
    nativePlayer = false;
    glassWebBlur = true;
    ytLook = 2;
    ytmLook = 2;
    coverStyle = 0;
    transStyle = 0;
    await clearBackground();
  }

  /// Chọn ảnh làm hình nền: chép vào bộ nhớ của app để không phụ thuộc thư viện.
  Future<bool> pickBackground() async {
    final res = await FilePicker.platform
        .pickFiles(type: FileType.image, allowMultiple: false, compressionQuality: 0);
    final src = res?.files.single.path;
    if (src == null) return false;
    final dir = await getApplicationSupportDirectory();
    final ext = src.contains('.') ? src.split('.').last.toLowerCase() : 'jpg';
    final dest =
        '${dir.path}/background_${DateTime.now().millisecondsSinceEpoch}.$ext';
    await File(src).copy(dest);
    await _removeOld();
    bgPath = dest;
    notifyListeners();
    await _save();
    return true;
  }

  Future<void> clearBackground() async {
    await _removeOld();
    bgPath = '';
    notifyListeners();
    await _save();
  }

  Future<void> _removeOld() async {
    if (bgPath.isEmpty) return;
    try {
      await FileImage(File(bgPath)).evict();
      await File(bgPath).delete();
    } catch (_) {}
  }
}
