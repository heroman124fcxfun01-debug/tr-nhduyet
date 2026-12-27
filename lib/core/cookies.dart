import 'package:flutter_inappwebview/flutter_inappwebview.dart';

/// Các trang giữ phiên đăng nhập Google / YouTube trong app.
const googleSites = [
  'https://www.youtube.com',
  'https://m.youtube.com',
  'https://music.youtube.com',
  'https://accounts.google.com',
  'https://www.google.com',
];

/// [host] đúng là [domain] hoặc miền con của nó ("gia-youtube.com" không phải youtube.com).
bool hostUnder(String host, String domain) => host == domain || host.endsWith('.$domain');

/// Trang giữ tài khoản của người dùng (Google, YouTube...): script và tiện ích nguồn phim bên ngoài
/// không được đụng tới cookie ở đó. Bản Kotlin tương ứng: isAccountHost trong ExtRuntime.kt.
bool isAccountSite(String url) {
  final u = Uri.tryParse(url.contains('://') ? url : 'https://$url');
  return _accountHosts.hasMatch((u?.host ?? '').toLowerCase());
}

final RegExp _accountHosts = RegExp(
    r'(^|\.)(google(\.[a-z]{2,3}){1,2}|youtube\.com|youtube-nocookie\.com|youtu\.be|gmail\.com|'
    r'googlemail\.com|facebook\.com|zalo\.me|apple\.com|icloud\.com|microsoft\.com|live\.com)\.?$');

/// Tên miền gốc của [host] (ten.com.vn, ten.co.uk cũng đúng).
String baseDomain(String host) {
  final p = host.split('.');
  // Địa chỉ IP (192.168.1.1...) thì giữ nguyên, không cắt như tên miền.
  if (p.length <= 2 || int.tryParse(p.last) != null) return host;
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
