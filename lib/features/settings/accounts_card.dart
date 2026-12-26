import 'package:flutter/material.dart';
import 'package:flutter_inappwebview/flutter_inappwebview.dart';
import 'package:phosphor_flutter/phosphor_flutter.dart';

import '../../core/cookies.dart';
import '../../core/toast.dart';
import '../../core/widgets/glass.dart';
import '../../core/widgets/lux_widgets.dart';
import '../macro/youtube/yt_account.dart';
import '../music/ytm/ytm_session.dart';
import '../web/web_state.dart';

/// Một dịch vụ hoặc trang web đang lưu phiên đăng nhập trong app.
class _Acc {
  _Acc(this.name, this.urls, [this.keys = const []]);
  final String name;
  final List<String> urls;
  final List<String> keys; // tên cookie chỉ có khi đã đăng nhập
}

/// Cài đặt → Tài khoản đã đăng nhập. App không giữ mật khẩu: đăng nhập là cookie và dữ liệu
/// trang trong WebView, nên đăng xuất = xóa sạch hai thứ đó.
class AccountsCard extends StatefulWidget {
  const AccountsCard({super.key});

  @override
  State<AccountsCard> createState() => _AccountsCardState();
}

class _AccountsCardState extends State<AccountsCard> {
  static final _known = [
    _Acc('Google / YouTube', googleSites, ['SAPISID', '__Secure-3PAPISID', 'SID']),
    _Acc('Facebook', ['https://www.facebook.com', 'https://m.facebook.com'], ['c_user']),
    _Acc('Spotify', ['https://open.spotify.com', 'https://accounts.spotify.com'], ['sp_dc']),
    _Acc('TikTok', ['https://www.tiktok.com'], ['sessionid']),
    _Acc('Instagram', ['https://www.instagram.com'], ['sessionid']),
    _Acc('X (Twitter)', ['https://x.com'], ['auth_token']),
  ];

  List<_Acc>? _in; // chắc chắn đã đăng nhập
  List<_Acc> _other = []; // trang khác có lưu cookie, không biết chắc
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _scan();
  }

  Future<void> _scan() async {
    final found = <_Acc>[];
    final covered = <String>{};
    for (final a in _known) {
      for (final u in a.urls) {
        covered.add(baseDomain(Uri.parse(u).host));
        final c = await siteCookies(u);
        if (!found.contains(a) && c.any((e) => a.keys.contains(e.name))) found.add(a);
      }
    }
    // Những trang đã ghé còn giữ cookie (Zing, NhacCuaTui, trang phim...).
    final hosts = <String>{
      'zingmp3.vn',
      'nhaccuatui.com',
      for (final h in WebState.instance.history) Uri.tryParse(h.url)?.host ?? '',
    };
    final other = <_Acc>[];
    for (final h in hosts) {
      if (h.isEmpty) continue;
      final b = baseDomain(h);
      if (covered.contains(b)) continue;
      covered.add(b);
      final urls = {'https://$b', 'https://www.$b', 'https://$h'}.toList();
      for (final u in urls) {
        if ((await siteCookies(u)).isNotEmpty) {
          other.add(_Acc(b, urls));
          break;
        }
      }
    }
    if (!mounted) return;
    setState(() {
      _in = found;
      _other = other;
    });
  }

  Future<bool> _confirm(String title, String body) async =>
      await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: Text(title),
          content: Text(body),
          actions: [
            TextButton(onPressed: () => Navigator.of(ctx).pop(false), child: const Text('Hủy')),
            TextButton(onPressed: () => Navigator.of(ctx).pop(true), child: const Text('Xóa')),
          ],
        ),
      ) ==
      true;

  Future<void> _logout(_Acc a) async {
    if (!await _confirm('Đăng xuất ${a.name}?',
        'Xóa toàn bộ cookie và dữ liệu đăng nhập của trang này trong app.')) {
      return;
    }
    setState(() => _busy = true);
    await wipeSites(a.urls);
    if (identical(a.urls, googleSites)) await YtmSession.i.clear();
    YtAccount.i.changed();
    await _scan();
    if (!mounted) return;
    setState(() => _busy = false);
    showToast(context, 'Đã đăng xuất ${a.name}. Trang đang mở cần tải lại.');
  }

  Future<void> _logoutAll() async {
    if (!await _confirm('Đăng xuất tất cả?',
        'Xóa toàn bộ cookie, dữ liệu trang và bộ nhớ đệm web. Mọi trang phải đăng nhập lại. Lịch sử và dấu trang vẫn giữ.')) {
      return;
    }
    setState(() => _busy = true);
    try {
      await CookieManager.instance().deleteAllCookies();
      await WebStorageManager.instance().deleteAllData();
      await InAppWebViewController.clearAllCache();
    } catch (_) {}
    await YtmSession.i.clear();
    YtAccount.i.changed();
    await _scan();
    if (!mounted) return;
    setState(() => _busy = false);
    showToast(context, 'Đã xóa toàn bộ đăng nhập trong app.');
  }

  Widget _row(_Acc a, String note) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Row(children: [
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(a.name,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w800)),
            Text(note,
                style: TextStyle(
                    fontSize: 11.5, color: Theme.of(context).colorScheme.onSurfaceVariant)),
          ]),
        ),
        LuxButton(
            label: 'Đăng xuất',
            icon: PhosphorIconsDuotone.signOut,
            height: 34,
            fontSize: 12,
            onTap: _busy ? null : () => _logout(a)),
      ]),
    );
  }

  @override
  Widget build(BuildContext context) {
    final found = _in;
    return GlassBox(
      blur: 0,
      radius: 24,
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          const LuxCardHeader(PhosphorIconsDuotone.userCircle, 'Tài khoản đã đăng nhập'),
          const SizedBox(height: 12),
          if (found == null)
            const Text('Đang kiểm tra…', style: TextStyle(fontSize: 12.5))
          else ...[
            if (found.isEmpty && _other.isEmpty)
              const Text('Chưa có đăng nhập nào.', style: TextStyle(fontSize: 12.5)),
            for (final a in found) _row(a, 'Đã đăng nhập'),
            for (final a in _other) _row(a, 'Có lưu cookie (có thể đã đăng nhập)'),
          ],
          const SizedBox(height: 4),
          LuxButton(
            label: 'Đăng xuất và xóa tất cả',
            icon: PhosphorIconsDuotone.trash,
            height: 38,
            onTap: _busy ? null : _logoutAll,
          ),
        ],
      ),
    );
  }
}
