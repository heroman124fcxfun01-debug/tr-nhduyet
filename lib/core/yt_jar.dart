import 'package:flutter/services.dart';
import 'package:flutter_inappwebview/flutter_inappwebview.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'cookies.dart';

/// Kho đăng nhập riêng của YouTube và YouTube Music (profile "cw_youtube" của WebView).
///
/// Chỉ WebView được đánh dấu bằng [mark] mới dùng kho này. Mọi WebView khác (lướt web, phim, nhạc trang
/// khác, mục thêm sau) dùng kho chung nên KHÔNG tự đăng nhập Google theo YouTube. Quên đánh dấu thì mục
/// đó chỉ là chưa đăng nhập, không bao giờ lộ phiên.
///
/// Cần Android System WebView đủ mới (MULTI_PROFILE); máy cũ thì [separate] = false và dùng chung như
/// trước. Phần Java nằm trong tool/va_inappwebview.py. Bản iOS sau này: WKWebsiteDataStore(forIdentifier:).
class YtJar {
  YtJar._();

  static const _channel = MethodChannel('com.pichillilorenzo/flutter_inappwebview_cookiemanager');
  static const _moved = 'yt_jar_moved';

  /// Máy tách được hai kho đăng nhập.
  static bool separate = false;

  /// Người dùng đã đồng ý cho lướt web dùng chung tài khoản YouTube (mặc định tắt).
  static bool webShare = false;
  static const _share = 'yt_web_share';

  /// Tab lướt web đang dùng kho YouTube.
  static bool get shared => separate && webShare;

  static Future<void> setWebShare(bool v) async {
    webShare = v;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_share, v);
  }

  /// Gọi một lần lúc mở app, trước khi tạo WebView nào.
  static Future<void> init() async {
    try {
      separate = await _channel.invokeMethod<bool>('cwSupported') ?? false;
    } catch (_) {}
    if (!separate) return;
    try {
      final prefs = await SharedPreferences.getInstance();
      webShare = prefs.getBool(_share) ?? false;
      if (prefs.getBool(_moved) == true) return;
      // Phiên Google của bản cũ nằm ở kho chung (lướt web cũng thấy): xoá, đăng nhập lại một lần ở YouTube.
      await wipeSites(googleSites);
      await prefs.setBool(_moved, true);
    } catch (_) {}
  }

  /// Đánh dấu WebView thuộc YouTube / YouTube Music. `sharedCookiesEnabled` vốn chỉ iOS dùng, Android bỏ
  /// qua; bản vá mượn nó làm dấu.
  static InAppWebViewSettings mark(InAppWebViewSettings s) => s..sharedCookiesEnabled = true;

  /// Cookie của [url] trong kho YouTube.
  static Future<List<Cookie>> cookies(String url) async {
    if (!separate) return siteCookies(url);
    final raw = await _channel.invokeMethod<String>('cwCookies', {'url': url}) ?? '';
    return [
      for (final part in raw.split(';'))
        if (part.indexOf('=') > 0)
          Cookie(
              name: part.substring(0, part.indexOf('=')).trim(),
              value: part.substring(part.indexOf('=') + 1).trim()),
    ];
  }

  /// Đăng xuất YouTube / YouTube Music.
  static Future<void> clear() async {
    if (!separate) return wipeSites(googleSites);
    await _channel.invokeMethod<void>('cwClear');
  }
}
