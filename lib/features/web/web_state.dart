import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';
import 'dart:ui' show Color;

import 'package:flutter/foundation.dart';
import 'package:flutter_inappwebview/flutter_inappwebview.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../core/bg_audio.dart';
import 'adblock.dart';
import 'web_skin.dart';
import 'page_translate.dart';

/// Công cụ tìm kiếm khi gõ chữ vào thanh địa chỉ.
class SearchEngine {
  const SearchEngine(this.key, this.name, this.template);
  final String key;
  final String name;
  final String template;

  static const all = <SearchEngine>[
    SearchEngine('duckduckgo', 'DuckDuckGo', 'https://duckduckgo.com/?q=%s'),
    SearchEngine('brave', 'Brave Search', 'https://search.brave.com/search?q=%s'),
    SearchEngine('google', 'Google', 'https://www.google.com/search?q=%s'),
    SearchEngine('bing', 'Bing', 'https://www.bing.com/search?q=%s'),
  ];

  static SearchEngine byKey(String key) =>
      all.firstWhere((e) => e.key == key, orElse: () => all.first);
}

class Bookmark {
  Bookmark(this.title, this.url);
  final String title;
  final String url;

  Map<String, dynamic> toJson() => {'title': title, 'url': url};
  factory Bookmark.fromJson(Map<String, dynamic> j) =>
      Bookmark('${j['title'] ?? ''}', '${j['url'] ?? ''}');
}

class HistoryEntry {
  HistoryEntry(this.title, this.url, this.time);
  final String title;
  final String url;
  final int time;

  Map<String, dynamic> toJson() => {'title': title, 'url': url, 'time': time};
  factory HistoryEntry.fromJson(Map<String, dynamic> j) => HistoryEntry(
      '${j['title'] ?? ''}',
      '${j['url'] ?? ''}',
      int.tryParse('${j['time']}') ?? 0);
}

/// Một tab của trình duyệt.
class BrowserTab {
  /// Vị trí cuộn gần nhất, để biết người dùng đang cuộn.
  int lastScrollY = 0;

  BrowserTab({
    required this.id,
    this.url = '',
    this.incognito = false,
    this.windowId,
  });

  final int id;
  String url;
  String title = '';
  double progress = 0;
  bool loading = false;
  bool canBack = false;
  bool canForward = false;
  final bool incognito;

  /// Mở từ một trang nguồn: xem phim trong tab này thì tự lưu vào Tủ phim.
  bool fromSource = false;

  /// Mở từ mục Phim (trang nguồn, bìa phim): quay ra là đóng luôn, khỏi chất đống tab.
  bool temporary = false;

  /// Mở lúc đang ở mục Macro: lùi ở trang đầu thì trả về đó.
  bool backToHub = false;

  /// Trạng thái ghi tiến độ: trang đang theo dõi, phút cần tua tới (giây), số lần đã tua,
  /// lúc tua và lúc lưu gần nhất (mili giây), đang lưu dở.
  String watchUrl = '';
  double resumeAt = 0;
  int resumeTries = 0;
  int resumeSentAt = 0;
  int savedAt = 0;
  bool watchBusy = false;

  /// Dịch đè lên trang (chỉ tạo khi người dùng bật lần đầu trong tab này).
  PageTranslator? translator;

  /// Đang tự bấm xem phim sau khi người dùng bấm bìa (xem AutoWatch).
  Timer? autoTimer;
  DateTime? autoUntil;
  final Set<String> autoClicked = {};

  /// Tab đã ghim: không đóng nhầm được, phải bỏ ghim trước.
  bool pinned = false;

  /// Tab do một trang mở ra (target=_blank): WebView phải gắn vào cửa sổ này.
  /// Về trang chủ thì bỏ liên kết này (đặt null) để tab thành tab thường.
  int? windowId;

  /// Tab đã mở ra cửa sổ này, chỉ giữ cho tới khi biết nó không phải quảng cáo.
  BrowserTab? opener;

  /// Màu phần trên cùng của trang đang xem (tô dải thanh trạng thái cho liền khối). null = chưa đo.
  Color? chrome;
  Timer? chromeT;

  /// Tab mở từ bìa trong Tủ phim: đổi trang cùng trang web thì lưu link mới cho bìa.
  String? shelfKey;
  InAppWebViewController? controller;

  /// Ảnh chụp trang gần nhất cho màn chọn tab (chỉ giữ trong bộ nhớ, không ghi ra máy).
  Uint8List? thumb;

  /// Tăng mỗi lần khung web của tab bị bỏ (về trang chủ). Khung cũ còn gọi lại muộn thì bỏ qua,
  /// nếu không nó đặt lại địa chỉ và tab bật về trang vừa rời.
  int gen = 0;

  /// Trang đang ở đầu và người dùng kéo quá đầu (để kéo xuống tải lại).
  bool overTop = false;

  /// Ngôn ngữ trang khai báo (để hiện nút dịch).
  String lang = '';

  /// Link thật người dùng vừa tự chạm vào (để không chặn nhầm thành quảng cáo).
  String tapped = '';
  DateTime tappedAt = DateTime(0);

  /// Người dùng vừa bấm "Vẫn mở": cho qua mọi bước chuyển trang tới lúc này.
  DateTime trustUntil = DateTime(0);

  /// Lỗi tải trang (rỗng nếu không lỗi) và host bị lỗi chứng chỉ (chứng chỉ sai).
  String error = '';
  String sslHost = '';

  /// Host vừa được tự nâng http→https (nếu lỗi thì quay lại http).
  String upgradedHost = '';

  bool get isStart => url.isEmpty && windowId == null;

  String get host {
    final h = Uri.tryParse(url)?.host ?? '';
    return h.startsWith('www.') ? h.substring(4) : h;
  }

  String get label {
    if (title.trim().isNotEmpty) return title.trim();
    if (host.isNotEmpty) return host;
    return 'Tab mới';
  }
}

/// Cài đặt, yêu thích và lịch sử của trình duyệt, lưu trong máy.
class WebState extends ChangeNotifier {
  WebState._();
  static final WebState instance = WebState._();

  static const _key = 'web_state_v1';

  bool adblock = true;
  bool cosmetic = true;
  bool blockPopups = true;
  bool blockRedirects = true;
  bool blockThirdPartyCookies = true;
  bool youtubeAds = true;
  bool bgAudio = true;
  bool desktop = false;
  /// Chế độ tối cho trang web (đảo màu trang, giữ nguyên ảnh và video).
  bool darkWeb = false;

  /// Nền trang web theo giao diện app (tắt được trong menu ba chấm).
  bool pageSkin = true;
  bool pullRefresh = true;

  /// Vẽ trang web trực tiếp bằng lớp gốc của Android (cuộn mượt như trình duyệt thường).
  bool directDraw = true;
  bool httpsUpgrade = true;
  /// Chống theo dõi nâng cao: bỏ tham số theo dõi trên link, báo GPC/DNT, giảm dấu vân tay.
  bool antiTrack = true;
  bool videoCtl = true;
  int textZoom = 100;
  String engine = 'google';
  // Đánh dấu đã chuyển công cụ tìm kiếm mặc định sang Google một lần (người dùng vẫn đổi lại được).
  String _engMig = 'g1';
  final List<String> exceptHosts = [];
  final List<Bookmark> bookmarks = [];
  final List<HistoryEntry> history = [];
  bool advancedLists = false;
  int advCount = 0;
  int advCss = 0;
  int advUpdated = 0;
  int extraCount = 0;
  int extraUpdated = 0;

  /// Tăng mỗi khi luật chặn hoặc chế độ máy tính đổi, để các tab áp dụng lại.
  int ruleVersion = 0;
  Set<String>? _adSet;

  List<String> _extra = const [];
  List<String> _advHosts = const [];
  List<String> _advCss = const [];
  List<ContentBlocker>? _rules;
  bool _loaded = false;

  /// Hàm xử lý nút Back của hệ thống do màn Web đăng ký; trả true nếu đã xử lý.
  bool Function()? backHandler;

  /// Màn Web đăng ký: mở [url] trong một tab, gắn với bìa [shelfKey] của Tủ phim.
  void Function(String url, String shelfKey)? openFromShelf;

  /// Mở một trang nguồn trong tab mới (tab Web đăng ký).
  void Function(String url)? openSource;

  int get hostCount =>
      AdBlock.builtinHosts.length + _extra.length + (advancedLists ? _advHosts.length : 0);

  Future<void> load() async {
    if (_loaded) return;
    _loaded = true;
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_key);
    if (raw != null) {
      try {
        final j = jsonDecode(raw) as Map<String, dynamic>;
        adblock = j['adblock'] != false;
        cosmetic = j['cosmetic'] != false;
        blockPopups = j['blockPopups'] != false;
        blockRedirects = j['blockRedirects'] != false;
        blockThirdPartyCookies = j['blockThirdPartyCookies'] != false;
        youtubeAds = j['youtubeAds'] != false;
        bgAudio = j['bgAudio'] != false;
        desktop = j['desktop'] == true;
        darkWeb = j['darkWeb'] == true;
        pageSkin = j['pageSkin'] != false;
        pullRefresh = j['pullRefresh'] != false;
        directDraw = j['directDraw'] != false;
        httpsUpgrade = j['httpsUpgrade'] != false;
        antiTrack = j['antiTrack'] != false;
        videoCtl = j['videoCtl'] != false;
        textZoom = (int.tryParse('${j['textZoom']}') ?? 100).clamp(50, 200);
        engine = '${j['engine'] ?? 'google'}';
        _engMig = '${j['engMig'] ?? ''}';
        if (_engMig != 'g1') {
          engine = 'google';
          _engMig = 'g1';
        }
        extraCount = int.tryParse('${j['extraCount']}') ?? 0;
        advancedLists = j['advancedLists'] == true;
        advCount = int.tryParse('${j['advCount']}') ?? 0;
        advCss = int.tryParse('${j['advCss']}') ?? 0;
        advUpdated = int.tryParse('${j['advUpdated']}') ?? 0;
        extraUpdated = int.tryParse('${j['extraUpdated']}') ?? 0;
        exceptHosts.addAll([for (final h in j['except'] as List? ?? []) '$h']);
        bookmarks.addAll([
          for (final b in j['bookmarks'] as List? ?? [])
            Bookmark.fromJson(b as Map<String, dynamic>)
        ]);
        history.addAll([
          for (final h in j['history'] as List? ?? [])
            HistoryEntry.fromJson(h as Map<String, dynamic>)
        ]);
      } catch (_) {}
    }
    BgAudio.instance.enabled = bgAudio;
    _extra = await AdBlock.loadExtra();
    final adv = await AdBlock.loadAdvanced();
    _advHosts = adv.$1;
    _advCss = adv.$2;
    if (bookmarks.isEmpty) {
      bookmarks.addAll([
        Bookmark('Wikipedia', 'https://vi.wikipedia.org'),
        Bookmark('YouTube', 'https://m.youtube.com'),
        Bookmark('Brave Search', 'https://search.brave.com'),
      ]);
    }
    _rules = null;
    _adSet = null;
    ruleVersion++;
    notifyListeners();
  }

  Future<void> save() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(
        _key,
        jsonEncode({
          'adblock': adblock,
          'cosmetic': cosmetic,
          'blockPopups': blockPopups,
          'blockRedirects': blockRedirects,
          'blockThirdPartyCookies': blockThirdPartyCookies,
          'youtubeAds': youtubeAds,
          'bgAudio': bgAudio,
          'desktop': desktop,
          'darkWeb': darkWeb,
          'pageSkin': pageSkin,
          'pullRefresh': pullRefresh,
          'directDraw': directDraw,
          'httpsUpgrade': httpsUpgrade,
          'antiTrack': antiTrack,
          'videoCtl': videoCtl,
          'textZoom': textZoom,
          'engine': engine,
          'engMig': _engMig,
          'extraCount': extraCount,
          'advancedLists': advancedLists,
          'advCount': advCount,
          'advCss': advCss,
          'advUpdated': advUpdated,
          'extraUpdated': extraUpdated,
          'except': exceptHosts,
          'bookmarks': [for (final b in bookmarks) b.toJson()],
          'history': [for (final h in history) h.toJson()],
        }));
  }

  /// Luật chặn hiện tại (lưu tạm, dựng lại khi cài đặt đổi).
  List<ContentBlocker> get rules {
    if (!adblock) return const [];
    return _rules ??= AdBlock.buildRules(
      hosts: [...AdBlock.builtinHosts, ..._extra, if (advancedLists) ..._advHosts],
      exceptHosts: exceptHosts,
    );
  }

  /// Luật cho tab lướt web: thêm dấu để bộ chặn không trả trang trắng cho trang chính.
  List<ContentBlocker> get pageRules =>
      adblock ? [...rules, AdBlock.mainFrameMarker] : const [];

  /// Script ẩn khung quảng cáo (null khi không chặn hoặc không ẩn).
  UserScript? get cosmeticUserScript {
    if (!adblock || !cosmetic) return null;
    return UserScript(
      groupName: cosmeticGroup,
      source: AdBlock.cosmeticScript([
        ...AdBlock.cosmeticSelectors,
        // Danh sách ẩn phần tử quá dài làm trang chậm: giới hạn số bộ chọn thêm.
        if (advancedLists) ..._advCss.take(1200),
      ], exceptHosts),
      injectionTime: UserScriptInjectionTime.AT_DOCUMENT_START,
      forMainFrameOnly: true,
    );
  }

  static const cosmeticGroup = 'cw_hide';

  /// [host] nằm trong danh sách quảng cáo/theo dõi (tính cả tên miền con).
  bool isAdHost(String host) {
    final set = _adSet ??= {
      ...AdBlock.builtinHosts,
      ..._extra,
      if (advancedLists) ..._advHosts,
    };
    var h = host.toLowerCase();
    while (h.contains('.')) {
      if (set.contains(h)) return true;
      h = h.substring(h.indexOf('.') + 1);
    }
    return false;
  }

  /// Gọi sau khi đổi một cài đặt ảnh hưởng tới luật chặn.
  void changed() {
    _rules = null;
    _adSet = null;
    ruleVersion++;
    notifyListeners();
    save();
  }

  /// Tải EasyList và EasyPrivacy. Trả về (số tên miền, số bộ chọn ẩn).
  Future<(int, int)> updateAdvancedLists() async {
    final r = await AdBlock.downloadAdvanced();
    final adv = await AdBlock.loadAdvanced();
    _advHosts = adv.$1;
    _advCss = adv.$2;
    advCount = r.$1;
    advCss = r.$2;
    advUpdated = DateTime.now().millisecondsSinceEpoch;
    advancedLists = true;
    changed();
    return r;
  }

  bool isExcepted(String host) =>
      exceptHosts.any((h) => host == h || host.endsWith('.$h'));

  void setException(String host, bool off) {
    if (host.isEmpty) return;
    if (off) {
      if (!exceptHosts.contains(host)) exceptHosts.add(host);
    } else {
      exceptHosts.removeWhere((h) => host == h || host.endsWith('.$h'));
    }
    changed();
  }

  Future<int> updateExtraList() async {
    final n = await AdBlock.downloadExtra();
    _extra = await AdBlock.loadExtra();
    extraCount = _extra.length;
    extraUpdated = DateTime.now().millisecondsSinceEpoch;
    changed();
    return n;
  }

  bool isBookmarked(String url) => bookmarks.any((b) => b.url == url);

  void toggleBookmark(String title, String url) {
    if (url.isEmpty) return;
    if (!bookmarks.any((b) => b.url == url)) {
      bookmarks.insert(0, Bookmark(title.isEmpty ? url : title, url));
    } else {
      bookmarks.removeWhere((b) => b.url == url);
    }
    notifyListeners();
    save();
  }

  void removeBookmark(Bookmark b) {
    bookmarks.remove(b);
    notifyListeners();
    save();
  }

  void addHistory(String title, String url) {
    if (url.isEmpty || !url.startsWith('http')) return;
    if (history.isNotEmpty && history.first.url == url) return;
    history.insert(
        0, HistoryEntry(title, url, DateTime.now().millisecondsSinceEpoch));
    if (history.length > 300) history.removeRange(300, history.length);
    save();
  }

  void clearHistory() {
    history.clear();
    notifyListeners();
    save();
  }

  /// Dữ liệu duyệt web để sao lưu (yêu thích, lịch sử, cài đặt chính).
  Map<String, dynamic> exportJson() => {
        'bookmarks': [for (final b in bookmarks) b.toJson()],
        'history': [for (final h in history) h.toJson()],
        'engine': engine,
        'engMig': _engMig,
        'textZoom': textZoom,
        'desktop': desktop,
        'except': exceptHosts,
      };

  /// Khôi phục: thêm yêu thích và lịch sử chưa có, lấy lại cài đặt chính.
  void importJson(Map<String, dynamic> j) {
    for (final b in j['bookmarks'] as List? ?? const []) {
      final bm = Bookmark.fromJson(b as Map<String, dynamic>);
      if (bm.url.isNotEmpty && !bookmarks.any((e) => e.url == bm.url)) bookmarks.add(bm);
    }
    for (final h in j['history'] as List? ?? const []) {
      final he = HistoryEntry.fromJson(h as Map<String, dynamic>);
      if (he.url.isNotEmpty && !history.any((e) => e.url == he.url && e.time == he.time)) {
        history.add(he);
      }
    }
    history.sort((a, b) => b.time.compareTo(a.time));
    if (history.length > 300) history.removeRange(300, history.length);
    engine = '${j['engine'] ?? engine}';
    textZoom = (int.tryParse('${j['textZoom']}') ?? textZoom).clamp(50, 200);
    for (final h in j['except'] as List? ?? const []) {
      if (!exceptHosts.contains('$h')) exceptHosts.add('$h');
    }
    changed();
  }


  /// Host đã được người dùng xác nhận 2 lần để vào dù chứng chỉ lỗi (chỉ trong phiên này).
  final Set<String> sslAllowed = {};

  /// Trang không có HTTPS: không nâng cấp nữa (chỉ trong phiên này).
  final Set<String> httpFallback = {};

  void setVideoCtl(bool v) {
    videoCtl = v;
    notifyListeners();
    save();
  }

  void setAntiTrack(bool v) {
    antiTrack = v;
    notifyListeners();
    save();
  }

  void setHttpsUpgrade(bool v) {
    httpsUpgrade = v;
    notifyListeners();
    save();
  }

  /// Link từ app khác (đặt Catweb làm trình duyệt mặc định): màn Web đăng ký để mở tab mới.
  void Function(String url)? openExternal;

  /// Link đến lúc màn Web chưa dựng xong (mở app nguội).
  String? pendingUrl;

  void setTextZoom(int v) {
    textZoom = v.clamp(50, 200);
    ruleVersion++;
    notifyListeners();
    save();
  }

  void setDirectDraw(bool v) {
    directDraw = v;
    notifyListeners();
    save();
  }

  void setPullRefresh(bool v) {
    pullRefresh = v;
    notifyListeners();
    save();
  }

  void setEngine(String key) {
    engine = key;
    notifyListeners();
    save();
  }

  void setDarkWeb(bool v) {
    darkWeb = v;
    changed();
  }

  void setPageSkin(bool v) {
    pageSkin = v;
    changed();
  }

  static const skinGroup = 'cw_skin';

  /// Script nền theo app và ẩn quảng cáo nổi, chạy khi trang tải xong khung.
  List<UserScript> get skinUserScripts => [
        if (pageSkin && !darkWeb)
          UserScript(
            groupName: skinGroup,
            source: pageSkinOnJs,
            injectionTime: UserScriptInjectionTime.AT_DOCUMENT_END,
            forMainFrameOnly: true,
          ),
        if (adblock && cosmetic)
          UserScript(
            groupName: skinGroup,
            source: floatingAdScript(exceptHosts),
            injectionTime: UserScriptInjectionTime.AT_DOCUMENT_END,
            forMainFrameOnly: true,
          ),
      ];

  void setDesktop(bool value) {
    desktop = value;
    ruleVersion++;
    notifyListeners();
    save();
  }

  /// Biến thứ người dùng gõ thành địa chỉ: có dấu chấm thì là trang, ngược
  /// lại là từ khóa tìm kiếm.
  String resolve(String input) {
    final t = input.trim();
    if (t.isEmpty) return '';
    if (RegExp(r'^[a-zA-Z][a-zA-Z0-9+.\-]*://').hasMatch(t)) return t;
    final looksLikeHost = !t.contains(' ') &&
        RegExp(r'^(localhost|[\w\-]+(\.[\w\-]+)+)(:\d+)?([/?#].*)?$').hasMatch(t);
    if (looksLikeHost) {
      final local = RegExp(r'^(localhost|\d{1,3}(\.\d{1,3}){3})(:\d+)?([/?#].*)?$')
          .hasMatch(t);
      return '${local ? 'http' : 'https'}://$t';
    }
    return SearchEngine.byKey(engine)
        .template
        .replaceFirst('%s', Uri.encodeQueryComponent(t));
  }
}
