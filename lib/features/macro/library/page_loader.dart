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
      // Trang ẩn chỉ để đọc danh sách: bỏ phông chữ và video xem thử cho nhẹ máy.
      contentBlockers: [
        ContentBlocker(
          trigger: ContentBlockerTrigger(
              urlFilter: r'.*\.(woff2?|ttf|otf|mp4|m4s|webm|m3u8)(\?.*)?$'),
          action: ContentBlockerAction(type: ContentBlockerActionType.BLOCK),
        ),
      ],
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
    onLoadStop: (c, u) => print('CW loader stop $u'),
    onReceivedError: (c, r, e) {
      if (r.isForMainFrame == true) print('CW loader err ${e.description}');
    },
    onPermissionRequest: (c, r) async => PermissionResponse(
        resources: r.resources, action: PermissionResponseAction.DENY),
  );
  // Chụp HTML của trang (bỏ mã, hình vẽ, khung quảng cáo cho gọn).
  Future<String> grab() async {
    final html = await controller
        ?.evaluateJavascript(
            source: '(function(){var d=document.documentElement.cloneNode(true);'
                "d.querySelectorAll('script,style,svg,link,noscript,iframe')"
                '.forEach(function(e){e.remove()});return d.outerHTML})()')
        .timeout(const Duration(seconds: 15), onTimeout: () => null);
    return html is String ? html : '';
  }

  try {
    print('CW loader run $url');
    await web.run();
    print('CW loader started');
    final started = DateTime.now();
    var best = '';
    var bestCount = 0;
    var same = 0;
    while (!gone && DateTime.now().difference(started) < timeout && same < 3) {
      await Future<void>.delayed(const Duration(milliseconds: 700));
      final n = await controller
          ?.evaluateJavascript(
              // Chỉ cuộn khi phim đã hiện, tránh bắt trang làm thêm lúc đang dựng.
              source: '${bestCount > 0 ? 'window.scrollBy(0, 1200);' : ''}'
                  'document.querySelectorAll(${jsonEncode(selector)}).length')
          .timeout(const Duration(seconds: 8), onTimeout: () => null);
      // Trang nặng có thể đứng hình sau khi đã hiện phim: dùng bản đã chụp.
      if (n == null && bestCount > 0) break;
      final count = n is num ? n.toInt() : 0;
      print('CW loader n=$n gone=$gone t=${DateTime.now().difference(started).inSeconds}');
      if (count > 0 && count >= bestCount) {
        // Chụp ngay khi có phim, chụp lại vài lần để kịp ảnh bìa tải trễ.
        same = count == bestCount ? same + 1 : 0;
        final snap = await grab();
        if (snap.isNotEmpty) {
          best = snap;
          bestCount = count;
        }
      } else if (bestCount > 0) {
        same++;
      }
    }
    if (best.isEmpty && !gone) best = await grab();
    print('CW loader best=${best.length} count=$bestCount gone=$gone');
    if (best.isEmpty) {
      throw const MacroError('Trang không tải xong. Kiểm tra mạng rồi thử lại.');
    }
    return best;
  } on MacroError {
    rethrow;
  } catch (_) {
    throw const MacroError('Không mở được trang.');
  } finally {
    await web.dispose();
  }
}
