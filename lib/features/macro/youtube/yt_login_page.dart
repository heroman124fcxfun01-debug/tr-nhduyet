import 'package:flutter/material.dart';
import 'package:flutter_inappwebview/flutter_inappwebview.dart';

import 'yt_account.dart';
import 'yt_fast.dart';

/// Đăng nhập YouTube ngay trên trang của Google, bằng web view sẵn có của app.
/// App không đọc ô mật khẩu, không chèn script; phiên đăng nhập nằm trong kho cookie của WebView như khi
/// đăng nhập ở bản web. Đăng xuất: Cài đặt → Tài khoản đã đăng nhập.
class YtLoginPage extends StatefulWidget {
  const YtLoginPage({super.key});

  static const url = 'https://accounts.google.com/ServiceLogin?service=youtube&hl=vi'
      '&continue=https%3A%2F%2Fm.youtube.com%2F';

  @override
  State<YtLoginPage> createState() => _YtLoginPageState();
}

class _YtLoginPageState extends State<YtLoginPage> {
  final Future<void> _ready = YtFast.init();
  InAppWebViewController? _c;
  String _host = 'accounts.google.com';
  int _progress = 0;
  bool _done = false;

  Future<void> _check(WebUri? u) async {
    final host = u?.host ?? '';
    if (host.isEmpty || !mounted) return;
    setState(() => _host = host);
    // Google chuyển về YouTube và đã có phiên: xong, tự đóng.
    if (_done || !(host == 'm.youtube.com' || host == 'www.youtube.com')) return;
    if (!await YtAccount.i.hasSession()) return;
    if (_done || !mounted) return;
    _done = true;
    Navigator.of(context).pop(true);
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) async {
        if (didPop) return;
        if (await _c?.canGoBack() ?? false) {
          await _c?.goBack();
        } else if (context.mounted) {
          Navigator.of(context).pop(false);
        }
      },
      child: Scaffold(
        appBar: AppBar(
          leading: IconButton(onPressed: () => Navigator.of(context).pop(false), icon: const Icon(Icons.close_rounded)),
          title: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text('Đăng nhập Google', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800)),
              // Luôn cho thấy đang gõ mật khẩu ở trang nào.
              Row(mainAxisSize: MainAxisSize.min, children: [
                const Icon(Icons.lock_rounded, size: 12),
                const SizedBox(width: 4),
                Flexible(child: Text(_host, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 12))),
              ]),
            ],
          ),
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
            return InAppWebView(
              initialUrlRequest: URLRequest(url: WebUri(YtLoginPage.url)),
              initialSettings: InAppWebViewSettings(
                javaScriptEnabled: true,
                userAgent: YtFast.mobileUa,
                allowFileAccess: false,
                allowContentAccess: false,
                saveFormData: false,
                safeBrowsingEnabled: true,
                supportMultipleWindows: false,
              ),
              onWebViewCreated: (c) => _c = c,
              onProgressChanged: (c, p) {
                if (mounted) setState(() => _progress = p);
              },
              onLoadStop: (c, u) => _check(u),
              onUpdateVisitedHistory: (c, u, _) => _check(u),
            );
          },
        ),
      ),
    );
  }
}
