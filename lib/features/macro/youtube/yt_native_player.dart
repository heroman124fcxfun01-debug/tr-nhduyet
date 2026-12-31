import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:wakelock_plus/wakelock_plus.dart';

import '../../../core/native_player.dart';
import 'yt_account.dart';
import 'yt_channel_api.dart';
import 'yt_search_filter.dart';

/// Một video YouTube (kết quả tìm, lịch sử, gợi ý).
class YtVideo {
  const YtVideo({
    required this.url,
    required this.title,
    this.uploader = '',
    this.thumb = '',
    this.avatar = '',
    this.date = '',
    this.duration = 0,
    this.views = -1,
    this.live = false,
    this.position = 0,
  });

  final String url;
  final String title;
  final String uploader;
  final String thumb;
  final String avatar;
  final String date;

  /// Giây. Trực tiếp thì <= 0.
  final int duration;
  final int views;
  final bool live;

  /// Đã xem tới giây thứ mấy (chỉ dùng trong lịch sử).
  final int position;

  factory YtVideo.fromMap(Map<dynamic, dynamic> m) => YtVideo(
        url: '${m['url'] ?? ''}',
        title: '${m['title'] ?? ''}',
        uploader: '${m['uploader'] ?? ''}',
        thumb: '${m['thumb'] ?? ''}',
        avatar: '${m['avatar'] ?? ''}',
        date: '${m['date'] ?? ''}',
        duration: (m['duration'] as num?)?.toInt() ?? 0,
        views: (m['views'] as num?)?.toInt() ?? -1,
        live: m['live'] == true,
        position: (m['position'] as num?)?.toInt() ?? 0,
      );

  Map<String, dynamic> toMap() => {
        'url': url,
        'title': title,
        'uploader': uploader,
        'thumb': thumb,
        'avatar': avatar,
        'date': date,
        'duration': duration,
        'views': views,
        'live': live,
        'position': position,
      };

  YtVideo copyWith({
    String? title,
    String? uploader,
    String? thumb,
    String? avatar,
    String? date,
    int? duration,
    int? views,
    bool? live,
    int? position,
  }) =>
      YtVideo(
        url: url,
        title: title ?? this.title,
        uploader: uploader ?? this.uploader,
        thumb: thumb ?? this.thumb,
        avatar: avatar ?? this.avatar,
        date: date ?? this.date,
        duration: duration ?? this.duration,
        views: views ?? this.views,
        live: live ?? this.live,
        position: position ?? this.position,
      );
}

/// Trạng thái và điều khiển của mục YouTube tải trực tiếp. Sống suốt đời app nên đổi mục
/// không mất kết quả tìm, video vẫn phát tiếp.
///
/// Phần lấy luồng và phát viết bằng Kotlin: YtExtract.kt [KOTLIN-IOS-8], YtPlayer.kt [KOTLIN-IOS-9].
class NativeYt extends ChangeNotifier {
  NativeYt._() {
    NativePlayer.events.listen(_onEvent, onError: (_) {});
    NativePlayer.register(this, _giveUp);
    _pip.setMethodCallHandler((call) async {
      if (call.method == 'changed') _setPip(call.arguments == true);
      return null;
    });
    YtAccount.i.addListener(_accountChanged);
  }

  static final NativeYt i = NativeYt._();

  static const _data = MethodChannel('cubix/newpipe'); // [KOTLIN-IOS-8]
  static const _player = NativePlayer.control; // [KOTLIN-IOS-9]
  static const _pip = MethodChannel('cubix/pip'); // [KOTLIN-IOS-6]

  // ---------------- Tìm kiếm ----------------

  /// Đang xem: 0 = trang chủ / kết quả, 1 = đã xem (trên máy), 2 = bộ sưu tập, 3 = tài khoản.
  final ValueNotifier<int> view = ValueNotifier(0);

  /// Tăng lên để màn hình đặt con trỏ vào ô tìm.
  final ValueNotifier<int> askSearch = ValueNotifier(0);

  String query = '';
  List<YtVideo> results = [];
  List<YtVideo> home = [];
  List<String> recent = [];
  List<YtVideo> history = [];
  bool busy = false;
  bool loadingMore = false;
  bool hasMore = false;
  bool homeBusy = false;
  String listError = '';
  int _searchSeq = 0;
  int _homeSeq = 0;
  bool _loaded = false;

  // ---------------- Theo tài khoản ----------------

  /// null = chưa biết, true = đang đăng nhập (trang chủ lấy theo tài khoản).
  bool? account;
  String feed = YtAccount.home;
  String _feedNext = '';

  /// Video ngắn nằm trong danh sách đang xem (dãy "Shorts").
  List<YtVideo> shortShelf = [];
  YtProfile? profile;

  /// Đang mở một danh sách của tài khoản (Lịch sử, Đã thích, Xem sau, danh sách phát), đi vào từ
  /// trang Tài khoản.
  bool get inLibraryFeed => account == true && feed != YtAccount.home && feed != YtAccount.subscriptions;

  /// Danh sách phát của tài khoản, hiện trong Thư viện ở trang Tài khoản như trên YouTube.
  List<YtPlaylist> playlists = [];
  bool playlistsAsked = false, _playlistsBusy = false;
  int _playlistsSeq = 0;

  Future<void> loadPlaylists() async {
    if (_playlistsBusy || account != true) return;
    _playlistsBusy = true;
    playlistsAsked = true;
    final seq = _playlistsSeq;
    try {
      final list = await YtAccount.i.playlists();
      if (seq == _playlistsSeq) {
        playlists = list;
        notifyListeners();
      }
    } catch (_) {
      // Không đọc được thì thôi, các mục khác trong Thư viện vẫn dùng được.
    } finally {
      _playlistsBusy = false;
    }
  }
  String profileError = '';

  /// Vì sao lần đăng nhập vừa rồi không thành (rỗng = không có gì để báo).
  String signInNotice = '';

  void setSignInNotice(String s) {
    signInNotice = s;
    notifyListeners();
  }

  bool _profileBusy = false;

  /// Tên và ảnh tài khoản cho nút ở thanh trên.
  Future<void> loadProfile() async {
    if (account != true || profile != null || _profileBusy) return;
    _profileBusy = true;
    profileError = '';
    notifyListeners();
    try {
      final p = await YtAccount.i.me();
      if (account == true) profile = p;
    } catch (e) {
      profileError = YtAccount.friendly(e);
    } finally {
      _profileBusy = false;
      notifyListeners();
    }
  }

  Future<void>? _historyF;

  /// Chỉ đọc lịch sử xem (trang chủ app cần cho thẻ "Xem gần đây", không tải gì từ YouTube).
  Future<void> loadHistory() => _historyF ??= _readHistory();

  Future<void> _readHistory() async {
    final p = await SharedPreferences.getInstance();
    history = [];
    for (final s in p.getStringList('ytn_history') ?? <String>[]) {
      try {
        history.add(YtVideo.fromMap(jsonDecode(s) as Map));
      } catch (_) {}
    }
    notifyListeners();
  }

  Future<void> load() async {
    if (_loaded) return;
    _loaded = true;
    await loadHistory();
    final p = await SharedPreferences.getInstance();
    recent = p.getStringList('ytn_recent') ?? [];
    preferredHeight = p.getInt('ytn_height') ?? 720;
    // Đã bỏ nút "Chỉ nghe": luôn có hình, kể cả máy trước đó từng bật.
    audioOnly = false;
    autoplay = p.getBool('ytn_autoplay') ?? true;
    notifyListeners();
    unawaited(loadHome());
  }

  Future<List<YtVideo>> _list(String method, [String q = '']) async {
    final m = await _data.invokeMethod<Map>(method, {'query': q});
    hasMore = m?['more'] == true;
    return [for (final x in (m?['items'] as List? ?? [])) YtVideo.fromMap(x as Map)];
  }

  /// Trang chủ: đã đăng nhập thì theo tài khoản; chưa thì thịnh hành, không lấy được nữa thì tìm sẵn một từ khóa.
  Future<void> loadHome() async {
    final seq = ++_homeSeq;
    homeBusy = true;
    if (query.isEmpty) listError = '';
    notifyListeners();
    var error = '';
    try {
      final signed = await YtAccount.i.hasSession();
      if (seq != _homeSeq) return;
      account = signed;
      var list = <YtVideo>[];
      var next = '';
      var short = <YtVideo>[];
      if (signed) {
        notifyListeners();
        final page = await YtAccount.i.feed(feed);
        list = page.items;
        next = page.next;
        short = page.shorts;
        if (list.isEmpty && short.isEmpty) {
          error = feed == YtAccount.home
              ? 'YouTube chưa gửi video đề xuất cho tài khoản này (thường do đang tắt lịch sử xem).'
              : feed == YtAccount.subscriptions
                  ? 'Chưa có video mới từ kênh đăng ký.'
                  : 'Danh sách này đang trống.';
          if (page.note.isNotEmpty) error = '$error\n(YouTube: ${page.note})';
        }
      } else {
        try {
          list = await _list('trending').timeout(const Duration(seconds: 20));
        } catch (_) {}
        if (list.isEmpty && seq == _homeSeq) {
          list = await _list('search', 'nhạc trẻ mới nhất').timeout(const Duration(seconds: 30));
        }
      }
      if (seq != _homeSeq) return;
      home = list;
      shortShelf = short;
      _feedNext = next;
    } catch (e) {
      error = account == true ? YtAccount.friendly(e) : _message(e);
    } finally {
      if (seq == _homeSeq) {
        homeBusy = false;
        if (query.isEmpty) listError = error;
        notifyListeners();
        if (account == true) {
          unawaited(loadProfile());
          unawaited(_fill());
        }
      }
    }
  }

  /// Đoạn đầu có khi chỉ vài video (còn lại là Shorts): tải thêm cho đủ một màn, khỏi phải cuộn mới có.
  Future<void> _fill() async {
    for (var n = 0; n < 3 && home.length < 5 && _feedNext.isNotEmpty; n++) {
      if (loadingMore || homeBusy) return;
      await _moreFeed();
    }
  }

  /// Đổi giữa "Đề xuất", "Đăng ký" và các danh sách trong thư viện.
  void setFeed(String id) {
    if (feed == id) return;
    feed = id;
    home = [];
    shortShelf = [];
    _feedNext = '';
    view.value = 0;
    unawaited(loadHome());
  }

  void _accountChanged() {
    _playlistsSeq++;
    playlistsAsked = false;
    playlists = [];
    account = null;
    feed = YtAccount.home;
    home = [];
    shortShelf = [];
    profile = null;
    profileError = '';
    signInNotice = '';
    _feedNext = '';
    if (_loaded) {
      unawaited(loadHome());
    } else {
      notifyListeners();
    }
  }

  /// Đăng nhập / đăng xuất ở bản web hay trong Cài đặt: nạp lại trang chủ cho khớp.
  Future<void> checkAccount() async {
    if (account == null) return;
    final signed = await YtAccount.i.hasSession();
    if (account != null && signed != account) YtAccount.i.changed();
  }

  /// Bộ lọc tìm kiếm. Đang bật thì tìm qua InnerTube (NewPipe không lọc theo ngày, độ dài).
  YtSearchFilter filter = const YtSearchFilter();

  /// Danh sách phát / kênh tìm được khi lọc theo loại đó.
  List<YtChEntry> found = [];
  final YtChannelApi _searchApi = YtChannelApi();
  String _filterNext = '';

  void setFilter(YtSearchFilter next) {
    filter = next;
    if (query.isEmpty) {
      notifyListeners();
    } else {
      unawaited(search(query));
    }
  }

  void _takeFiltered(YtChPage page, {bool append = false}) {
    final wantOthers = filter.type == YtSearchFilter.playlist || filter.type == YtSearchFilter.channel;
    final videos = [
      for (final e in page.items)
        if (!wantOthers && !e.playlist && !e.channel)
          YtVideo(
              url: e.url,
              title: e.title,
              thumb: e.thumb,
              uploader: e.uploader,
              avatar: e.avatar,
              date: e.meta,
              duration: e.duration,
              live: e.live)
    ];
    final others = [
      for (final e in page.items)
        if (filter.type == YtSearchFilter.playlist ? e.playlist : filter.type == YtSearchFilter.channel && e.channel) e
    ];
    final urls = {if (append) for (final v in results) v.url};
    final ids = {if (append) for (final e in found) e.id};
    results = [if (append) ...results, ...videos.where((v) => !urls.contains(v.url))];
    found = [if (append) ...found, ...others.where((e) => !ids.contains(e.id))];
    _filterNext = page.next ?? '';
    hasMore = _filterNext.isNotEmpty;
  }

  Future<void> search(String text) async {
    final q = text.trim();
    if (q.isEmpty) return;
    final seq = ++_searchSeq;
    query = q;
    results = [];
    found = [];
    _filterNext = '';
    busy = true;
    listError = '';
    view.value = 0;
    recent
      ..remove(q)
      ..insert(0, q);
    if (recent.length > 12) recent = recent.sublist(0, 12);
    notifyListeners();
    unawaited(SharedPreferences.getInstance().then((p) => p.setStringList('ytn_recent', recent)));
    try {
      if (filter.active) {
        final page = await _searchApi.search(q, filter.params);
        if (seq != _searchSeq) return;
        _takeFiltered(page);
      } else {
        final r = await _list('search', q).timeout(const Duration(seconds: 30));
        if (seq != _searchSeq) return;
        results = r;
      }
      if (results.isEmpty && found.isEmpty) listError = 'Không thấy kết quả.';
    } catch (e) {
      if (seq != _searchSeq) return;
      listError = _message(e);
    } finally {
      if (seq == _searchSeq) {
        busy = false;
        notifyListeners();
      }
    }
  }

  Future<void> more() async {
    if (query.isEmpty) return _moreFeed();
    if (loadingMore || busy || !hasMore) return;
    final seq = _searchSeq;
    loadingMore = true;
    notifyListeners();
    try {
      if (filter.active) {
        final page = await _searchApi.searchMore(_filterNext);
        if (seq != _searchSeq) return;
        _takeFiltered(page, append: true);
      } else {
        final r = await _list('more').timeout(const Duration(seconds: 30));
        if (seq != _searchSeq) return;
        final seen = {for (final v in results) v.url};
        results = [...results, ...r.where((v) => !seen.contains(v.url))];
      }
    } catch (_) {
      hasMore = false;
    } finally {
      loadingMore = false;
      notifyListeners();
    }
  }

  /// Cuộn gần hết trang chủ theo tài khoản: lấy đoạn kế.
  Future<void> _moreFeed() async {
    if (loadingMore || homeBusy || account != true || _feedNext.isEmpty) return;
    final seq = _homeSeq;
    loadingMore = true;
    notifyListeners();
    try {
      final page = await YtAccount.i.feed(feed, token: _feedNext);
      if (seq != _homeSeq) return;
      final seen = {for (final v in home) v.url};
      final fresh = [for (final v in page.items) if (!seen.contains(v.url)) v];
      home = [...home, ...fresh];
      final shortSeen = {for (final v in shortShelf) v.url};
      final freshShorts = [for (final v in page.shorts) if (!shortSeen.contains(v.url)) v];
      shortShelf = [...shortShelf, ...freshShorts];
      // Đoạn không có gì mới thì dừng, khỏi gọi lặp.
      _feedNext = fresh.isEmpty && freshShorts.isEmpty ? '' : page.next;
    } catch (_) {
      if (seq == _homeSeq) _feedNext = '';
    } finally {
      loadingMore = false;
      notifyListeners();
    }
  }

  /// Bỏ kết quả tìm, về trang chủ.
  void goHome() {
    _searchSeq++;
    query = '';
    results = [];
    found = [];
    filter = const YtSearchFilter();
    busy = false;
    listError = '';
    view.value = 0;
    notifyListeners();
    if (account == true && feed != YtAccount.home) {
      setFeed(YtAccount.home);
    } else if (home.isEmpty && !homeBusy) {
      unawaited(loadHome());
    }
  }

  Future<List<String>> suggest(String q) async {
    try {
      final r = await _data.invokeListMethod<String>('suggest', {'query': q});
      return r ?? const [];
    } catch (_) {
      return const [];
    }
  }

  Future<void> clearRecent() async {
    recent = [];
    notifyListeners();
    final p = await SharedPreferences.getInstance();
    await p.remove('ytn_recent');
  }

  static String _message(Object e) {
    if (e is PlatformException) return e.message ?? e.code;
    if (e is TimeoutException) return 'Mạng chậm quá, thử lại sau.';
    if (e is MissingPluginException) return 'Máy này không hỗ trợ phần tải trực tiếp.';
    return '$e';
  }

  // ---------------- Phát ----------------

  YtVideo? current;
  int? textureId;
  bool opening = false;
  String playError = '';
  bool playing = false;
  bool buffering = false;
  bool ended = false;
  bool firstFrame = false;
  int videoW = 16;
  int videoH = 9;
  int quality = 0;
  List<int> qualities = [];
  List<YtVideo> related = [];
  int preferredHeight = 720;
  bool audioOnly = false;
  bool autoplay = true;
  double speed = 1;

  /// Vị trí phát (mili giây) tách riêng: đổi nửa giây một lần, chỉ thanh tua cần vẽ lại.
  final ValueNotifier<int> position = ValueNotifier(0);
  int duration = 0;
  int buffered = 0;

  int _openSeq = 0;
  int _savedAt = 0;

  /// Đang phát một bộ / danh sách phát: hết video thì sang video kế trong đó (không sang gợi ý).
  List<YtVideo> queue = [];

  /// Vị trí của video đang phát trong [queue] (-1: không phát theo danh sách).
  int get queueIndex => queue.indexWhere((v) => v.url == current?.url);

  /// Phát [list] từ mục [index].
  Future<void> openList(List<YtVideo> list, int index) {
    queue = List.of(list);
    return open(queue[index.clamp(0, queue.length - 1)], inList: true);
  }

  /// Khung phát nhỏ đã gạt sang mép màn hình: -1 mép trái, 1 mép phải, 0 đang hiện.
  int miniHidden = 0;

  /// Vừa bấm mũi tên mở lại: khung trượt vào từ mép này (dùng một lần).
  int miniEnter = 0;

  void hideMini(int side) {
    miniHidden = side;
    notifyListeners();
  }

  void showMini() {
    if (miniHidden == 0) return;
    miniEnter = miniHidden;
    miniHidden = 0;
    notifyListeners();
  }

  /// Số trang xem lớn / Shorts đang mở (để giữ sáng màn hình). Đếm chứ không dùng cờ: trang cũ đóng xong
  /// muộn không được tắt cờ của trang mới.
  int _full = 0;
  bool get fullOpen => _full > 0;
  void enterFull() {
    _full++;
    _syncPhone();
  }

  void leaveFull() {
    if (_full > 0) _full--;
    _syncPhone();
  }

  /// Đang ở trình xem Shorts: phát lặp, luôn có hình, không ghi vào lịch sử trên máy.
  bool shorts = false;

  Future<void> openShort(YtVideo v) async {
    await load();
    if (shorts && current?.url == v.url && playError.isEmpty) {
      unawaited(play());
      return;
    }
    // Đang xem dở video dài thì nhớ chỗ trước khi chuyển.
    _savePosition(force: true);
    NativePlayer.claim(this);
    shorts = true;
    current = v;
    _resetPlayback(0, v);
    await _openAt(0);
  }

  /// Lấy sẵn luồng của video kế (Shorts) để vuốt tới là phát ngay.
  void prefetch(YtVideo v) =>
      unawaited(_data.invokeMethod<void>('prefetch', {'query': v.url}).then((_) {}, onError: (_) {}));

  void _resetPlayback(int from, YtVideo v) {
    playError = '';
    miniHidden = 0;
    firstFrame = false;
    playing = false;
    ended = false;
    quality = 0;
    qualities = [];
    related = [];
    speed = 1;
    position.value = from;
    duration = v.duration > 0 ? v.duration * 1000 : 0;
    buffered = 0;
  }

  Future<void> open(YtVideo v, {bool restart = false, bool inList = false}) async {
    // Mở video ngoài danh sách đang phát thì thôi phát theo danh sách.
    if (!inList && !queue.any((q) => q.url == v.url)) queue = [];
    await load();
    shorts = false;
    final same = current?.url == v.url;
    if (same && playError.isEmpty && !restart) {
      if (ended) await seek(0);
      if (!playing) unawaited(play());
      return;
    }
    _savePosition(force: true);
    NativePlayer.claim(this);
    var from = same ? position.value : 0;
    if (!same) {
      final old = history.where((h) => h.url == v.url);
      final at = old.isEmpty ? 0 : old.first.position;
      if (!v.live && at > 10 && (v.duration <= 0 || at < v.duration - 15)) from = at * 1000;
    }
    current = v;
    playError = '';
    if (!same) {
      _resetPlayback(from, v);
      _remember(v.copyWith(position: from ~/ 1000));
    }
    await _openAt(from);
  }

  Future<void> _openAt(int fromMs) async {
    final v = current;
    if (v == null) return;
    final seq = ++_openSeq;
    opening = true;
    playError = '';
    notifyListeners();
    try {
      final m = await _player.invokeMethod<Map>('open', {
        'url': v.url,
        'height': preferredHeight,
        'audioOnly': audioOnly && !shorts,
        'position': fromMs,
        'play': true,
      }).timeout(const Duration(seconds: 45));
      if (seq != _openSeq || m == null) return;
      textureId = (m['texture'] as num).toInt();
      quality = (m['quality'] as num?)?.toInt() ?? 0;
      qualities = [for (final q in (m['qualities'] as List? ?? [])) (q as num).toInt()];
      related = [for (final x in (m['related'] as List? ?? [])) YtVideo.fromMap(x as Map)];
      current = v.copyWith(
        title: '${m['title']}',
        uploader: '${m['uploader']}',
        avatar: '${m['avatar']}',
        thumb: v.thumb.isEmpty ? '${m['thumb']}' : v.thumb,
        views: (m['views'] as num?)?.toInt(),
        date: '${m['date']}',
        duration: (m['duration'] as num?)?.toInt(),
        live: m['live'] == true,
      );
      if (!shorts) _remember(current!.copyWith(position: fromMs ~/ 1000));
      // Trình phát giữ tốc độ cũ qua các video nên lần nào cũng đặt lại.
      unawaited(_player.invokeMethod('speed', {'v': speed}));
    } catch (e) {
      if (seq != _openSeq) return;
      playError = _message(e);
    } finally {
      if (seq == _openSeq) {
        opening = false;
        notifyListeners();
        _syncPhone();
      }
    }
  }

  Future<void> retry() => _openAt(position.value);

  void _onEvent(dynamic e) {
    // Lệnh bài trước / sau chỉ dành cho mục Nhạc.
    if (e is! Map || current == null || e['url'] != current!.url || e['command'] != null) return;
    final p = (e['position'] as num).toInt();
    final d = (e['duration'] as num).toInt();
    buffered = (e['buffered'] as num).toInt();
    // Đang lấy lại luồng (đổi chất lượng) thì trình phát chưa có vị trí thật, giữ số cũ.
    if (!opening && d > 0) {
      position.value = p;
      duration = d;
    }
    final wasEnded = ended;
    var changed = false;
    void set<T>(T now, T next, void Function(T) apply) {
      if (now != next) {
        apply(next);
        changed = true;
      }
    }

    set(playing, e['playing'] == true, (v) => playing = v);
    set(buffering, e['buffering'] == true, (v) => buffering = v);
    set(ended, e['ended'] == true, (v) => ended = v);
    set(firstFrame, e['frame'] == true, (v) => firstFrame = v);
    final w = (e['width'] as num).toInt();
    final h = (e['height'] as num).toInt();
    if (w > 0 && h > 0) {
      set(videoW, w, (v) => videoW = v);
      set(videoH, h, (v) => videoH = v);
    }
    final err = '${e['error'] ?? ''}';
    if (err.isNotEmpty) set(playError, err, (v) => playError = v);

    _savePosition();
    if (changed) {
      notifyListeners();
      _syncPhone();
    }
    if (ended && !wasEnded) {
      if (shorts) {
        unawaited(play()); // Shorts phát lặp lại
      } else if (autoplay) {
        _next();
      }
    }
  }

  /// Phát hết thì sang video kế trong danh sách, không có danh sách thì sang video gợi ý chưa xem gần đây.
  void _next() {
    final at = queueIndex;
    if (at >= 0) {
      if (at + 1 < queue.length) unawaited(open(queue[at + 1], inList: true));
      return;
    }
    if (related.isEmpty) return;
    final seen = {for (final h in history.take(30)) h.url};
    final next = related.firstWhere((v) => !seen.contains(v.url), orElse: () => related.first);
    unawaited(open(next));
  }

  Future<void> play() => _player.invokeMethod('play');
  Future<void> pause() => _player.invokeMethod('pause');
  Future<void> toggle() => playing ? pause() : play();

  Future<void> seek(int ms) async {
    final to = ms.clamp(0, duration > 0 ? duration : ms < 0 ? 0 : ms);
    position.value = to;
    await _player.invokeMethod('seek', {'ms': to});
  }

  Future<void> skip(int seconds) => seek(position.value + seconds * 1000);

  Future<void> setSpeed(double v) async {
    speed = v;
    notifyListeners();
    await _player.invokeMethod('speed', {'v': v});
  }

  Future<void> setQuality(int h) async {
    preferredHeight = h;
    audioOnly = false;
    notifyListeners();
    final p = await SharedPreferences.getInstance();
    await p.setInt('ytn_height', h);
    await p.setBool('ytn_audio', false);
    await _openAt(position.value);
  }

  Future<void> setAutoplay(bool v) async {
    autoplay = v;
    notifyListeners();
    final p = await SharedPreferences.getInstance();
    await p.setBool('ytn_autoplay', v);
  }

  /// Đóng hẳn: tắt tiếng, bỏ thông báo, bỏ cửa sổ nhỏ.
  Future<void> close() async {
    _forget();
    await _player.invokeMethod('stop');
  }

  void _forget() {
    _savePosition(force: true);
    _openSeq++;
    current = null;
    queue = [];
    shorts = false;
    miniHidden = 0;
    opening = false;
    playing = false;
    firstFrame = false;
    playError = '';
    notifyListeners();
    _syncPhone();
  }

  /// Mục Nhạc sắp dùng trình phát: cất video đang giữ (không tắt, trình phát nhận bài mới ngay).
  void _giveUp() {
    if (current != null) _forget();
  }

  // ---------------- Lịch sử ----------------

  void _remember(YtVideo v) {
    history.removeWhere((h) => h.url == v.url);
    history.insert(0, v);
    if (history.length > 200) history = history.sublist(0, 200);
    unawaited(_writeHistory());
  }

  void _savePosition({bool force = false}) {
    final v = current;
    if (v == null || history.isEmpty || v.live || shorts) return;
    final s = position.value ~/ 1000;
    if (!force && (s - _savedAt).abs() < 5) return;
    _savedAt = s;
    final at = history.indexWhere((h) => h.url == v.url);
    if (at < 0) return;
    history[at] = history[at].copyWith(position: s);
    unawaited(_writeHistory());
  }

  Future<void> _writeHistory() async {
    final p = await SharedPreferences.getInstance();
    await p.setStringList('ytn_history', [for (final h in history) jsonEncode(h.toMap())]);
  }

  void removeHistory(YtVideo v) {
    history.removeWhere((h) => h.url == v.url);
    notifyListeners();
    unawaited(_writeHistory());
  }

  void clearHistory() {
    history = [];
    notifyListeners();
    unawaited(_writeHistory());
  }

  // ---------------- Máy: giữ sáng màn hình, hình trong hình ----------------
  // Rời app thì chỉ phát tiếp tiếng, điều khiển trên thanh thông báo; khung nhỏ chỉ hiện khi bấm nút.

  bool _awake = false;

  void _syncPhone() {
    final awake = fullOpen && playing && (shorts || !audioOnly);
    if (awake != _awake) {
      _awake = awake;
      unawaited(awake ? WakelockPlus.enable() : WakelockPlus.disable());
    }
  }

  Future<void> enterPip() => _pip.invokeMethod('enter', {'video': true});

  /// Thoát app bằng nút Back khi đang phát: chỉ đưa app xuống nền để nghe tiếp. false = cứ thoát như thường.
  Future<bool> moveToBackground() async {
    if (current == null || !playing) return false;
    try {
      return await _pip.invokeMethod<bool>('background') ?? false;
    } catch (_) {
      return false;
    }
  }

  /// Lớp phủ của cả app, để lúc thu thành khung nhỏ chỉ còn hình video.
  OverlayState? overlay;
  OverlayEntry? _pipLayer;

  void _setPip(bool inPip) {
    if (!inPip) {
      _pipLayer?.remove();
      _pipLayer = null;
      return;
    }
    final id = textureId;
    if (_pipLayer != null || id == null || !fullOpen) return;
    _pipLayer = OverlayEntry(
      builder: (_) => ColoredBox(
        color: Colors.black,
        child: ListenableBuilder(
          listenable: this,
          builder: (_, __) => Center(
            child: AspectRatio(aspectRatio: videoW / videoH, child: Texture(textureId: id)),
          ),
        ),
      ),
    );
    overlay?.insert(_pipLayer!);
  }
}
