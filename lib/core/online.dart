import 'dart:io';

/// Có mạng không: thử phân giải tên miền của YouTube (rẻ, không tải gì).
Future<bool> hasNetwork() async {
  try {
    final r = await InternetAddress.lookup('www.youtube.com').timeout(const Duration(seconds: 5));
    return r.isNotEmpty;
  } catch (_) {
    return false;
  }
}
