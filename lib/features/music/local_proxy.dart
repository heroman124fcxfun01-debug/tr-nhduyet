import 'dart:async';
import 'dart:io';

/// Cầu nối cục bộ: một máy chủ HTTP ở 127.0.0.1 (cổng ngẫu nhiên). Trình phát mở địa chỉ cục bộ,
/// cầu nối gửi yêu cầu lên link thật kèm User-Agent / Referer giống ứng dụng YouTube và chuyển tiếp
/// tiêu đề Range (để tua được), rồi đưa luồng trả về. Dùng khi máy chủ googlevideo từ chối trình phát
/// vì thiếu tiêu đề. Cần `android:usesCleartextTraffic="true"` (workflow đã bật).
class LocalProxy {
  static HttpServer? _srv;
  static final HttpClient _hc = HttpClient()
    ..autoUncompress = false
    ..connectionTimeout = const Duration(seconds: 15);
  static final Map<String, _Route> _routes = {};
  static int _n = 0;

  /// Trình duyệt giả cho link không rõ máy khách.
  static const String browserUa =
      'Mozilla/5.0 (Linux; Android 14; Pixel 8) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/124.0.0.0 Mobile Safari/537.36';

  /// Chọn User-Agent hợp với máy khách đã tạo link (tham số `c` trong link googlevideo).
  static String uaFor(Uri u) {
    final c = (u.queryParameters['c'] ?? '').toUpperCase();
    if (c.contains('ANDROID_VR')) {
      return 'com.google.android.apps.youtube.vr.oculus/1.60.19 (Linux; U; Android 12L; eureka-user Build/SQ3A.220605.009.A1) gzip';
    }
    if (c == 'IOS') {
      return 'com.google.ios.youtube/19.45.4 (iPhone16,2; U; CPU iOS 18_1_0 like Mac OS X;)';
    }
    if (c == 'ANDROID') {
      return 'com.google.android.youtube/19.44.38 (Linux; U; Android 11) gzip';
    }
    return browserUa;
  }

  /// Trả địa chỉ cục bộ tương ứng với [real].
  static Future<Uri> serve(Uri real, {String? ua}) async {
    if (_srv == null) {
      final s = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      s.listen(_handle, onError: (_) {});
      _srv = s;
    }
    final id = 's${++_n}';
    _routes[id] = _Route(real, ua ?? uaFor(real));
    while (_routes.length > 12) {
      _routes.remove(_routes.keys.first);
    }
    return Uri.parse('http://127.0.0.1:${_srv!.port}/$id');
  }

  static Future<void> _handle(HttpRequest req) async {
    final id = req.uri.pathSegments.isEmpty ? '' : req.uri.pathSegments.first;
    final r = _routes[id];
    if (r == null) {
      req.response.statusCode = 404;
      await req.response.close();
      return;
    }
    try {
      final up = await _hc.getUrl(r.uri);
      up.headers.set(HttpHeaders.userAgentHeader, r.ua);
      up.headers.set(HttpHeaders.acceptEncodingHeader, 'identity');
      up.headers.set(HttpHeaders.refererHeader, 'https://www.youtube.com/');
      up.headers.set('Origin', 'https://www.youtube.com');
      final range = req.headers.value(HttpHeaders.rangeHeader);
      if (range != null) up.headers.set(HttpHeaders.rangeHeader, range);
      final res = await up.close().timeout(const Duration(seconds: 25));
      req.response.statusCode = res.statusCode;
      for (final h in const ['content-type', 'content-length', 'content-range', 'accept-ranges']) {
        final v = res.headers.value(h);
        if (v != null) req.response.headers.set(h, v);
      }
      if (res.headers.value('accept-ranges') == null) {
        req.response.headers.set('accept-ranges', 'bytes');
      }
      await req.response.addStream(res);
      await req.response.close();
    } catch (_) {
      // Trình phát đóng giữa chừng (tua, đổi bài) hoặc máy chủ lỗi: kết thúc yêu cầu này.
      try {
        req.response.statusCode = 502;
        await req.response.close();
      } catch (_) {}
    }
  }
}

class _Route {
  _Route(this.uri, this.ua);
  final Uri uri;
  final String ua;
}
