import 'package:flutter_inappwebview/flutter_inappwebview.dart';

/// Các trang giữ phiên đăng nhập Google / YouTube trong app.
const googleSites = [
  'https://www.youtube.com',
  'https://m.youtube.com',
  'https://music.youtube.com',
  'https://accounts.google.com',
  'https://www.google.com',
];

/// Tên miền gốc của [host] (ten.com.vn, ten.co.uk cũng đúng).
String baseDomain(String host) {
  final p = host.split('.');
  if (p.length <= 2) return host;
  final two = p[p.length - 2].length <= 3 && p.last.length == 2;
  return p.sublist(p.length - (two ? 3 : 2)).join('.');
}

Future<List<Cookie>> siteCookies(String url) async {
  try {
    return await CookieManager.instance().getCookies(url: WebUri(url));
  } catch (_) {
    return const [];
  }
}

/// Xóa cookie và dữ liệu đăng nhập của các trang [urls].
Future<void> wipeSites(List<String> urls) async {
  final cm = CookieManager.instance();
  for (final u in urls) {
    final url = WebUri(u);
    final host = url.host;
    for (final c in await siteCookies(u)) {
      // Android không cho biết cookie thuộc miền nào: thử cả miền riêng lẫn miền chung.
      for (final d in <String?>{null, host, '.$host', '.${baseDomain(host)}'}) {
        try {
          await cm.setCookie(url: url, name: c.name, value: 'x', domain: d, path: '/', maxAge: 0, isSecure: true);
        } catch (_) {}
      }
    }
    try {
      await WebStorageManager.instance().deleteOrigin(origin: u);
    } catch (_) {}
  }
}
