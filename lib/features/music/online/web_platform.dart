import 'dart:async';
import 'dart:collection';

import 'package:flutter/material.dart';
import 'package:flutter_inappwebview/flutter_inappwebview.dart';

import '../../../core/bg_audio.dart';
import '../../web/adblock.dart';
import '../../web/web_state.dart';
import '../../web/web_tools.dart';
import 'web_now.dart';
import '../../../core/widgets/lumia_dots.dart';

/// Địa chỉ trang web chính thức của từng nguồn nhạc.
const Map<String, String> kMusicWeb = {
  'zing': 'https://zingmp3.vn/',
  'nct': 'https://www.nhaccuatui.com/',
  'ytmusic': 'https://music.youtube.com/',
  'spotify': 'https://open.spotify.com/',
};

// Zing tự khai bề ngang bằng màn điện thoại nên bản máy tính bị phóng to, mất nửa bên phải.
// Ép bề ngang 900 điểm để WebView thu cả trang cho vừa màn (vẫn phóng được bằng hai ngón).
const String _kZingFit = '''
(function(){
  function fit(){
    var m=document.querySelector('meta[name="viewport"]');
    if(!m){m=document.createElement('meta');m.name='viewport';document.head.appendChild(m);}
    if(m.getAttribute('content')!=='width=900')m.setAttribute('content','width=900');
  }
  fit();
  new MutationObserver(fit).observe(document.head,{childList:true,subtree:true,attributes:true,attributeFilter:['content']});
})();
''';

/// Các trang nhạc chạy ngay trong mục Music. Trang đã mở được giữ nguyên (chuyển mục vẫn phát tiếp,
/// đăng nhập được nhớ); trang chưa chọn lần nào thì chưa tải.
class MusicWebHost extends StatefulWidget {
  const MusicWebHost({super.key, required this.platform});

  /// null = đang ở Thư viện (các trang vẫn sống nhưng ẩn).
  final String? platform;

  @override
  State<MusicWebHost> createState() => MusicWebHostState();
}

class MusicWebHostState extends State<MusicWebHost> {
  final Map<String, InAppWebViewController> _ctl = {};
  final Set<String> _opened = {};
  // Zing MP3 luôn xem kiểu máy tính (bản điện thoại đẩy sang app riêng), không có nút đổi lại.
  final Set<String> _desktop = {'zing'};
  final Map<String, ValueNotifier<double>> _progress = {};

  InAppWebViewController? get _cur => _ctl[widget.platform];

  /// Lùi một bước trong trang đang xem. Trả về false nếu không còn gì để lùi.
  Future<bool> back() async {
    final c = _cur;
    if (c == null || !await c.canGoBack()) return false;
    await c.goBack();
    return true;
  }

  void home() {
    final url = kMusicWeb[widget.platform];
    if (url != null) _cur?.loadUrl(urlRequest: URLRequest(url: WebUri(url)));
  }

  void reload() => _cur?.reload();

  bool get desktop => _desktop.contains(widget.platform);

  Future<void> toggleDesktop() async {
    final p = widget.platform;
    final c = _cur;
    if (p == null || c == null) return;
    final on = !_desktop.remove(p);
    if (on) _desktop.add(p);
    await c.setSettings(settings: _settings(p));
    await c.reload();
  }

  InAppWebViewSettings _settings(String p) => InAppWebViewSettings(
        // Vẽ bằng lớp view gốc của Android: lướt trang nhạc mượt như trình duyệt, không qua lớp ảnh trung gian.
        useHybridComposition: true,
        // Chỗ trang chưa vẽ kịp thì lộ nền tối của app, không chớp trắng.
        transparentBackground: true,
        javaScriptEnabled: true,
        domStorageEnabled: true,
        thirdPartyCookiesEnabled: true,
        mediaPlaybackRequiresUserGesture: false,
        allowBackgroundAudioPlaying: true,
        useShouldOverrideUrlLoading: true,
        supportMultipleWindows: false,
        allowFileAccess: false,
        allowContentAccess: false,
        // Cùng bộ chặn quảng cáo của mục Web (tắt / bật chung trong cài đặt chặn quảng cáo).
        contentBlockers: WebState.instance.rules,
        safeBrowsingEnabled: true,
        useWideViewPort: true,
        loadWithOverviewMode: true,
        preferredContentMode:
            _desktop.contains(p) ? UserPreferredContentMode.DESKTOP : UserPreferredContentMode.MOBILE,
      );

  String? _pending;
  Timer? _openT;

  void _openLater(String p) {
    if (_pending == p) return;
    _pending = p;
    _openT?.cancel();
    _openT = Timer(const Duration(milliseconds: 340), () {
      _pending = null;
      if (mounted) setState(() => _opened.add(p));
    });
  }

  // Trang đã hiện được lần đầu: gỡ màn phủ và không phủ lại khi chuyển trang bên trong.
  final Map<String, ValueNotifier<bool>> _ready = {};

  // Nền đen, chấm trắng kiểu Lumia: dùng cho cả lúc chờ tạo trang lẫn lúc trang đang dựng.
  static const Widget _wait = ColoredBox(
    color: Color(0xFF0F0F0F),
    child: Center(child: LumiaDots(count: 5)),
  );

  // Tải xong vẫn còn vòng xoay riêng của trang: chờ thêm một nhịp rồi mới gỡ màn phủ.
  void _reveal(ValueNotifier<bool> ready, int ms) => Timer(Duration(milliseconds: ms), () {
        if (mounted) ready.value = true;
      });

  Widget _view(String p) {
    final ready = _ready.putIfAbsent(p, () => ValueNotifier<bool>(false));
    final progress = _progress.putIfAbsent(p, () => ValueNotifier<double>(0));
    return Stack(
      key: ValueKey(p),
      children: [
        InAppWebView(
          initialUrlRequest: URLRequest(url: WebUri(kMusicWeb[p]!)),
          initialSettings: _settings(p),
          initialUserScripts: UnmodifiableListView<UserScript>([
            // YouTube Music: dùng lại đúng đoạn bỏ quảng cáo của mục YouTube.
            if (p == 'ytmusic' && WebState.instance.adblock && WebState.instance.youtubeAds)
              UserScript(source: AdBlock.youtubeScript, injectionTime: UserScriptInjectionTime.AT_DOCUMENT_START),
            // Khung nhạc nổi và thông báo điều khiển.
            UserScript(source: WebNow.js, injectionTime: UserScriptInjectionTime.AT_DOCUMENT_START),
            // Giữ trang phát tiếp khi thoát app (YouTube Music không cho phát nền nên không thêm).
            if (p != 'ytmusic')
              UserScript(source: BgAudio.js, injectionTime: UserScriptInjectionTime.AT_DOCUMENT_START),
            if (p == 'zing')
              UserScript(source: _kZingFit, injectionTime: UserScriptInjectionTime.AT_DOCUMENT_END),
          ]),
          onWebViewCreated: (c) {
            _ctl[p] = c;
            // Mạng yếu, trang không báo tải xong: vẫn gỡ màn phủ sau 10 giây.
            _reveal(ready, 10000);
          },
          onProgressChanged: (c, v) {
            progress.value = v / 100;
          },
          onLoadStop: (c, url) => _reveal(ready, 1200),
          onConsoleMessage: (c, m) => WebNow.instance.onMessage(c, p, m.message),
          // Trang hay đòi mở app riêng (spotify:, intent:...): chặn lại, ở yên trong web.
          shouldOverrideUrlLoading: (c, a) async {
            final s = a.request.url?.scheme ?? '';
            return s == 'http' || s == 'https' || s == 'about' || s == 'blob' || s == 'data'
                ? NavigationActionPolicy.ALLOW
                : NavigationActionPolicy.CANCEL;
          },
          onCreateWindow: (c, a) async => false,
          // Cho phép phát nội dung có bản quyền (DRM) mà Spotify cần.
          onPermissionRequest: (c, req) =>
              handleWebPermission(context, req.origin.host, req),
        ),
        // Màn chờ che lúc trang còn dựng dở, rồi mờ đi một lần.
        ValueListenableBuilder<bool>(
          valueListenable: ready,
          builder: (context, on, _) => IgnorePointer(
            ignoring: on,
            child: AnimatedSwitcher(
              duration: const Duration(milliseconds: 260),
              child: on
                  ? const SizedBox.shrink()
                  : const SizedBox.expand(child: _wait),
            ),
          ),
        ),
        ValueListenableBuilder<double>(
          valueListenable: progress,
          builder: (_, v, __) => v >= 1
              ? const SizedBox.shrink()
              : LinearProgressIndicator(value: v == 0 ? null : v, minHeight: 2),
        ),
      ],
    );
  }

  @override
  void dispose() {
    _openT?.cancel();
    for (final n in _progress.values) {
      n.dispose();
    }
    for (final n in _ready.values) {
      n.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final p = widget.platform;
    // Tạo WebView rất nặng: đợi thanh và trang trượt xong rồi mới tạo, để chuyển mục không khựng.
    if (p != null && kMusicWeb.containsKey(p) && !_opened.contains(p)) _openLater(p);
    final list = _opened.toList();
    final at = p == null ? -1 : list.indexOf(p);
    // Đang chờ tạo trang: hiện vòng xoay, các trang đã mở vẫn giữ nguyên bên dưới.
    final waiting = p != null && kMusicWeb.containsKey(p) && at < 0;
    final pages = Offstage(
      offstage: at < 0,
      child: IndexedStack(
        index: at < 0 ? 0 : at,
        sizing: StackFit.expand,
        children: [for (final x in list) _view(x)],
      ),
    );
    return Stack(
      fit: StackFit.passthrough,
      children: [
        if (list.isNotEmpty) pages,
        if (waiting) const Positioned.fill(child: _wait),
      ],
    );
  }
}
