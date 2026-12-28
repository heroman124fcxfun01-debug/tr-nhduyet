import 'dart:convert';
import 'dart:io';

import 'package:flutter_inappwebview/flutter_inappwebview.dart';
import 'package:http/http.dart' as http;
import 'package:path_provider/path_provider.dart';

/// Chặn quảng cáo cho trình duyệt: danh sách tên miền quảng cáo/theo dõi
/// (có sẵn trong app, cập nhật thêm được), ẩn khung quảng cáo bằng CSS và
/// script riêng cho YouTube. Tất cả chạy trong WebView, không cần mã Kotlin.
class AdBlock {
  AdBlock._();

  /// Nguồn danh sách tên miền bổ sung (Peter Lowe, định dạng một tên miền một dòng).
  static const extraListUrl =
      'https://pgl.yoyo.org/adservers/serverlist.php?hostformat=nohtml&showintro=0&mimetype=plaintext';

  /// Danh sách có sẵn: mạng quảng cáo, popunder, theo dõi. Không chứa tên
  /// miền hay bị dùng chung với chức năng thật của trang (đăng nhập, ảnh...).
  static const builtinHosts = <String>[
    // Google và nền tảng quảng cáo lớn
    'doubleclick.net', 'googlesyndication.com', 'googleadservices.com',
    'adservice.google.com', '2mdn.net', 'googletagservices.com',
    'google-analytics.com', 'app-measurement.com', 'amazon-adsystem.com',
    'adnxs.com', 'adsrvr.org', 'rubiconproject.com', 'pubmatic.com',
    'openx.net', 'casalemedia.com', 'indexww.com', 'criteo.com', 'criteo.net',
    'taboola.com', 'outbrain.com', 'revcontent.com', 'mgid.com',
    'zemanta.com', 'smartadserver.com', 'adform.net', 'advertising.com',
    'bidswitch.net', 'contextweb.com', 'lijit.com', 'sovrn.com',
    'sharethrough.com', 'triplelift.com', '33across.com', 'gumgum.com',
    'teads.tv', 'yieldmo.com', 'media.net', 'adsafeprotected.com',
    'moatads.com', 'doubleverify.com', 'scorecardresearch.com',
    'quantserve.com', 'quantcount.com', 'krxd.net', 'demdex.net',
    'bluekai.com', 'exelator.com', 'rlcdn.com', 'agkn.com', 'mathtag.com',
    'tapad.com', 'adroll.com', 'serving-sys.com', 'flashtalking.com',
    'innovid.com', 'spotxchange.com', 'spotx.tv', 'springserve.com',
    'fwmrm.net', 'lkqd.net', 'tremorhub.com', 'adition.com', 'yieldlab.net',
    'smaato.net', 'inmobi.com', 'applovin.com', 'adcolony.com', 'vungle.com',
    'chartboost.com', 'ironsrc.com', 'supersonicads.com', 'mopub.com',
    'startappservice.com', 'tapjoy.com', 'fyber.com', 'adsco.re',
    'adskeeper.com', 'adskeeper.co.uk', 'bidvertiser.com',
    // Popunder, chuyển hướng, thông báo đẩy rác
    'popads.net', 'popcash.net', 'propellerads.com', 'propellerclick.com',
    'exoclick.com', 'exosrv.com', 'exdynsrv.com', 'juicyads.com',
    'trafficjunky.net', 'trafficfactory.biz', 'clickadu.com',
    'hilltopads.net', 'adsterra.com', 'highperformanceformat.com',
    'highrevenuenetwork.com', 'profitablegatecpm.com',
    'effectivegatecpm.com', 'adcash.com', 'a-ads.com', 'ad-maven.com',
    'admaven.com', 'richads.com', 'monetag.com', 'galaksion.com',
    'onclickads.net', 'realsrv.com', 'tsyndicate.com', 'plugrush.com',
    'ero-advertising.com', 'adtng.com', 'twinrdsrv.com', 'adspyglass.com',
    'clickaine.com', 'pushame.com', 'notix.io', 'evadav.com',
    // Theo dõi, đo hành vi
    'hotjar.com', 'mouseflow.com', 'fullstory.com', 'crazyegg.com',
    'luckyorange.com', 'inspectlet.com', 'mixpanel.com', 'mc.yandex.ru',
    'mc.yandex.com', 'top-fwz1.mail.ru', 'counter.yadro.ru',
    // Mạng quảng cáo ở Việt Nam
    'admicro.vn', 'eclick.vn', 'adtima.vn', 'adtimaserver.vn', 'ants.vn',
    'adsplay.net', 'ambientplatform.vn', 'adnetwork.vn',
  ];

  /// Các bộ chọn CSS ẩn khung quảng cáo còn sót. Chỉ dùng mẫu hẹp để không
  /// ẩn nhầm nội dung thật.
  static const cosmeticSelectors = <String>[
    'ins.adsbygoogle',
    '.adsbygoogle',
    '[id^="google_ads"]',
    '[id^="div-gpt-ad"]',
    '[id^="ad-slot"]',
    '[data-ad-slot]',
    '[data-google-query-id]',
    'iframe[src*="doubleclick.net"]',
    'iframe[src*="googlesyndication.com"]',
    'a[href*="doubleclick.net"]',
    'a[href*="googleadservices.com"]',
    '.ad-banner',
    '.ad-container',
    '.ads-banner',
    '.banner-ads',
    '.advert-banner',
    '.popup-ads',
    '.pop-ads',
    '#ad-banner',
    '#ads-banner',
    '#popup-ads',
    '.catfish-ads',
    '.ads-catfish',
    '[class*="adsbox"]',
    '[class*="ads-wrapper"]',
    '[id*="banner-ads"]',
  ];

  /// Script chặn quảng cáo trên YouTube, chạy từ lúc trang bắt đầu tải.
  /// Cách 1 (gốc): cắt các trường quảng cáo khỏi dữ liệu trình phát trước khi
  /// YouTube đọc, nên quảng cáo không được tạo ra. Cách 2 (dự phòng): nếu vẫn
  /// lọt quảng cáo thì tua tới cuối, bấm bỏ qua và ẩn luôn nút/khung quảng cáo.
  /// Chống theo dõi: báo Global Privacy Control / Do Not Track, giảm bớt dấu vân tay thiết bị.
  static const privacyScript = r'''
(function () {
  if (window.__cwPriv) return;
  window.__cwPriv = true;
  function def(o, k, v) { try { Object.defineProperty(o, k, { get: function () { return v; }, configurable: true }); } catch (e) {} }
  var N = Navigator.prototype;
  def(N, 'globalPrivacyControl', true);
  def(N, 'doNotTrack', '1');
})();
''';

  /// Các tham số theo dõi trên link (utm_*, fbclid, gclid...), bỏ đi cho gọn và riêng tư.
  static final _trackKey = RegExp(
      r'^(utm_[a-z_]+|fbclid|gclid|gclsrc|dclid|msclkid|yclid|mc_eid|mc_cid|igshid|igsh|_hsenc|_hsmi|mkt_tok|vero_id|oly_enc_id|oly_anon_id|ref_src|ref_url|wickedid|twclid|ttclid|li_fat_id|s_cid|spm|cmpid|zanpid)$',
      caseSensitive: false);

  /// Trả về link đã bỏ tham số theo dõi, hoặc null nếu không có gì để bỏ.
  static Uri? stripTracking(Uri u) {
    if (!u.hasQuery || u.queryParametersAll.isEmpty) return null;
    final keep = <String, List<String>>{};
    var removed = false;
    u.queryParametersAll.forEach((k, v) {
      if (_trackKey.hasMatch(k)) {
        removed = true;
      } else {
        keep[k] = v;
      }
    });
    if (!removed) return null;
    if (keep.isEmpty) {
      final base = u.toString().split('#').first.split('?').first;
      return Uri.parse(u.hasFragment ? '$base#${u.fragment}' : base);
    }
    return u.replace(queryParameters: keep);
  }

  static const youtubeScript = r'''
(function () {
  if (!/(^|\.)youtube(-nocookie)?\.com$/.test(location.hostname)) return;
  if (window.__cwYt) return;
  window.__cwYt = true;
  var KEYS = ['adPlacements', 'playerAds', 'adSlots', 'adBreakHeartbeatParams'];
  function prune(o) {
    try {
      if (!o || typeof o !== 'object') return o;
      for (var i = 0; i < KEYS.length; i++) {
        if (KEYS[i] in o) { try { delete o[KEYS[i]]; } catch (e) {} }
      }
      if (o.playerResponse && typeof o.playerResponse === 'object') prune(o.playerResponse);
      if (o.response && typeof o.response === 'object') prune(o.response);
    } catch (e) {}
    return o;
  }
  try {
    var ipr;
    Object.defineProperty(window, 'ytInitialPlayerResponse', {
      configurable: true,
      get: function () { return ipr; },
      set: function (v) { ipr = prune(v); }
    });
  } catch (e) {}
  try {
    var nativeParse = JSON.parse;
    JSON.parse = function () { return prune(nativeParse.apply(this, arguments)); };
  } catch (e) {}
  try {
    var nativeJson = Response.prototype.json;
    Response.prototype.json = function () {
      return nativeJson.apply(this, arguments).then(prune);
    };
  } catch (e) {}

  var css = document.createElement('style');
  css.textContent =
    '.ytp-ad-skip-button-container,.ytp-skip-ad-button,.ytp-ad-skip-button,.ytp-ad-skip-button-modern,' +
    '.ytp-ad-overlay-container,.ytp-ad-overlay-slot,.ytp-ad-text,.ytp-ad-preview-container,' +
    '.ytp-ad-player-overlay-layout,.ytp-ad-persistent-progress-bar-container,.video-ads,' +
    'ytd-ad-slot-renderer,ytd-in-feed-ad-layout-renderer,ytd-promoted-sparkles-web-renderer,' +
    '#masthead-ad,ytd-display-ad-renderer,ytd-banner-promo-renderer,ytd-statement-banner-renderer,' +
    'ytm-promoted-sparkles-web-renderer,ytm-companion-ad-renderer,ytm-promoted-video-renderer,' +
    'ad-slot-renderer,ytm-ad-slot-renderer,ytd-player-legacy-desktop-watch-ads-renderer,' +
    'ytd-enforcement-message-view-model' +
    '{opacity:0!important;pointer-events:none!important;max-height:0!important;overflow:hidden!important}';
  (document.head || document.documentElement).appendChild(css);

  var wasAd = false;
  function tick() {
    var v = document.querySelector('video.html5-main-video') || document.querySelector('video');
    var ad = document.querySelector('.ad-showing, .ad-interrupting');
    if (ad && v) {
      wasAd = true;
      v.muted = true;
      try { v.playbackRate = 16; } catch (e) {}
      if (isFinite(v.duration) && v.duration > 0) {
        try { v.currentTime = Math.max(0, v.duration - 0.05); } catch (e) {}
      }
      var p = v.play && v.play();
      if (p && p.catch) p.catch(function () {});
    } else if (wasAd && v) {
      wasAd = false;
      v.muted = false;
      try { v.playbackRate = 1; } catch (e) {}
    }
    var skips = document.querySelectorAll(
      '.ytp-skip-ad-button, .ytp-ad-skip-button, .ytp-ad-skip-button-modern, .ytp-ad-skip-button-container button, button[class*="skip-button"]');
    for (var i = 0; i < skips.length; i++) {
      try { skips[i].click(); } catch (e) {}
    }
    var wall = document.querySelector('ytd-enforcement-message-view-model');
    if (wall) {
      try { wall.remove(); } catch (e) {}
      if (v && v.paused) { try { v.play(); } catch (e) {} }
    }
  }
  setInterval(tick, 250);
})();
''';

  static final _hostPattern = RegExp(r'^[a-z0-9]([a-z0-9\-]*[a-z0-9])?(\.[a-z0-9]([a-z0-9\-]*[a-z0-9])?)+$');

  /// Đọc nội dung danh sách tên miền: mỗi dòng một tên miền, hoặc dạng hosts
  /// ("0.0.0.0 ten-mien"). Bỏ ghi chú và dòng không hợp lệ.
  static List<String> parseHosts(String text) {
    final out = <String>{};
    for (final raw in text.split('\n')) {
      var line = raw.trim().toLowerCase();
      if (line.isEmpty || line.startsWith('#') || line.startsWith('!')) continue;
      final hash = line.indexOf('#');
      if (hash > 0) line = line.substring(0, hash).trim();
      final parts = line.split(RegExp(r'\s+'));
      final host = parts.last;
      if (host == 'localhost' || host == 'local' || host == 'broadcasthost') continue;
      if (_hostPattern.hasMatch(host)) out.add(host);
    }
    return out.toList();
  }

  static Future<File> _extraFile() async {
    final dir = await getApplicationSupportDirectory();
    return File('${dir.path}/adblock_extra.txt');
  }

  /// Danh sách bổ sung đã tải trước đó (rỗng nếu chưa tải).
  static Future<List<String>> loadExtra() async {
    try {
      final file = await _extraFile();
      if (!await file.exists()) return const [];
      return parseHosts(await file.readAsString());
    } catch (_) {
      return const [];
    }
  }

  /// Tải danh sách bổ sung về máy. Trả về số tên miền.
  static Future<int> downloadExtra() async {
    final res = await http
        .get(Uri.parse(extraListUrl))
        .timeout(const Duration(seconds: 30));
    if (res.statusCode != 200) {
      throw Exception('Máy chủ trả mã ${res.statusCode}');
    }
    final hosts = parseHosts(res.body);
    if (hosts.length < 100) {
      throw Exception('Danh sách tải về quá ngắn, bỏ qua.');
    }
    await (await _extraFile()).writeAsString(hosts.join('\n'));
    return hosts.length;
  }

  // ------------------------------------------- danh sách nâng cao (EasyList)

  /// Các danh sách định dạng Adblock Plus: quảng cáo và theo dõi.
  static const advancedSources = <String>[
    'https://easylist.to/easylist/easylist.txt',
    'https://easylist.to/easylist/easyprivacy.txt',
  ];

  static final _abpHost =
      RegExp(r'^\|\|([a-z0-9][a-z0-9.\-]*\.[a-z]{2,})\^(\$third-party)?$');
  static final _abpCss = RegExp(r'^##([.#]?[A-Za-z0-9_\-\[\]="\^\$\*~|:. >+]+)$');

  /// Đọc danh sách Adblock Plus: lấy luật chặn theo tên miền (`||ten-mien^`) và
  /// bộ chọn ẩn phần tử dùng chung (`##.ten-lop`). Bỏ qua luật có đường dẫn hay điều kiện riêng.
  static ({List<String> hosts, List<String> selectors}) parseAbp(String text) {
    final hosts = <String>{};
    final css = <String>{};
    for (final raw in text.split('\n')) {
      final line = raw.trim();
      if (line.isEmpty || line.startsWith('!') || line.startsWith('[')) continue;
      final h = _abpHost.firstMatch(line);
      if (h != null) {
        hosts.add(h.group(1)!);
        continue;
      }
      final c = _abpCss.firstMatch(line);
      if (c != null && !line.contains(':-abp') && !line.contains(':has')) {
        css.add(c.group(1)!);
      }
    }
    return (hosts: hosts.toList(), selectors: css.toList());
  }

  static Future<File> _advFile(String name) async {
    final dir = await getApplicationSupportDirectory();
    return File('${dir.path}/$name');
  }

  /// Tải các danh sách nâng cao, lưu tên miền và bộ chọn. Trả về (số tên miền, số bộ chọn).
  static Future<(int, int)> downloadAdvanced() async {
    final hosts = <String>{};
    final css = <String>{};
    for (final url in advancedSources) {
      final res =
          await http.get(Uri.parse(url)).timeout(const Duration(seconds: 60));
      if (res.statusCode != 200) {
        throw Exception('Máy chủ trả mã ${res.statusCode}');
      }
      final p = parseAbp(res.body);
      hosts.addAll(p.hosts);
      css.addAll(p.selectors);
    }
    if (hosts.length < 500) throw Exception('Danh sách tải về quá ngắn, bỏ qua.');
    // Giới hạn để không làm chậm tải trang.
    final h = hosts.take(9000).toList();
    final c = css.take(1500).toList();
    await (await _advFile('adblock_adv_hosts.txt')).writeAsString(h.join('\n'));
    await (await _advFile('adblock_adv_css.txt')).writeAsString(c.join('\n'));
    return (h.length, c.length);
  }

  static Future<(List<String>, List<String>)> loadAdvanced() async {
    try {
      final hf = await _advFile('adblock_adv_hosts.txt');
      final cf = await _advFile('adblock_adv_css.txt');
      final h = await hf.exists()
          ? (await hf.readAsString()).split('\n').where((e) => e.isNotEmpty).toList()
          : <String>[];
      final c = await cf.exists()
          ? (await cf.readAsString()).split('\n').where((e) => e.isNotEmpty).toList()
          : <String>[];
      return (h, c);
    } catch (_) {
      return (<String>[], <String>[]);
    }
  }

  static String _escape(String host) => host.replaceAll('.', r'\.');

  static String _hostRegex(List<String> hosts) =>
      r'^https?://([^/@?#]*\.)?(?:' +
      hosts.map(_escape).join('|') +
      r')(?:[:/?#].*)?$';

  /// Dấu cho bản vá thư viện (tool/va_inappwebview.py): tab lướt web không để bộ chặn
  /// trả trang trắng cho chính trang đang mở; phần Dart tự quyết và báo cho người dùng.
  static final mainFrameMarker = ContentBlocker(
    trigger: ContentBlockerTrigger(urlFilter: 'catweb-allow-main-frame'),
    action: ContentBlockerAction(type: ContentBlockerActionType.BLOCK),
  );

  /// Dựng luật chặn theo tên miền cho WebView. [exceptHosts] là các trang người dùng tắt chặn.
  static List<ContentBlocker> buildRules({
    required Iterable<String> hosts,
    List<String> exceptHosts = const [],
  }) {
    final unique = hosts.toSet().toList()..sort();
    final unless = exceptHosts.isEmpty
        ? <String>[]
        : [_hostRegex(exceptHosts.toList())];
    final rules = <ContentBlocker>[];
    const chunk = 120;
    for (var i = 0; i < unique.length; i += chunk) {
      final part = unique.sublist(
          i, i + chunk > unique.length ? unique.length : i + chunk);
      rules.add(ContentBlocker(
        trigger: ContentBlockerTrigger(
          urlFilter: _hostRegex(part),
          unlessTopUrl: unless,
        ),
        action: ContentBlockerAction(type: ContentBlockerActionType.BLOCK),
      ));
    }
    return rules;
  }

  /// Ẩn khung quảng cáo còn sót bằng một bảng kiểu gắn một lần lúc trang bắt đầu tải.
  /// (Luật CSS_DISPLAY_NONE của thư viện chạy lại cho TỪNG tệp tải về, làm trang đơ, ấn không ăn.)
  static String cosmeticScript(List<String> selectors, List<String> exceptHosts) => '''
(function () {
  if (window.__cwHide) return;
  window.__cwHide = true;
  var ex = ${jsonEncode(exceptHosts)}, h = location.hostname;
  for (var i = 0; i < ex.length; i++) {
    if (h === ex[i] || h.slice(-ex[i].length - 1) === '.' + ex[i]) return;
  }
  var list = ${jsonEncode(selectors)};
  function fill(sheet) {
    for (var i = 0; i < list.length; i++) {
      try { sheet.insertRule(list[i] + '{display:none!important}', sheet.cssRules.length); } catch (e) {}
    }
  }
  try {
    var s = new CSSStyleSheet();
    fill(s);
    document.adoptedStyleSheets = Array.prototype.slice.call(document.adoptedStyleSheets).concat([s]);
  } catch (e) {
    var add = function () {
      var st = document.createElement('style');
      (document.head || document.documentElement).appendChild(st);
      if (st.sheet) fill(st.sheet);
    };
    if (document.documentElement) add(); else document.addEventListener('DOMContentLoaded', add);
  }
})();
''';
}
