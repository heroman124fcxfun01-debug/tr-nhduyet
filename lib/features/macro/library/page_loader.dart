import 'dart:async';
import 'dart:convert';

import 'package:flutter/widgets.dart' show Size;
import 'package:flutter_inappwebview/flutter_inappwebview.dart';

import 'macro_models.dart';

/// Tải một trang dựng nội dung bằng JavaScript (danh mục phim...) trong WebView
/// ẩn, đợi tới khi các phần tử [selector] hiện ra và thôi tăng, rồi trả HTML.
///
/// Nguồn gọi bằng `Response.browse(url, selector)`: script phải kết thúc trước
/// thì trang ẩn mới chạy được (các WebView dùng chung một luồng JavaScript).
Future<String> loadRendered(String url, String selector,
    {Duration timeout = const Duration(seconds: 35)}) async {
  if (!isSafePublicUrl(url)) throw const MacroError('Địa chỉ không hợp lệ.');
  InAppWebViewController? controller;
  var gone = false;
  final web = HeadlessInAppWebView(
    // Khung cao hơn màn hình để trang dựng thêm vài hàng phim, không quá cao
    // cho nhẹ máy.
    initialSize: const Size(412, 1600),
    initialUrlRequest: URLRequest(url: WebUri(url)),
    initialSettings: InAppWebViewSettings(
      javaScriptEnabled: true,
      javaScriptCanOpenWindowsAutomatically: false,
      supportMultipleWindows: false,
      allowFileAccess: false,
      allowContentAccess: false,
      allowFileAccessFromFileURLs: false,
      allowUniversalAccessFromFileURLs: false,
      safeBrowsingEnabled: true,
      saveFormData: false,
      blockNetworkImage: true,
      useShouldOverrideUrlLoading: true,
    ),
    onWebViewCreated: (c) => controller = c,
    shouldOverrideUrlLoading: (c, action) async {
      final u = action.request.url?.toString() ?? '';
      return isSafePublicUrl(u)
          ? NavigationActionPolicy.ALLOW
          : NavigationActionPolicy.CANCEL;
    },
    // Trang quá nặng làm trình dựng trang bị hệ thống tắt: báo lỗi, không để
    // văng cả ứng dụng.
    onRenderProcessGone: (c, detail) => gone = true,
    onCreateWindow: (c, a) async => false,
    onPermissionRequest: (c, r) async => PermissionResponse(
        resources: r.resources, action: PermissionResponseAction.DENY),
  );
  try {
    await web.run();
    final started = DateTime.now();
    var last = 0;
    var same = 0;
    while (!gone && DateTime.now().difference(started) < timeout && same < 3) {
      await Future<void>.delayed(const Duration(milliseconds: 700));
      final n = await controller
          ?.evaluateJavascript(
              source: 'window.scrollBy(0, 1200);'
                  'document.querySelectorAll(${jsonEncode(selector)}).length')
          .timeout(const Duration(seconds: 8), onTimeout: () => 0);
      final count = n is num ? n.toInt() : 0;
      same = count > 0 && count == last ? same + 1 : 0;
      last = count;
    }
    final html = await controller
        ?.evaluateJavascript(
            source: '(function(){var d=document.documentElement.cloneNode(true);'
                "d.querySelectorAll('script,style,svg,link').forEach(function(e){e.remove()});"
                'return d.outerHTML})()')
        .timeout(const Duration(seconds: 20), onTimeout: () => null);
    if (gone || html is! String || html.isEmpty) {
      throw const MacroError('Trang không tải xong. Kiểm tra mạng rồi thử lại.');
    }
    return html;
  } on MacroError {
    rethrow;
  } catch (_) {
    throw const MacroError('Không mở được trang.');
  } finally {
    await web.dispose();
  }
}
