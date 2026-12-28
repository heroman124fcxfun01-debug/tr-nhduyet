/// Trình phát của mục Nhạc: phát tiếng bài YouTube Music qua trình phát Media3 dùng chung
/// (phần lấy luồng và phát viết bằng Kotlin: YtExtract.kt [KOTLIN-IOS-8], YtPlayer.kt [KOTLIN-IOS-9]),
/// có hàng đợi, bài trước/sau (cả trên màn hình khoá), trộn, lặp và tự nối bài tương tự.
library;

import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../../core/native_player.dart';
import '../music_player.dart';
import 'ytm_models.dart';
import 'ytm_store.dart';

class YtmPlayer extends ChangeNotifier {
  YtmPlayer._() {
    NativePlayer.events.listen(_onEvent, onError: (_) {});
    NativePlayer.register(this, _giveUp);
    unawaited(_loadLast());
  }

  /// Bài nghe gần nhất, để trang chủ có ô "Nghe tiếp" sau khi mở lại app.
  SongItem? last;

  Future<void> _loadLast() async {
    try {
      final raw = (await SharedPreferences.getInstance()).getString('ytm_last_v1');
      if (raw == null || last != null) return;
      final m = jsonDecode(raw) as Map;
      last = SongItem(
          videoId: '${m['id']}',
          title: '${m['title']}',
          thumbnail: '${m['thumb']}',
          artists: [for (final a in m['artists'] as List) YtmRef('$a', null)]);
      notifyListeners();
    } catch (_) {}
  }

  Future<void> _saveLast(SongItem s) async {
    last = s;
    try {
      await (await SharedPreferences.getInstance()).setString(
          'ytm_last_v1',
          jsonEncode({
            'id': s.videoId,
            'title': s.title,
            'thumb': s.thumbnail,
            'artists': [for (final a in s.artists) a.name]
          }));
    } catch (_) {}
  }

  static final YtmPlayer i = YtmPlayer._();

  static const _data = MethodChannel('cubix/newpipe'); // [KOTLIN-IOS-8]
  static const _pip = MethodChannel('cubix/pip'); // [KOTLIN-IOS-6]

  List<SongItem> queue = [];
  int index = -1;

  SongItem? get current => index >= 0 && index < queue.length ? queue[index] : null;

  /// "Đang phát từ ...".
  String from = '';

  bool playing = false;
  bool loading = false;
  bool buffering = false;
  String error = '';

  /// Tách riêng: đổi nửa giây một lần, chỉ thanh tua cần vẽ lại.
  final ValueNotifier<Duration> position = ValueNotifier(Duration.zero);
  Duration duration = Duration.zero;

  bool shuffle = false;

  /// 0 = không lặp, 1 = lặp cả hàng đợi, 2 = lặp một bài.
  int repeat = 0;

  /// Hết hàng đợi thì nối thêm bài tương tự (như "Tự động phát" của YouTube Music).
  bool autoRadio = true;

  /// Trình phát gốc đang giữ bài của mục này (mục YouTube lấy mất thì false).
  bool _owns = false;
  bool _endedSeen = false;
  int _seq = 0;
  int _queueSeq = 0;
  int _fails = 0;

  String? _radioSeed;
  String? _radioPlaylist;
  String? _radioToken;
  bool _extending = false;
  List<SongItem>? _unshuffled;

  static String urlOf(SongItem s) => 'https://www.youtube.com/watch?v=${s.videoId}';

  // ---------------- Bắt đầu phát ----------------

  /// Phát một danh sách (album, playlist, kết quả tìm) từ bài [start].
  Future<void> playAll(List<SongItem> songs, {int start = 0, String from = '', bool shuffled = false}) async {
    if (songs.isEmpty) return;
    var list = [...songs];
    var at = start.clamp(0, list.length - 1);
    _newQueue(from);
    if (shuffled) {
      _unshuffled = [...list];
      shuffle = true;
      // Bấm "Trộn bài" thì bài đầu cũng ngẫu nhiên; bấm một bài cụ thể thì giữ bài đó đứng đầu.
      final first = list.removeAt(start == 0 ? math.Random().nextInt(list.length) : at);
      list.shuffle();
      list.insert(0, first);
      at = 0;
    } else {
      shuffle = false;
    }
    queue = list;
    await _open(at);
  }

  /// Phát một bài rồi nối "đài" (các bài tương tự) quanh nó.
  Future<void> playSong(SongItem song) async {
    _newQueue('Đài: ${song.title}');
    shuffle = false;
    queue = [song];
    _radioSeed = song.videoId;
    _radioPlaylist = 'RDAMVM${song.videoId}';
    unawaited(_open(0));
    await _extend();
  }

  /// Phát đài của nghệ sĩ / playlist tự động.
  Future<void> playRadio({required String playlistId, String? videoId, String from = ''}) async {
    _newQueue(from);
    shuffle = false;
    loading = true;
    error = '';
    notifyListeners();
    final seq = _queueSeq;
    try {
      final q = await YtmStore.i.client.queue(videoId: videoId, playlistId: playlistId);
      if (seq != _queueSeq) return;
      if (q.songs.isEmpty) throw const YtmException('Đài này đang trống.');
      queue = [...q.songs];
      _radioPlaylist = playlistId;
      _radioSeed = videoId ?? q.songs.first.videoId;
      _radioToken = q.next;
      await _open(0);
    } catch (e) {
      if (seq != _queueSeq) return;
      loading = false;
      error = YtmStore.message(e);
      notifyListeners();
    }
  }

  void _newQueue(String source) {
    _queueSeq++;
    from = source;
    _radioSeed = null;
    _radioPlaylist = null;
    _radioToken = null;
    _extending = false;
    _unshuffled = null;
    _fails = 0;
  }

  Future<void> jump(int i) => _open(i);

  Future<void> _open(int i, {Duration at = Duration.zero}) async {
    if (i < 0 || i >= queue.length) return;
    final seq = ++_seq;
    index = i;
    final song = queue[i];
    error = '';
    loading = true;
    playing = false;
    buffering = false;
    _endedSeen = false;
    position.value = at;
    duration = song.duration ?? Duration.zero;
    notifyListeners();
    if (song.premiumOnly) {
      loading = false;
      _skipBad('Bài này chỉ dành cho YouTube Music Premium nên app không phát.');
      return;
    }
    NativePlayer.claim(this);
    _owns = true;
    try {
      // Nhạc trên máy đang mở thì tắt hẳn: một lúc một trình phát, một thông báo.
      if (MusicPlayer.instance.current != null) unawaited(MusicPlayer.instance.stop());
      await NativePlayer.control.invokeMethod<Map>('open', {
        'url': urlOf(song),
        'height': 360,
        'audioOnly': true,
        'position': at.inMilliseconds,
        'play': true,
        'music': true,
        'title': song.title,
        'artist': song.artistText,
        'art': song.thumbnail,
      }).timeout(const Duration(seconds: 45));
      if (seq != _seq) return;
      _fails = 0;
      loading = false;
      notifyListeners();
      _prefetchNext();
      if (queue.length - index <= 3) unawaited(_extend());
    } catch (e) {
      if (seq != _seq) return;
      loading = false;
      _skipBad(e is PlatformException ? (e.message ?? e.code) : YtmStore.message(e));
    }
  }

  /// Bài không phát được: báo lỗi rồi sang bài sau, lỗi ba bài liền thì dừng.
  void _skipBad(String message) {
    error = message;
    notifyListeners();
    if (++_fails >= 3 || index + 1 >= queue.length) return;
    final seq = _seq;
    Future<void>.delayed(const Duration(seconds: 2), () {
      if (seq == _seq && error.isNotEmpty) unawaited(_open(index + 1));
    });
  }

  void _prefetchNext() {
    if (index + 1 >= queue.length) return;
    unawaited(_data
        .invokeMethod<void>('prefetch', {'query': urlOf(queue[index + 1])})
        .then((_) {}, onError: (_) {}));
  }

  Future<void> _extend() async {
    if (!autoRadio || _extending || queue.isEmpty) return;
    _extending = true;
    final seq = _queueSeq;
    try {
      final seed = _radioSeed;
      final token = _radioToken;
      final YtmQueue q;
      if (token != null && seed != null) {
        q = await YtmStore.i.client.queueMore(token, videoId: seed, playlistId: _radioPlaylist);
      } else {
        // Chưa có đài (đang phát album, playlist) hoặc đài đã hết: lấy đài mới quanh bài cuối.
        final around = _radioSeed != null && queue.length <= 1 ? _radioSeed! : queue.last.videoId;
        _radioSeed = around;
        _radioPlaylist = 'RDAMVM$around';
        q = await YtmStore.i.client.queue(videoId: around);
      }
      if (seq != _queueSeq) return;
      _radioToken = q.next;
      if (q.likeStatus == 'LIKE' && _radioSeed != null) YtmStore.i.liked.add(_radioSeed!);
      final have = {for (final s in queue) s.videoId};
      final fresh = [for (final s in q.songs) if (!have.contains(s.videoId)) s];
      if (fresh.isEmpty) {
        _radioToken = null;
      } else {
        queue = [...queue, ...fresh];
        _unshuffled?.addAll(fresh);
        notifyListeners();
        _prefetchNext();
      }
    } catch (_) {
      _radioToken = null;
    } finally {
      _extending = false;
    }
  }

  // ---------------- Điều khiển ----------------

  Future<void> next({bool auto = false}) async {
    if (queue.isEmpty) return;
    if (auto && repeat == 2) {
      await seek(Duration.zero);
      await NativePlayer.control.invokeMethod('play');
      return;
    }
    if (index + 1 < queue.length) return _open(index + 1);
    if (repeat == 1) return _open(0);
    await _extend();
    if (index + 1 < queue.length) return _open(index + 1);
    if (auto) {
      playing = false;
      notifyListeners();
    }
  }

  Future<void> prev() async {
    if (queue.isEmpty) return;
    if (position.value > const Duration(seconds: 4)) return seek(Duration.zero);
    if (index > 0) return _open(index - 1);
    if (repeat == 1) return _open(queue.length - 1);
    return seek(Duration.zero);
  }

  Future<void> toggle() async {
    if (current == null || loading) return;
    // Trình phát đang thuộc mục YouTube, hoặc bài trước lỗi: mở lại đúng chỗ.
    if (!_owns || error.isNotEmpty) return _open(index, at: position.value);
    await NativePlayer.control.invokeMethod(playing ? 'pause' : 'play');
  }

  Future<void> pause() async {
    if (_owns && playing) await NativePlayer.control.invokeMethod('pause');
  }

  Future<void> seek(Duration d) async {
    var to = d < Duration.zero ? Duration.zero : d;
    if (duration > Duration.zero && to > duration) to = duration;
    position.value = to;
    if (_owns) await NativePlayer.control.invokeMethod('seek', {'ms': to.inMilliseconds});
  }

  void toggleShuffle() {
    shuffle = !shuffle;
    final now = current;
    if (now != null) {
      if (shuffle) {
        _unshuffled = [...queue];
        final rest = queue.sublist(index + 1)..shuffle();
        queue = [...queue.sublist(0, index + 1), ...rest];
      } else if (_unshuffled != null) {
        queue = _unshuffled!;
        _unshuffled = null;
        index = math.max(0, queue.indexWhere((s) => s.videoId == now.videoId));
      }
    }
    notifyListeners();
    _prefetchNext();
  }

  void cycleRepeat() {
    repeat = (repeat + 1) % 3;
    notifyListeners();
  }

  /// "Phát kế tiếp".
  void playNext(SongItem s) {
    if (current == null) {
      unawaited(playSong(s));
      return;
    }
    final list = [...queue]..removeWhere((x) => x.videoId == s.videoId && x.videoId != current!.videoId);
    final at = list.indexWhere((x) => x.videoId == current!.videoId);
    index = at;
    list.insert(at + 1, s);
    queue = list;
    _unshuffled?.add(s);
    notifyListeners();
    _prefetchNext();
  }

  void addToQueue(SongItem s) {
    if (current == null) {
      unawaited(playSong(s));
      return;
    }
    queue = [...queue, s];
    _unshuffled?.add(s);
    notifyListeners();
  }

  void removeAt(int i) {
    if (i < 0 || i >= queue.length || i == index) return;
    final s = queue[i];
    queue = [...queue]..removeAt(i);
    _unshuffled?.remove(s);
    if (i < index) index--;
    notifyListeners();
  }

  /// Tắt hẳn: bỏ hàng đợi và thông báo.
  Future<void> stop() async {
    _seq++;
    _newQueue('');
    final mine = _owns;
    _owns = false;
    queue = [];
    index = -1;
    playing = false;
    loading = false;
    buffering = false;
    error = '';
    position.value = Duration.zero;
    duration = Duration.zero;
    notifyListeners();
    if (mine) await NativePlayer.control.invokeMethod('stop');
  }

  /// Nút Back ở màn gốc khi đang nghe: đưa app xuống nền thay vì thoát (giữ nhạc chạy).
  Future<bool> moveToBackground() async {
    if (!_owns || !playing) return false;
    try {
      return await _pip.invokeMethod<bool>('background') ?? false;
    } catch (_) {
      return false;
    }
  }

  // ---------------- Từ trình phát ----------------

  void _giveUp() {
    if (!_owns) return;
    _owns = false;
    _seq++;
    playing = false;
    loading = false;
    buffering = false;
    notifyListeners();
  }

  void _onEvent(dynamic e) {
    final song = current;
    if (!_owns || song == null || e is! Map || e['url'] != urlOf(song)) return;
    final command = e['command'];
    if (command == 'next') {
      unawaited(next());
      return;
    }
    if (command == 'prev') {
      unawaited(prev());
      return;
    }
    final p = (e['position'] as num?)?.toInt() ?? 0;
    final d = (e['duration'] as num?)?.toInt() ?? 0;
    if (!loading && d > 0) {
      position.value = Duration(milliseconds: p);
      if (duration.inMilliseconds != d) duration = Duration(milliseconds: d);
    }
    var changed = false;
    final nowPlaying = e['playing'] == true;
    final nowBuffering = e['buffering'] == true;
    final ended = e['ended'] == true;
    final err = '${e['error'] ?? ''}';
    if (nowPlaying != playing) {
      playing = nowPlaying;
      changed = true;
    }
    if (nowBuffering != buffering) {
      buffering = nowBuffering;
      changed = true;
    }
    if (err.isNotEmpty && err != error) {
      error = err;
      changed = true;
    }
    if (changed) notifyListeners();
    if (ended && !_endedSeen) {
      _endedSeen = true;
      if (!loading) unawaited(next(auto: true));
    }
    if (!ended) _endedSeen = false;
  }
}
