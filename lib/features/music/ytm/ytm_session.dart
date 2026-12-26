import 'package:flutter/foundation.dart';
import 'package:flutter_inappwebview/flutter_inappwebview.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import 'ytm_sign.dart';

/// Phiên đăng nhập YouTube Music.
///
/// Cookie (kèm SAPISID) đọc từ kho cookie của WebView trong app rồi cất mã hoá bằng flutter_secure_storage
/// (khoá nằm trong Android Keystore / Keychain), chỉ gửi tới music.youtube.com. WebView có cookie mới thì
/// bản lưu đổi theo; WebView đã đăng xuất thì xoá luôn bản lưu.
class YtmSession extends ChangeNotifier {
  YtmSession._();
  static final YtmSession i = YtmSession._();

  static const _storage = FlutterSecureStorage();
  static const _key = 'ytm_cookie';

  /// Cookie để gửi kèm yêu cầu (dạng `a=1; b=2`); null = chưa đăng nhập.
  Future<String?> cookie() async {
    final live = await _webView();
    String? saved;
    try {
      saved = await _storage.read(key: _key);
    } catch (_) {
      // Khoá mã hoá đổi (cài lại, khôi phục máy...): bỏ bản cũ không đọc được.
      await _delete();
    }
    if (live == null) return saved; // không đọc được kho cookie của WebView: dùng bản đã lưu
    if (sapisidOf(live) == null) {
      if (saved != null) await clear();
      return null;
    }
    if (live != saved) {
      await _storage.write(key: _key, value: live);
      if (saved == null) notifyListeners();
    }
    return live;
  }

  Future<bool> signedIn() async => await cookie() != null;

  /// Đăng xuất: xoá bản lưu (cookie trong WebView do nơi gọi xoá).
  Future<void> clear() async {
    await _delete();
    notifyListeners();
  }

  Future<void> _delete() async {
    try {
      await _storage.delete(key: _key);
    } catch (_) {}
  }

  /// Cookie mà WebView đang giữ cho music.youtube.com; null = không đọc được.
  Future<String?> _webView() async {
    try {
      final list = await CookieManager.instance().getCookies(url: WebUri('$ytmOrigin/'));
      return [for (final c in list) '${c.name}=${c.value}'].join('; ');
    } catch (_) {
      return null;
    }
  }
}
