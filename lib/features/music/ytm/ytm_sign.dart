/// Ký yêu cầu InnerTube bằng SAPISIDHASH, đúng cách trang music.youtube.com tự làm.
/// Không dùng gì của Flutter để chạy thử được bằng Dart thuần.
library;

import 'dart:convert';

import 'package:crypto/crypto.dart';

const ytmOrigin = 'https://music.youtube.com';

/// Giá trị SAPISID trong chuỗi cookie (`a=1; b=2`); thiếu thì dùng `__Secure-3PAPISID` (cùng giá trị).
String? sapisidOf(String cookie) {
  String? third;
  for (final part in cookie.split(';')) {
    final i = part.indexOf('=');
    if (i <= 0) continue;
    final name = part.substring(0, i).trim();
    final value = part.substring(i + 1).trim();
    if (value.isEmpty) continue;
    if (name == 'SAPISID') return value;
    if (name == '__Secure-3PAPISID') third = value;
  }
  return third;
}

/// `SAPISIDHASH <giây>_<sha1("<giây> <SAPISID> <origin>")>`.
String sapisidHash(String sapisid, {required int seconds, String origin = ytmOrigin}) =>
    'SAPISIDHASH ${seconds}_${sha1.convert(utf8.encode('$seconds $sapisid $origin'))}';

/// Đầu đề thêm vào mỗi lần gọi khi đã đăng nhập. Cookie không có SAPISID thì trả về rỗng (gọi như khách).
Map<String, String> ytmAuthHeaders(String cookie, {DateTime? now}) {
  final sapisid = sapisidOf(cookie);
  if (sapisid == null) return const {};
  final seconds = (now ?? DateTime.now()).millisecondsSinceEpoch ~/ 1000;
  return {
    'Cookie': cookie,
    'Authorization': sapisidHash(sapisid, seconds: seconds),
    'X-Goog-AuthUser': '0',
    'X-Origin': ytmOrigin,
  };
}
