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

  /// Script bỏ qua quảng cáo trên YouTube. Làm theo kiểu "cố gắng": YouTube
  /// đổi giao diện thường xuyên nên có lúc không còn tác dụng.
  static const youtubeScript = r'''
(function () {
  if (!/(^|\.)youtube\.com$/.test(location.hostname)) return;
  var wasAd = false;
  function tick() {
    var v = document.querySelector('video.html5-main-video') || document.querySelector('video');
    var ad = document.querySelector('.ad-showing');
    if (ad && v) {
      wasAd = true;
      v.muted = true;
      v.playbackRate = 16;
      if (isFinite(v.duration) && v.duration > 0) v.currentTime = v.duration;
    } else if (wasAd && v) {
      wasAd = false;
      v.muted = false;
      v.playbackRate = 1;
    }
    var skip = document.querySelector(
      '.ytp-skip-ad-button, .ytp-ad-skip-button, .ytp-ad-skip-button-modern, .ytp-ad-skip-button-container button');
    if (skip) skip.click();
    var slots = document.querySelectorAll(
      'ytd-ad-slot-renderer, ytd-in-feed-ad-layout-renderer, ytd-promoted-sparkles-web-renderer, ' +
      '#masthead-ad, ytd-display-ad-renderer, ytd-banner-promo-renderer, ytd-statement-banner-renderer');
    for (var i = 0; i < slots.length; i++) slots[i].style.display = 'none';
  }
  setInterval(tick, 400);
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

  static String _escape(String host) => host.replaceAll('.', r'\.');

  static String _hostRegex(List<String> hosts) =>
      r'^https?://([^/@?#]*\.)?(?:' +
      hosts.map(_escape).join('|') +
      r')(?:[:/?#].*)?$';

  /// Dựng luật cho WebView. [exceptHosts] là các trang người dùng tắt chặn.
  static List<ContentBlocker> buildRules({
    required Iterable<String> hosts,
    required bool cosmetic,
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
    if (cosmetic) {
      rules.add(ContentBlocker(
        trigger: ContentBlockerTrigger(
          urlFilter: '.*',
          unlessTopUrl: unless,
        ),
        action: ContentBlockerAction(
          type: ContentBlockerActionType.CSS_DISPLAY_NONE,
          selector: cosmeticSelectors.join(', '),
        ),
      ));
    }
    return rules;
  }
}
