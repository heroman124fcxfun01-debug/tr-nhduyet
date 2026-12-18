import 'dart:collection';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_inappwebview/flutter_inappwebview.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/theme/app_colors.dart';
import '../../core/theme/app_theme.dart';
import '../../core/toast.dart';
import '../../core/widgets/neo_components.dart';
import '../../core/widgets/neo_controls.dart';
import 'adblock.dart';
import 'start_page.dart';
import 'web_sheets.dart';
import 'web_state.dart';

/// Mục Web: trình duyệt nhiều tab có chặn quảng cáo.
class WebScreen extends StatefulWidget {
  const WebScreen({super.key, required this.immersive});

  /// Bật khi một video trên trang chuyển sang toàn màn hình: ẩn dock.
  final ValueNotifier<bool> immersive;

  @override
  State<WebScreen> createState() => _WebScreenState();
}

class _WebScreenState extends State<WebScreen> {
  final web = WebState.instance;
  final List<BrowserTab> _tabs = [];
  int _current = 0;
  int _nextId = 1;
  int _appliedVersion = -1;
  final _address = TextEditingController();
  final _addressFocus = FocusNode();
  final _find = TextEditingController();
  bool _finding = false;

  BrowserTab get _tab => _tabs[_current];

  @override
  void initState() {
    super.initState();
    _tabs.add(BrowserTab(id: _nextId++));
    web.addListener(_onSettings);
    web.backHandler = _onBack;
    _addressFocus.addListener(_syncAddress);
    web.load().then((_) {
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    web.removeListener(_onSettings);
    if (web.backHandler == _onBack) web.backHandler = null;
    _address.dispose();
    _addressFocus.dispose();
    _find.dispose();
    super.dispose();
  }

  // ------------------------------------------------------------- cài đặt

  InAppWebViewSettings _settingsFor(BrowserTab t) => InAppWebViewSettings(
        javaScriptEnabled: true,
        javaScriptCanOpenWindowsAutomatically: !web.blockPopups,
        supportMultipleWindows: true,
        useShouldOverrideUrlLoading: true,
        useOnDownloadStart: true,
        mediaPlaybackRequiresUserGesture: false,
        allowsInlineMediaPlayback: true,
        incognito: t.incognito,
        domStorageEnabled: true,
        thirdPartyCookiesEnabled: !(web.adblock && web.blockThirdPartyCookies),
        builtInZoomControls: true,
        displayZoomControls: false,
        supportZoom: true,
        preferredContentMode: web.desktop
            ? UserPreferredContentMode.DESKTOP
            : UserPreferredContentMode.MOBILE,
        contentBlockers: web.rules,
      );

  /// Cài đặt đổi (luật chặn, chế độ máy tính): áp lại cho mọi tab đang mở.
  void _onSettings() {
    if (web.ruleVersion != _appliedVersion) {
      _appliedVersion = web.ruleVersion;
      for (final t in _tabs) {
        final c = t.controller;
        if (c == null) continue;
        c.setSettings(settings: _settingsFor(t));
      }
    }
    if (mounted) setState(() {});
  }

  // --------------------------------------------------------------- tab

  void _newTab({bool incognito = false, String url = ''}) {
    setState(() {
      _tabs.add(BrowserTab(id: _nextId++, url: url, incognito: incognito));
      _current = _tabs.length - 1;
    });
    _syncAddress();
    if (url.isEmpty) _addressFocus.requestFocus();
  }

  void _closeTab(int index) {
    setState(() {
      _tabs.removeAt(index);
      if (_tabs.isEmpty) {
        _tabs.add(BrowserTab(id: _nextId++));
        _current = 0;
      } else if (_current >= _tabs.length) {
        _current = _tabs.length - 1;
      } else if (index < _current) {
        _current--;
      }
    });
    _syncAddress();
  }

  void _select(int index) {
    setState(() => _current = index);
    _syncAddress();
  }

  // ----------------------------------------------------------- địa chỉ

  void _syncAddress() {
    if (_tabs.isEmpty) return;
    if (_addressFocus.hasFocus) {
      _address.selection =
          TextSelection(baseOffset: 0, extentOffset: _address.text.length);
      return;
    }
    final t = _tab;
    _address.text = t.isStart ? '' : t.url;
  }

  void _go(String input) {
    final url = web.resolve(input);
    if (url.isEmpty) return;
    _addressFocus.unfocus();
    _openInCurrent(url);
  }

  void _openInCurrent(String url) {
    final t = _tab;
    if (t.isStart || t.controller == null) {
      setState(() {
        t.url = url;
        t.title = '';
      });
    } else {
      t.controller!.loadUrl(urlRequest: URLRequest(url: WebUri(url)));
    }
    _syncAddress();
  }

  bool _onBack() {
    if (_finding) {
      _closeFind();
      return true;
    }
    if (_addressFocus.hasFocus) {
      _addressFocus.unfocus();
      return true;
    }
    final t = _tab;
    if (t.canBack && t.controller != null) {
      t.controller!.goBack();
      return true;
    }
    if (_tabs.length > 1 || !t.isStart) {
      _closeTab(_current);
      return true;
    }
    return false;
  }

  // ---------------------------------------------------------- tìm trong trang

  void _openFind() {
    if (_tab.isStart) return;
    setState(() => _finding = true);
  }

  void _closeFind() {
    _tab.controller?.clearMatches();
    _find.clear();
    setState(() => _finding = false);
  }

  // --------------------------------------------------------------- menu

  String _siteOf(String host) {
    final parts = host.split('.');
    if (parts.length <= 2) return host;
    const second = {'co', 'com', 'net', 'org', 'gov', 'edu'};
    final n = parts[parts.length - 2].length <= 3 &&
            second.contains(parts[parts.length - 2])
        ? 3
        : 2;
    return parts.sublist(parts.length - n).join('.');
  }

  Future<void> _clearData() async {
    final ok = await showNeoFloatingDialog<bool>(
      context: context,
      builder: (ctx) => Padding(
        padding: const EdgeInsets.all(18),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Text('Xóa dữ liệu duyệt web?',
                style: TextStyle(fontSize: 17, fontWeight: FontWeight.w900)),
            const SizedBox(height: 8),
            const Text(
                'Xóa cookie, bộ nhớ đệm và lịch sử. Bạn sẽ bị đăng xuất khỏi các trang. Yêu thích được giữ lại.',
                style: TextStyle(fontSize: 13.5, height: 1.4)),
            const SizedBox(height: 16),
            Row(
              children: [
                Expanded(
                  child: NeoBlockButton(
                      text: 'Hủy', onTap: () => Navigator.of(ctx).pop(false)),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: NeoBlockButton(
                    text: 'Xóa',
                    fill: AppColors.coralRed,
                    foreground: Colors.white,
                    onTap: () => Navigator.of(ctx).pop(true),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
    if (ok != true) return;
    await CookieManager.instance().deleteAllCookies();
    await InAppWebViewController.clearAllCache();
    web.clearHistory();
    if (mounted) showToast(context, 'Đã xóa dữ liệu duyệt web.');
  }

  void _menu() {
    final t = _tab;
    final marked = web.isBookmarked(t.url);
    showNeoMenu(context, [
      NeoMenuItem('Tab mới', Icons.add_box_outlined, _newTab),
      NeoMenuItem('Tab riêng tư (thử nghiệm)', Icons.visibility_off_outlined,
          () => _newTab(incognito: true)),
      if (!t.isStart)
        NeoMenuItem(marked ? 'Bỏ yêu thích' : 'Thêm vào yêu thích',
            marked ? Icons.star_rounded : Icons.star_border_rounded, () {
          web.toggleBookmark(t.label, t.url);
          setState(() {});
        }),
      NeoMenuItem('Yêu thích và lịch sử', Icons.bookmarks_outlined, () {
        showBookmarksAndHistory(context, onOpen: _openInCurrent);
      }),
      if (!t.isStart)
        NeoMenuItem('Tìm trong trang', Icons.find_in_page_outlined, _openFind),
      NeoMenuItem(
          web.desktop ? 'Tắt trang web máy tính' : 'Bật trang web máy tính',
          Icons.desktop_windows_outlined,
          () {
        web.setDesktop(!web.desktop);
        for (final tab in _tabs) {
          tab.controller?.reload();
        }
      }),
      NeoMenuItem('Chặn quảng cáo', Icons.shield_outlined, _shield),
      if (!t.isStart)
        NeoMenuItem('Sao chép địa chỉ', Icons.copy_rounded, () {
          Clipboard.setData(ClipboardData(text: t.url));
          showToast(context, 'Đã sao chép địa chỉ.');
        }),
      NeoMenuItem('Xóa dữ liệu duyệt web', Icons.delete_sweep_outlined,
          _clearData,
          color: AppColors.coralRed),
    ]);
  }

  void _shield() => showShieldSheet(context, host: _tab.host);

  // ---------------------------------------------------------- thanh trên

  Widget _topBar(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final t = _tab;
    final shieldOn = web.adblock && !(t.host.isNotEmpty && web.isExcepted(t.host));
    return Padding(
      padding: const EdgeInsets.fromLTRB(10, 8, 10, 6),
      child: Row(
        children: [
          NeoCircleIconButton(
            size: 34,
            enabled: t.canBack,
            onTap: () => t.controller?.goBack(),
            child: const Icon(Icons.arrow_back_ios_new_rounded, size: 15),
          ),
          const SizedBox(width: 6),
          NeoCircleIconButton(
            size: 34,
            enabled: t.canForward,
            onTap: () => t.controller?.goForward(),
            child: const Icon(Icons.arrow_forward_ios_rounded, size: 15),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Container(
              height: 40,
              padding: const EdgeInsets.only(left: 4, right: 4),
              decoration: neoCapsuleDecoration(context),
              child: Row(
                children: [
                  GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTap: _shield,
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 6),
                      child: Icon(
                        shieldOn ? Icons.shield_rounded : Icons.shield_outlined,
                        size: 19,
                        color: shieldOn
                            ? AppColors.emeraldGreen
                            : cs.onSurfaceVariant,
                      ),
                    ),
                  ),
                  Expanded(
                    child: TextField(
                      controller: _address,
                      focusNode: _addressFocus,
                      keyboardType: TextInputType.url,
                      textInputAction: TextInputAction.go,
                      autocorrect: false,
                      enableSuggestions: false,
                      style: const TextStyle(fontSize: 13.5),
                      decoration: const InputDecoration(
                        isDense: true,
                        filled: false,
                        border: InputBorder.none,
                        enabledBorder: InputBorder.none,
                        focusedBorder: InputBorder.none,
                        contentPadding: EdgeInsets.zero,
                        hintText: 'Tìm kiếm hoặc nhập địa chỉ',
                      ),
                      onSubmitted: _go,
                    ),
                  ),
                  if (!t.isStart)
                    GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      onTap: () {
                        if (t.loading) {
                          t.controller?.stopLoading();
                        } else {
                          t.controller?.reload();
                        }
                      },
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 8),
                        child: Icon(
                            t.loading
                                ? Icons.close_rounded
                                : Icons.refresh_rounded,
                            size: 19),
                      ),
                    ),
                ],
              ),
            ),
          ),
          const SizedBox(width: 8),
          NeoCircleIconButton(
            size: 34,
            onTap: () => showTabSwitcher(
              context,
              tabs: _tabs,
              current: _current,
              onSelect: _select,
              onClose: _closeTab,
              onNew: _newTab,
              onNewPrivate: () => _newTab(incognito: true),
            ),
            child: Text('${_tabs.length}',
                style:
                    const TextStyle(fontSize: 12, fontWeight: FontWeight.w900)),
          ),
          const SizedBox(width: 6),
          NeoCircleIconButton(
            size: 34,
            onTap: _menu,
            child: const Icon(Icons.more_vert_rounded, size: 18),
          ),
        ],
      ),
    );
  }

  Widget _findBar(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(10, 0, 10, 6),
      child: Row(
        children: [
          Expanded(
            child: Container(
              height: 38,
              padding: const EdgeInsets.symmetric(horizontal: 12),
              decoration: neoCapsuleDecoration(context),
              alignment: Alignment.center,
              child: TextField(
                controller: _find,
                autofocus: true,
                textInputAction: TextInputAction.search,
                style: const TextStyle(fontSize: 13.5),
                decoration: const InputDecoration(
                  isDense: true,
                  filled: false,
                  border: InputBorder.none,
                  enabledBorder: InputBorder.none,
                  focusedBorder: InputBorder.none,
                  contentPadding: EdgeInsets.zero,
                  hintText: 'Tìm trong trang',
                ),
                onChanged: (v) => _tab.controller?.findAllAsync(find: v),
                onSubmitted: (_) => _tab.controller?.findNext(forward: true),
              ),
            ),
          ),
          const SizedBox(width: 6),
          NeoCircleIconButton(
            size: 32,
            onTap: () => _tab.controller?.findNext(forward: false),
            child: const Icon(Icons.keyboard_arrow_up_rounded, size: 20),
          ),
          const SizedBox(width: 6),
          NeoCircleIconButton(
            size: 32,
            onTap: () => _tab.controller?.findNext(forward: true),
            child: const Icon(Icons.keyboard_arrow_down_rounded, size: 20),
          ),
          const SizedBox(width: 6),
          NeoCircleIconButton(
            size: 32,
            onTap: _closeFind,
            child: const Icon(Icons.close_rounded, size: 17),
          ),
        ],
      ),
    );
  }

  // ------------------------------------------------------------- WebView

  Future<NavigationActionPolicy> _onNavigate(
      BrowserTab t, NavigationAction action) async {
    final uri = action.request.url;
    if (uri == null) return NavigationActionPolicy.ALLOW;
    final scheme = uri.scheme;
    if (scheme == 'tel' || scheme == 'mailto' || scheme == 'sms') {
      launchUrl(Uri.parse(uri.toString()), mode: LaunchMode.externalApplication);
      return NavigationActionPolicy.CANCEL;
    }
    const allowed = {'http', 'https', 'about', 'data', 'blob', 'javascript'};
    if (!allowed.contains(scheme)) {
      // intent://, market://... thường là quảng cáo ép mở app khác.
      return NavigationActionPolicy.CANCEL;
    }
    if (web.adblock &&
        web.blockRedirects &&
        action.isForMainFrame &&
        action.hasGesture == false &&
        action.isRedirect != true) {
      final from = Uri.tryParse(t.url)?.host ?? '';
      final to = uri.host;
      if (from.isNotEmpty &&
          to.isNotEmpty &&
          !web.isExcepted(from) &&
          _siteOf(from) != _siteOf(to)) {
        if (mounted) showToast(context, 'Đã chặn trang tự chuyển sang $to');
        return NavigationActionPolicy.CANCEL;
      }
    }
    return NavigationActionPolicy.ALLOW;
  }

  Widget _webView(BrowserTab t) {
    final scripts = web.adblock && web.youtubeAds
        ? UnmodifiableListView<UserScript>([
            UserScript(
              source: AdBlock.youtubeScript,
              injectionTime: UserScriptInjectionTime.AT_DOCUMENT_END,
              forMainFrameOnly: true,
            ),
          ])
        : UnmodifiableListView<UserScript>([]);
    return InAppWebView(
      key: ValueKey('tab${t.id}'),
      windowId: t.windowId,
      initialUrlRequest:
          t.windowId == null ? URLRequest(url: WebUri(t.url)) : null,
      initialSettings: _settingsFor(t),
      initialUserScripts: scripts,
      onWebViewCreated: (c) => t.controller = c,
      onLoadStart: (c, url) {
        if (!mounted) return;
        setState(() {
          t.loading = true;
          t.progress = 0;
          if (url != null) t.url = url.toString();
        });
        if (identical(t, _tab)) _syncAddress();
      },
      onUpdateVisitedHistory: (c, url, isReload) {
        if (!mounted || url == null) return;
        t.url = url.toString();
        if (identical(t, _tab)) _syncAddress();
      },
      onProgressChanged: (c, p) {
        if (!mounted) return;
        setState(() => t.progress = p / 100);
      },
      onTitleChanged: (c, title) {
        if (!mounted) return;
        setState(() => t.title = title ?? '');
      },
      onLoadStop: (c, url) async {
        final back = await c.canGoBack();
        final fwd = await c.canGoForward();
        if (!mounted) return;
        setState(() {
          t.loading = false;
          t.progress = 1;
          t.canBack = back;
          t.canForward = fwd;
          if (url != null) t.url = url.toString();
        });
        if (!t.incognito) web.addHistory(t.title, t.url);
        if (identical(t, _tab)) _syncAddress();
      },
      shouldOverrideUrlLoading: (c, action) => _onNavigate(t, action),
      onCreateWindow: (c, action) async {
        if (!mounted) return false;
        setState(() {
          _tabs.add(BrowserTab(
              id: _nextId++,
              windowId: action.windowId,
              incognito: t.incognito));
          _current = _tabs.length - 1;
        });
        return true;
      },
      onCloseWindow: (c) {
        final i = _tabs.indexOf(t);
        if (i >= 0 && mounted) _closeTab(i);
      },
      onDownloadStartRequest: (c, req) async {
        final uri = Uri.tryParse(req.url.toString());
        if (uri == null) return;
        if (mounted) showToast(context, 'Đang chuyển tệp sang trình tải của hệ thống.');
        launchUrl(uri, mode: LaunchMode.externalApplication);
      },
      onPermissionRequest: (c, req) async => PermissionResponse(
          resources: req.resources, action: PermissionResponseAction.DENY),
      onGeolocationPermissionsShowPrompt: (c, origin) async =>
          GeolocationPermissionShowPromptResponse(
              origin: origin, allow: false, retain: false),
      onEnterFullscreen: (c) {
        widget.immersive.value = true;
        SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky);
      },
      onExitFullscreen: (c) {
        widget.immersive.value = false;
        SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
      },
    );
  }

  Widget _body(BrowserTab t) {
    if (t.isStart) {
      return StartPage(
        onOpen: (url) => _openInCurrent(url),
        onFocusAddress: () => _addressFocus.requestFocus(),
      );
    }
    return _webView(t);
  }

  @override
  Widget build(BuildContext context) {
    final t = _tab;
    return ValueListenableBuilder<bool>(
      valueListenable: widget.immersive,
      builder: (context, immersive, _) => Scaffold(
        body: SafeArea(
          bottom: false,
          top: !immersive,
          child: Column(
            children: [
              if (!immersive) _topBar(context),
              if (!immersive && _finding) _findBar(context),
              if (!immersive)
                SizedBox(
                  height: 3,
                  child: t.loading
                      ? LinearProgressIndicator(
                          value: t.progress <= 0 ? null : t.progress,
                          minHeight: 3,
                          color: AppColors.cobaltBlue,
                          backgroundColor: Colors.transparent,
                        )
                      : null,
                ),
              Expanded(
                child: IndexedStack(
                  index: _current,
                  children: [for (final tab in _tabs) _body(tab)],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
