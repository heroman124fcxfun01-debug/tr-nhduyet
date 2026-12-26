import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:wakelock_plus/wakelock_plus.dart';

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
    _events.receiveBroadcastStream().listen(_onEvent, onError: (_) {});
    _pip.setMethodCallHandler((call) async {
      if (call.method == 'changed') _setPip(call.arguments == true);
      return null;
    });
  }

  static final NativeYt i = NativeYt._();

  static const _data = MethodChannel('cubix/newpipe'); // [KOTLIN-IOS-8]
  static const _player = MethodChannel('cubix/ytplayer'); // [KOTLIN-IOS-9]
  static const _events = EventChannel('cubix/ytplayer/events'); // [KOTLIN-IOS-9]
  static const _pip = MethodChannel('cubix/pip'); // [KOTLIN-IOS-6]

  // ---------------- Tìm kiếm ----------------

  /// Đang xem: 0 = trang chủ / kết quả, 1 = lịch sử.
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
  bool _loaded = false;

  Future<void> load() async {
    if (_loaded) return;
    _loaded = true;
    final p = await SharedPreferences.getInstance();
    recent = p.getStringList('ytn_recent') ?? [];
    preferredHeight = p.getInt('ytn_height') ?? 720;
    audioOnly = p.getBool('ytn_audio') ?? false;
    autoplay = p.getBool('ytn_autoplay') ?? true;
    history = [];
    for (final s in p.getStringList('ytn_history') ?? <String>[]) {
      try {
        history.add(YtVideo.fromMap(jsonDecode(s) as Map));
      } catch (_) {}
    }
    notifyListeners();
    unawaited(loadHome());
  }

  Future<List<YtVideo>> _list(String method, [String q = '']) async {
    final m = await _data.invokeMethod<Map>(method, {'query': q});
    hasMore = m?['more'] == true;
    return [for (final x in (m?['items'] as List? ?? [])) YtVideo.fromMap(x as Map)];
  }

  /// Trang chủ: thịnh hành; không lấy được thì tìm sẵn một từ khóa.
  Future<void> loadHome() async {
    if (homeBusy) return;
    homeBusy = true;
    listError = '';
    notifyListeners();
    final seq = _searchSeq;
    try {
      List<YtVideo> r = [];
      try {
        r = await _list('trending').timeout(const Duration(seconds: 20));
      } catch (_) {}
      if (r.isEmpty && seq == _searchSeq) {
        r = await _list('search', 'nhạc trẻ mới nhất').timeout(const Duration(seconds: 30));
      }
      home = r;
    } catch (e) {
      listError = _message(e);
    } finally {
      homeBusy = false;
      notifyListeners();
    }
  }

  Future<void> search(String text) async {
    final q = text.trim();
    if (q.isEmpty) return;
    final seq = ++_searchSeq;
    query = q;
    results = [];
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
      final r = await _list('search', q).timeout(const Duration(seconds: 30));
      if (seq != _searchSeq) return;
      results = r;
      if (r.isEmpty) listError = 'Không thấy kết quả.';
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
    if (loadingMore || busy || !hasMore || query.isEmpty) return;
    final seq = _searchSeq;
    loadingMore = true;
    notifyListeners();
    try {
      final r = await _list('more').timeout(const Duration(seconds: 30));
      if (seq != _searchSeq) return;
      final seen = {for (final v in results) v.url};
      results = [...results, ...r.where((v) => !seen.contains(v.url))];
    } catch (_) {
      hasMore = false;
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
    busy = false;
    listError = '';
    view.value = 0;
    notifyListeners();
    if (home.isEmpty) unawaited(loadHome());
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

  /// Trang xem lớn đang mở (để tự thu thành khung nhỏ khi rời app).
  bool _fullOpen = false;
  bool get fullOpen => _fullOpen;
  set fullOpen(bool v) {
    _fullOpen = v;
    _syncPhone();
  }

  Future<void> open(YtVideo v, {bool restart = false}) async {
    await load();
    final same = current?.url == v.url;
    if (same && playError.isEmpty && !restart) {
      if (ended) await seek(0);
      if (!playing) unawaited(play());
      return;
    }
    _savePosition(force: true);
    var from = same ? position.value : 0;
    if (!same) {
      final old = history.where((h) => h.url == v.url);
      final at = old.isEmpty ? 0 : old.first.position;
      if (!v.live && at > 10 && (v.duration <= 0 || at < v.duration - 15)) from = at * 1000;
    }
    current = v;
    playError = '';
    if (!same) {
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
        'audioOnly': audioOnly,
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
      _remember(current!.copyWith(position: fromMs ~/ 1000));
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
    if (e is! Map || current == null || e['url'] != current!.url) return;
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
    if (ended && !wasEnded && autoplay) _next();
  }

  /// Phát hết thì sang video gợi ý chưa xem gần đây.
  void _next() {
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

  Future<void> setAudioOnly(bool v) async {
    audioOnly = v;
    firstFrame = false;
    notifyListeners();
    final p = await SharedPreferences.getInstance();
    await p.setBool('ytn_audio', v);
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
    _savePosition(force: true);
    _openSeq++;
    current = null;
    opening = false;
    playing = false;
    firstFrame = false;
    playError = '';
    notifyListeners();
    _syncPhone();
    await _player.invokeMethod('stop');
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
    if (v == null || history.isEmpty || v.live) return;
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

  bool _auto = false;
  bool _awake = false;

  void _syncPhone() {
    final auto = _fullOpen && playing && !audioOnly && playError.isEmpty;
    if (auto != _auto) {
      _auto = auto;
      unawaited(_pip.invokeMethod('auto', {'on': auto}).catchError((_) => null));
    }
    final awake = _fullOpen && playing && !audioOnly;
    if (awake != _awake) {
      _awake = awake;
      unawaited(awake ? WakelockPlus.enable() : WakelockPlus.disable());
    }
  }

  Future<void> enterPip() => _pip.invokeMethod('enter', {'video': true});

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
    if (_pipLayer != null || id == null || !_fullOpen) return;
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
