import 'dart:async';

import 'package:flutter_inappwebview/flutter_inappwebview.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Các tối ưu tốc độ cho YouTube dạng web (mục YouTube và cửa sổ phát):
/// - UA Chrome điện thoại lấy theo đúng phiên bản WebView đang có trên máy (không để số cũ).
/// - Ép YouTube chọn video H.264 (giải mã bằng phần cứng) thay vì VP9/AV1 (hay phải giải mã bằng CPU, giật).
/// - Cờ bật/tắt nạp sẵn trang YouTube ở nền.
class YtFast {
  YtFast._();

  static const _uaFallback =
      'Mozilla/5.0 (Linux; Android 10; K) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/138.0.0.0 Mobile Safari/537.36';

  /// UA dùng cho YouTube điện thoại. Có giá trị dự phòng cho tới khi đọc xong từ máy.
  static String mobileUa = _uaFallback;

  /// Ép H.264 (mặc định bật).
  static bool h264 = true;

  /// Nạp sẵn trang YouTube lúc mở app (mặc định bật).
  static bool preheat = true;

  /// Đã đọc xong cài đặt và UA (trang YouTube chỉ nên tạo sau lúc này để dùng đúng cấu hình).
  static bool ready = false;

  static Future<void>? _init;

  /// Đọc cờ đã lưu và phiên bản WebView; gọi nhiều lần cũng chỉ chạy một lần.
  static Future<void> init() => _init ??= _load();

  static Future<void> _load() async {
    try {
      final p = await SharedPreferences.getInstance();
      h264 = p.getBool('yt_h264') ?? true;
      preheat = p.getBool('yt_preheat') ?? true;
    } catch (_) {}
    try {
      final d = await InAppWebViewController.getDefaultUserAgent();
      final u = _fromDefault(d);
      if (u != null) mobileUa = u;
    } catch (_) {}
    ready = true;
  }

  /// UA mặc định của WebView có "; wv" và "Version/4.0" làm vài trang coi là WebView; bỏ đi cho giống Chrome,
  /// giữ đúng số phiên bản chính và theo quy ước UA rút gọn của Chrome (số phụ là .0.0.0).
  static String? _fromDefault(String d) {
    final m = RegExp(r'Chrome/(\d+)\.').firstMatch(d);
    if (m == null || !d.contains('Android')) return null;
    var s = d.replaceAll('; wv)', ')');
    s = s.replaceAll(RegExp(r'\s+Version/\d+(\.\d+)*'), '');
    s = s.replaceFirst(RegExp(r'Chrome/\d+[\d.]*'), 'Chrome/${m.group(1)}.0.0.0');
    return s;
  }

  static Future<void> setH264(bool v) async {
    h264 = v;
    try {
      final p = await SharedPreferences.getInstance();
      await p.setBool('yt_h264', v);
    } catch (_) {}
  }

  static Future<void> setPreheat(bool v) async {
    preheat = v;
    try {
      final p = await SharedPreferences.getInstance();
      await p.setBool('yt_preheat', v);
    } catch (_) {}
  }

  /// Chạy từ lúc trang bắt đầu tải: báo cho YouTube biết máy chỉ giải mã được H.264.
  /// Nhờ vậy YouTube phát luồng H.264 (chip nào cũng giải mã bằng phần cứng): mượt hơn, ít nóng, ít hao pin.
  static const h264Js = r'''
(function () {
  if (window.__cwH264) return;
  window.__cwH264 = true;
  function bad(t) {
    if (!t) return false;
    t = String(t).toLowerCase();
    return t.indexOf('vp9') >= 0 || t.indexOf('vp09') >= 0 || t.indexOf('vp8') >= 0 ||
      t.indexOf('av01') >= 0 || t.indexOf('av1') >= 0;
  }
  try {
    var ms = window.MediaSource;
    if (ms && ms.isTypeSupported) {
      var oi = ms.isTypeSupported.bind(ms);
      ms.isTypeSupported = function (t) { return bad(t) ? false : oi(t); };
    }
  } catch (e) {}
  try {
    var mp = HTMLMediaElement.prototype, oc = mp.canPlayType;
    mp.canPlayType = function (t) { return bad(t) ? '' : oc.call(this, t); };
  } catch (e) {}
  try {
    var mc = navigator.mediaCapabilities;
    if (mc && mc.decodingInfo) {
      var od = mc.decodingInfo.bind(mc);
      mc.decodingInfo = function (c) {
        try {
          var ct = c && c.video && c.video.contentType;
          if (bad(ct)) return Promise.resolve({ supported: false, smooth: false, powerEfficient: false });
        } catch (e) {}
        return od(c);
      };
    }
  } catch (e) {}
})();
''';
}
