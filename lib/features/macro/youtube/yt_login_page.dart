import 'package:flutter/material.dart';
import 'package:flutter_inappwebview/flutter_inappwebview.dart';
import 'package:phosphor_flutter/phosphor_flutter.dart';

import 'yt_account.dart';
import 'yt_fast.dart';
import '../../../core/widgets/floating_nav.dart' show kDockHeight;
import '../../../core/widgets/lux_widgets.dart';
import '../../../core/widgets/unzoomed.dart';
import '../../../core/yt_jar.dart';

/// Kết quả trang đăng nhập: đã có phiên chưa, và trang dừng ở đâu. Chỉ giữ tên trang + đường dẫn,
/// bỏ phần sau dấu "?" vì trong đó có mã của phiên đăng nhập.
class YtLoginResult {
  const YtLoginResult(this.signedIn, this.lastPage);
  final bool signedIn;
  final String lastPage;

  /// Google báo trình duyệt này không được phép đăng nhập.
  bool get rejected => lastPage.contains('/signin/rejected') || lastPage.contains('disallowed_useragent');
}

/// Đăng nhập YouTube ngay trên trang của Google, bằng web view sẵn có của app.
/// App không đọc ô mật khẩu, không chèn script; phiên đăng nhập nằm trong kho cookie của WebView như khi
/// đăng nhập ở bản web.
class YtLoginPage extends StatefulWidget {
  const YtLoginPage({super.key, this.page, this.title = 'Đăng nhập Google'});

  /// Mở trang Google khác bằng đúng phiên của YouTube; null = trang đăng nhập.
  final String? page;
  final String title;

  /// Đúng dạng nút "Đăng nhập" của YouTube: Google xong thì qua youtube.com/signin để YouTube mở phiên
  /// của nó, rồi mới về trang chủ.
  static final url = Uri.https('accounts.google.com', '/ServiceLogin', {
    'service': 'youtube',
    'uilel': '3',
    'passive': 'true',
    'hl': 'vi',
    'continue': Uri.https('m.youtube.com', '/signin', {
      'action_handle_signin': 'true',
      'app': 'm',
      'hl': 'vi',
      'next': 'https://m.youtube.com/',
    }).toString(),
  }).toString();

  @override
  State<YtLoginPage> createState() => _YtLoginPageState();
}

class _YtLoginPageState extends State<YtLoginPage> {
  final Future<void> _ready = YtFast.init();
  InAppWebViewController? _c;
  String _host = 'accounts.google.com';
  String _last = '';
  int _progress = 0;
  bool _done = false;

  Future<void> _check(WebUri? u) async {
    final host = u?.host ?? '';
    if (host.isEmpty || !mounted) return;
    final path = u?.path ?? '';
    _last = '$host$path';
    setState(() => _host = host);
    // Chỉ tự đóng khi đã về trang YouTube, qua xong bước /signin và có phiên.
    final youtube = host == 'm.youtube.com' || host == 'www.youtube.com';
    if (_done || !youtube || path.startsWith('/signin')) return;
    if (!await YtAccount.i.hasSession()) return;
    await _finish();
  }

  Future<void> _finish() async {
    if (_done) return;
    _done = true;
    final signed = await YtAccount.i.hasSession();
    if (mounted) Navigator.of(context).pop(YtLoginResult(signed, _last));
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) async {
        if (didPop) return;
        if (await _c?.canGoBack() ?? false) {
          await _c?.goBack();
        } else {
          await _finish();
        }
      },
      child: Scaffold(
        appBar: AppBar(
          toolbarHeight: kDockHeight + 4,
          leadingWidth: 46,
          titleSpacing: 6,
          leading: Center(child: LuxRoundButton(PhosphorIconsDuotone.x, onTap: _finish)),
          title: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(widget.title, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w800)),
              // Luôn cho thấy đang gõ mật khẩu ở trang nào.
              Row(mainAxisSize: MainAxisSize.min, children: [
                const PhosphorIcon(PhosphorIconsDuotone.lock, size: 10),
                const SizedBox(width: 4),
                Flexible(child: Text(_host, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 10.5))),
              ]),
            ],
          ),
          // Trang không tự đóng thì bấm "Xong" để quay lại.
          actions: [
            Padding(
              padding: const EdgeInsets.only(right: 8),
              child: Center(child: LuxButton(label: 'Xong', onTap: _finish)),
            ),
          ],
          bottom: PreferredSize(
            preferredSize: const Size.fromHeight(2),
            child: _progress < 100
                ? LinearProgressIndicator(value: _progress / 100, minHeight: 2)
                : const SizedBox(height: 2),
          ),
        ),
        body: FutureBuilder<void>(
          future: _ready,
          builder: (context, snap) {
            if (snap.connectionState != ConnectionState.done) return const SizedBox.expand();
            return Unzoomed(child: InAppWebView(
              initialUrlRequest: URLRequest(url: WebUri(widget.page ?? YtLoginPage.url)),
              initialSettings: YtJar.mark(InAppWebViewSettings(
                javaScriptEnabled: true,
                userAgent: YtFast.mobileUa,
                allowFileAccess: false,
                allowContentAccess: false,
                saveFormData: false,
                safeBrowsingEnabled: true,
                supportMultipleWindows: false,
              )),
              onWebViewCreated: (c) => _c = c,
              onProgressChanged: (c, p) {
                if (mounted) setState(() => _progress = p);
              },
              onLoadStop: (c, u) => _check(u),
              onUpdateVisitedHistory: (c, u, _) => _check(u),
            ));
          },
        ),
      ),
    );
  }
}
