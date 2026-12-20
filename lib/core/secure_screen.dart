import 'package:flutter/services.dart';

/// Chặn chụp màn hình và ẩn khung xem gần đây khi đang ở tab riêng tư.
/// Phần Kotlin: android_native/MainActivity.kt, mục [KOTLIN-IOS-7].
class SecureScreen {
  SecureScreen._();
  static const _ch = MethodChannel('cubix/secure');
  static bool _on = false;

  static Future<void> set(bool on) async {
    if (on == _on) return;
    _on = on;
    try {
      await _ch.invokeMethod<bool>('set', on);
    } catch (_) {
      // Máy không hỗ trợ: bỏ qua, không ảnh hưởng việc duyệt web.
    }
  }
}
