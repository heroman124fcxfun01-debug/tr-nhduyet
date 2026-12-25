/// Trang đăng nhập / tài khoản: nơi gõ mật khẩu nên bảo vệ chặt hơn (không chạy userscript,
/// không cho "vẫn tiếp tục" khi chứng chỉ sai).
bool isSignInPage(String url) {
  final u = Uri.tryParse(url.contains('://') ? url : 'https://$url');
  if (u == null || u.host.isEmpty) return false;
  final h = u.host.toLowerCase();
  const hosts = {
    'accounts.google.com',
    'myaccount.google.com',
    'accounts.youtube.com',
    'accounts.spotify.com',
    'login.live.com',
    'login.microsoftonline.com',
    'appleid.apple.com',
    'id.zalo.me',
  };
  if (hosts.contains(h)) return true;
  if (RegExp(r'^(accounts?|login|signin|sso|auth|id)\.').hasMatch(h)) return true;
  return RegExp(r'/(log-?in|sign-?in|dang-?nhap|oauth2?|checkpoint)(/|\.|$)', caseSensitive: false)
      .hasMatch(u.path);
}
