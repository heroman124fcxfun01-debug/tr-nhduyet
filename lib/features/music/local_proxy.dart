import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'vision_yt.dart';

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

  static Future<void> _ensure() async {
    if (_srv == null) {
      final s = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      s.listen(_handle, onError: (_) {});
      _srv = s;
    }
  }

  static String _b64(String s) => base64Url.encode(utf8.encode(s));

  /// Địa chỉ cục bộ cho một link HLS (danh sách phát hoặc đoạn): cầu nối tự tải bằng User-Agent của máy khách
  /// visionOS và viết lại mọi link bên trong danh sách phát để trình phát cũng đi qua cầu nối.
  static Future<Uri> hls(Uri real, {bool playlist = true}) async {
    await _ensure();
    return Uri.parse('http://127.0.0.1:${_srv!.port}/h/${_b64(real.toString())}${playlist ? '.m3u8' : ''}');
  }

  /// Địa chỉ cục bộ cho một danh sách phát HLS tự dựng (văn bản [text], link bên trong là link đầy đủ).
  static Future<Uri> serveText(String text) async {
    await _ensure();
    final id = 't${++_n}';
    _routes[id] = _Route(Uri(), '', text: text);
    return Uri.parse('http://127.0.0.1:${_srv!.port}/t/$id.m3u8');
  }

  static final _uriAttr = RegExp(r'URI="([^"]*)"');

  /// Viết lại danh sách phát: link nào cũng đổi thành link cục bộ. Danh sách con có đuôi .m3u8, đoạn thì không.
  static Future<String> _rewrite(String text, Uri base) async {
    final out = StringBuffer();
    var nextIsPlaylist = false;
    for (final raw in const LineSplitter().convert(text)) {
      final l = raw.trimRight();
      if (l.isEmpty) continue;
      if (l.startsWith('#')) {
        nextIsPlaylist = l.startsWith('#EXT-X-STREAM-INF') || l.startsWith('#EXT-X-I-FRAME-STREAM-INF');
        if (l.contains('URI="')) {
          final isPl = l.startsWith('#EXT-X-MEDIA') || l.startsWith('#EXT-X-I-FRAME-STREAM-INF');
          var res = l;
          for (final m in _uriAttr.allMatches(l)) {
            final u = base.resolve(m.group(1)!);
            final p = await hls(u, playlist: isPl);
            res = res.replaceFirst('URI="${m.group(1)}"', 'URI="$p"');
          }
          out.writeln(res);
        } else {
          out.writeln(l);
        }
      } else {
        final u = base.resolve(l);
        out.writeln((await hls(u, playlist: nextIsPlaylist)).toString());
        nextIsPlaylist = false;
      }
    }
    return out.toString();
  }

  static Future<void> _sendText(HttpRequest req, String body) async {
    final bytes = utf8.encode(body);
    req.response.statusCode = 200;
    req.response.headers.set('content-type', 'application/vnd.apple.mpegurl');
    req.response.headers.set('content-length', '${bytes.length}');
    req.response.add(bytes);
    await req.response.close();
  }

  /// Trả địa chỉ cục bộ tương ứng với [real].
  static Future<Uri> serve(Uri real, {String? ua}) async {
    await _ensure();
    final id = 's${++_n}';
    _routes[id] = _Route(real, ua ?? uaFor(real));
    while (_routes.length > 40) {
      _routes.remove(_routes.keys.first);
    }
    return Uri.parse('http://127.0.0.1:${_srv!.port}/$id');
  }

  static Future<void> _handle(HttpRequest req) async {
    final segs = req.uri.pathSegments;
    if (segs.length == 2 && (segs[0] == 'h' || segs[0] == 't')) {
      try {
        final key = segs[1].contains('.') ? segs[1].substring(0, segs[1].lastIndexOf('.')) : segs[1];
        if (segs[0] == 't') {
          final r = _routes[key];
          if (r == null || r.text == null) {
            req.response.statusCode = 404;
            await req.response.close();
            return;
          }
          await _sendText(req, await _rewrite(r.text!, Uri.parse('https://invalid.invalid/')));
          return;
        }
        final real = Uri.parse(utf8.decode(base64Url.decode(key)));
        final up = await _hc.getUrl(real);
        up.headers.set(HttpHeaders.userAgentHeader, VisionYt.ua);
        up.headers.set(HttpHeaders.acceptEncodingHeader, 'identity');
        up.headers.set(HttpHeaders.refererHeader, 'https://www.youtube.com/');
        up.headers.set('Origin', 'https://www.youtube.com');
        final range = req.headers.value(HttpHeaders.rangeHeader);
        if (range != null) up.headers.set(HttpHeaders.rangeHeader, range);
        final res = await up.close().timeout(const Duration(seconds: 25));
        final ct = (res.headers.value('content-type') ?? '').toLowerCase();
        if (res.statusCode == 200 && (ct.contains('mpegurl') || segs[1].endsWith('.m3u8'))) {
          final text = await res.transform(utf8.decoder).join();
          await _sendText(req, await _rewrite(text, real));
          return;
        }
        req.response.statusCode = res.statusCode;
        for (final h in const ['content-type', 'content-length', 'content-range', 'accept-ranges']) {
          final v = res.headers.value(h);
          if (v != null) req.response.headers.set(h, v);
        }
        await req.response.addStream(res);
        await req.response.close();
      } catch (_) {
        try {
          req.response.statusCode = 502;
          await req.response.close();
        } catch (_) {}
      }
      return;
    }
    final id = segs.isEmpty ? '' : segs.first;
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
  _Route(this.uri, this.ua, {this.text});
  final Uri uri;
  final String ua;
  final String? text;
}
