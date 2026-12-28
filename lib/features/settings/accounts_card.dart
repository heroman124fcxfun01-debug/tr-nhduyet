import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_inappwebview/flutter_inappwebview.dart';
import 'package:phosphor_flutter/phosphor_flutter.dart';

import '../../core/cookies.dart';
import '../../core/toast.dart';
import '../../core/widgets/glass.dart';
import '../../core/widgets/lux_widgets.dart';
import '../../core/yt_jar.dart';
import '../macro/youtube/yt_account.dart';
import '../macro/youtube/yt_login_page.dart';
import '../music/ytm/ytm_session.dart';
import '../web/web_state.dart';

/// Một dịch vụ hoặc trang web đang lưu phiên đăng nhập trong app.
class _Acc {
  _Acc(this.name, this.urls, [this.keys = const [], this.yt = false]);
  final String name;
  final List<String> urls;
  final List<String> keys; // tên cookie chỉ có khi đã đăng nhập
  final bool yt; // nằm trong kho riêng của YouTube / YouTube Music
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
    _Acc('YouTube và YouTube Music', googleSites, ['SAPISID', '__Secure-3PAPISID', 'SID'], true),
    // Google đăng nhập riêng bên lướt web (chỉ hiện khi máy tách được hai kho).
    if (YtJar.separate) _Acc('Google (lướt web)', googleSites, ['SAPISID', '__Secure-3PAPISID', 'SID']),
    _Acc('Facebook', ['https://www.facebook.com', 'https://m.facebook.com'], ['c_user']),
    _Acc('Spotify', ['https://open.spotify.com', 'https://accounts.spotify.com'], ['sp_dc']),
    _Acc('TikTok', ['https://www.tiktok.com'], ['sessionid']),
    _Acc('Instagram', ['https://www.instagram.com'], ['sessionid']),
    _Acc('X (Twitter)', ['https://x.com'], ['auth_token']),
  ];

  List<_Acc>? _in; // chắc chắn đã đăng nhập
  List<_Acc> _other = []; // trang khác có lưu cookie, không biết chắc
  bool _busy = false;
  bool _open = false; // đang xổ danh sách dữ liệu trang
  String _query = '';
  YtProfile? _google; // tên tài khoản Google, lấy được thì hiện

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
        final c = a.yt ? await YtJar.cookies(u) : await siteCookies(u);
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
    other.sort((a, b) => a.name.compareTo(b.name));
    setState(() {
      _in = found;
      _other = other;
      _google = null;
    });
    if (found.any((a) => a.yt)) unawaited(_loadName());
  }

  Future<void> _loadName() async {
    try {
      final me = await YtAccount.i.me().timeout(const Duration(seconds: 30));
      if (mounted && me.name.isNotEmpty) setState(() => _google = me);
    } catch (_) {} // không lấy được tên thì vẫn ghi "Đã đăng nhập"
  }

  /// Xoá dữ liệu của một trang trong phần "Dữ liệu trang web".
  Future<void> _remove(_Acc a) async {
    if (!await _confirm('Xoá dữ liệu ${a.name}?', 'Nếu đang đăng nhập trang này thì sẽ bị thoát.')) return;
    setState(() => _busy = true);
    await wipeSites(a.urls);
    await _scan();
    if (mounted) setState(() => _busy = false);
  }

  /// Chỉ xoá phần dữ liệu trang, không đụng tới các tài khoản ở trên.
  Future<void> _removeSites() async {
    if (!await _confirm('Xoá dữ liệu ${_other.length} trang?',
        'Các tài khoản ở phần trên được giữ nguyên. Đăng nhập ở những trang trong danh sách này sẽ mất.')) {
      return;
    }
    setState(() => _busy = true);
    for (final a in List.of(_other)) {
      await wipeSites(a.urls);
    }
    await _scan();
    if (!mounted) return;
    setState(() => _busy = false);
    showToast(context, 'Đã xoá dữ liệu trang web.');
  }

  /// Trang của Google liệt kê những nơi đã "Đăng nhập bằng Google"; app không tự biết được việc này.
  /// Mở bằng phiên của YouTube (lướt web không có phiên đó).
  void _googleLinks() {
    Navigator.of(context).push(MaterialPageRoute<void>(
        builder: (_) => const YtLoginPage(
            page: 'https://myaccount.google.com/connections', title: 'Tài khoản Google')));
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
    if (a.yt) {
      await YtJar.clear();
      await YtmSession.i.clear();
    } else {
      await wipeSites(a.urls);
      // Máy chưa tách được kho thì YouTube dùng chung phiên này.
      if (!YtJar.separate && identical(a.urls, googleSites)) await YtmSession.i.clear();
    }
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
      if (YtJar.separate) await YtJar.clear();
    } catch (_) {}
    await YtmSession.i.clear();
    YtAccount.i.changed();
    await _scan();
    if (!mounted) return;
    setState(() => _busy = false);
    showToast(context, 'Đã xóa toàn bộ đăng nhập trong app.');
  }

  Widget _row(_Acc a, String? note, {String button = 'Đăng xuất', VoidCallback? onTap, String photo = ''}) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Row(children: [
        if (photo.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(right: 10),
            child: ClipOval(
              child: Image.network(photo,
                  width: 34, height: 34, fit: BoxFit.cover, errorBuilder: (_, __, ___) => const SizedBox.shrink()),
            ),
          ),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(a.name,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w800)),
            if (note != null)
              Text(note,
                  style: TextStyle(fontSize: 11.5, color: Theme.of(context).colorScheme.onSurfaceVariant)),
          ]),
        ),
        LuxButton(
            label: button,
            icon: button == 'Xoá' ? PhosphorIconsDuotone.trash : PhosphorIconsDuotone.signOut,
            height: 32,
            fontSize: 12,
            onTap: _busy ? null : onTap ?? () => _logout(a)),
      ]),
    );
  }

  String _googleNote(_Acc a) {
    final me = a.yt ? _google : null;
    if (me == null) return 'Đã đăng nhập';
    return me.handle.isEmpty ? me.name : '${me.name} · ${me.handle}';
  }

  /// Một dòng tóm tắt; bấm mới xổ danh sách kèm ô tìm.
  List<Widget> _sites(BuildContext context) {
    if (_other.isEmpty) return const [Text('Không có trang nào đang lưu cookie.', style: TextStyle(fontSize: 12.5))];
    final shown = [
      for (final a in _other)
        if (a.name.contains(_query)) a,
    ];
    return [
      GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () => setState(() => _open = !_open),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 8),
          child: Row(children: [
            Expanded(
                child: Text('${_other.length} trang đang lưu cookie', style: const TextStyle(fontSize: 13))),
            PhosphorIcon(_open ? PhosphorIconsDuotone.caretUp : PhosphorIconsDuotone.caretDown, size: 16),
          ]),
        ),
      ),
      if (_open) ...[
        TextField(
          style: const TextStyle(fontSize: 13),
          decoration: const InputDecoration(isDense: true, hintText: 'Tìm trang…'),
          onChanged: (v) => setState(() => _query = v.trim().toLowerCase()),
        ),
        const SizedBox(height: 10),
        for (final a in shown) _row(a, null, button: 'Xoá', onTap: () => _remove(a)),
        LuxButton(
            label: 'Xoá hết dữ liệu trang',
            icon: PhosphorIconsDuotone.trash,
            height: 32,
            fontSize: 12,
            onTap: _busy ? null : _removeSites),
        const SizedBox(height: 8),
      ],
    ];
  }

  @override
  Widget build(BuildContext context) {
    final found = _in;
    return Container(
      decoration: luxPanel(context),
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
            if (found.isEmpty) const Text('Chưa đăng nhập tài khoản nào.', style: TextStyle(fontSize: 12.5)),
            for (final a in found) ...[
              _row(a, _googleNote(a), photo: a.yt ? _google?.photo ?? '' : ''),
              if (a.yt)
                Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: LuxButton(
                      label: 'Nơi đã đăng nhập bằng Google',
                      icon: PhosphorIconsDuotone.arrowSquareOut,
                      height: 32,
                      fontSize: 12,
                      onTap: _googleLinks),
                ),
            ],
            const SizedBox(height: 8),
            const LuxCardHeader(PhosphorIconsDuotone.cookie, 'Dữ liệu trang web'),
            const SizedBox(height: 4),
            ..._sites(context),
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
