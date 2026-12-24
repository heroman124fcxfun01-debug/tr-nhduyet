import 'dart:async';
import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:video_player/video_player.dart';

import '../../core/bg_audio.dart';
import 'music_models.dart';
import 'music_store.dart';
import 'music_yt.dart';

/// Trình phát nhạc dùng chung của mục Music: hàng đợi, phát nền, hiện thông báo có nút.
/// Bài trong máy / đã tải phát từ tệp; bài YouTube phát trực tiếp; bài chỉ có thông tin
/// (Spotify, Zing...) được ghép với bản YouTube tương ứng rồi phát.
class MusicPlayer extends ChangeNotifier {
  MusicPlayer._();
  static final MusicPlayer instance = MusicPlayer._();

  final List<Track> queue = [];
  int index = -1;
  bool loading = false;
  bool playing = false;
  bool shuffle = false;

  /// 0 = không lặp, 1 = lặp cả hàng đợi, 2 = lặp một bài.
  int repeat = 0;
  String error = '';
  Duration position = Duration.zero;
  Duration duration = Duration.zero;

  VideoPlayerController? _c;
  int _gen = 0;
  bool _ended = false;
  Timer? _tick;
  Timer? _idle;
  final math.Random _rnd = math.Random();

  Track? get current => index >= 0 && index < queue.length ? queue[index] : null;

  void _hook() {
    BgAudio.instance.external = _onAction;
    BgAudio.instance.onWebAudio = () {
      pause();
    };
  }

  Future<void> _onAction(String a) async {
    if (a == 'toggle') {
      await toggle();
    } else if (a == 'back') {
      await seek(position - const Duration(seconds: 10));
    } else if (a == 'fwd') {
      await seek(position + const Duration(seconds: 10));
    } else if (a.startsWith('seek:')) {
      final ms = int.tryParse(a.substring(5)) ?? 0;
      await seek(Duration(milliseconds: ms));
    } else if (a == 'stop') {
      await stop();
    }
  }

  /// Phát [list] bắt đầu từ bài số [start].
  Future<void> playQueue(List<Track> list, int start) async {
    if (list.isEmpty) return;
    queue
      ..clear()
      ..addAll(list);
    await _open(start.clamp(0, list.length - 1));
  }

  /// Phát một bài ngay (hàng đợi chỉ còn bài đó).
  Future<void> playOne(Track t) => playQueue([t], 0);

  Future<void> _open(int i) async {
    final gen = ++_gen;
    index = i;
    loading = true;
    error = '';
    playing = false;
    position = Duration.zero;
    duration = Duration(milliseconds: current?.durationMs ?? 0);
    _ended = false;
    _idle?.cancel();
    notifyListeners();
    _hook();
    final old = _c;
    _c = null;
    if (old != null) {
      old.removeListener(_onTick);
      unawaited(old.dispose());
    }
    final t = queue[i];
    VideoPlayerController? c;
    try {
      c = await _create(t);
      if (gen != _gen) {
        await c.dispose();
        return;
      }
      _c = c;
      c.addListener(_onTick);
      await c.play();
      loading = false;
      _onTick();
    } catch (e) {
      if (gen != _gen) return;
      loading = false;
      error = '$e'.replaceFirst('Exception: ', '');
    }
    notifyListeners();
    _notif();
    _tick ??= Timer.periodic(const Duration(seconds: 5), (_) {
      if (playing) _notif();
    });
  }

  Future<VideoPlayerController> _create(Track t) async {
    if (t.hasFile) {
      final c = VideoPlayerController.file(File(t.localPath));
      await c.initialize();
      return c;
    }
    if (t.source == 'local') throw 'Không thấy tệp nhạc "${t.title}" trong máy.';
    if (t.source == 'url') {
      final c = VideoPlayerController.networkUrl(Uri.parse(t.sourceId));
      try {
        await c.initialize().timeout(const Duration(seconds: 25));
      } catch (_) {
        await c.dispose();
        rethrow;
      }
      return c;
    }
    var id = t.ytId;
    if (id.isEmpty) {
      id = await MusicYt.match(t);
      if (id.isEmpty) throw 'Không tìm được bản để phát cho "${t.title}".';
      t.matchId = id;
      MusicStore.instance.touch();
    }
    final info = await MusicYt.audio(id);
    try {
      final c = VideoPlayerController.networkUrl(info.url);
      try {
        await c.initialize().timeout(const Duration(seconds: 25));
        return c;
      } catch (_) {
        await c.dispose();
      }
    } catch (_) {}
    // Phát trực tiếp bị từ chối: tải trọn bài về tạm rồi phát từ tệp.
    final f = await MusicYt.cacheFile(id, info);
    final c = VideoPlayerController.file(f);
    await c.initialize();
    return c;
  }

  void _onTick() {
    final c = _c;
    if (c == null) return;
    final v = c.value;
    position = v.position;
    if (v.duration > Duration.zero) duration = v.duration;
    final was = playing;
    playing = v.isPlaying;
    if (v.hasError && error.isEmpty) error = v.errorDescription ?? 'Lỗi khi phát';
    final atEnd = v.duration > Duration.zero &&
        v.position >= v.duration - const Duration(milliseconds: 300) &&
        !v.isPlaying &&
        !loading;
    if (atEnd && !_ended) {
      _ended = true;
      _onEnd();
      return;
    }
    if (was != playing) {
      _notif();
      _idle?.cancel();
      if (!playing) {
        // Dừng quá lâu thì tắt thông báo nền cho đỡ tốn pin.
        _idle = Timer(const Duration(minutes: 10), () => stop());
      }
    }
    notifyListeners();
  }

  void _onEnd() {
    if (repeat == 2) {
      _ended = false;
      seek(Duration.zero).then((_) => _c?.play());
      return;
    }
    next(auto: true);
  }

  Future<void> next({bool auto = false}) async {
    if (queue.isEmpty) return;
    int i;
    if (shuffle && queue.length > 1) {
      do {
        i = _rnd.nextInt(queue.length);
      } while (i == index);
    } else {
      i = index + 1;
      if (i >= queue.length) {
        if (repeat == 1) {
          i = 0;
        } else {
          if (auto) {
            playing = false;
            position = Duration.zero;
            await _c?.seekTo(Duration.zero);
            await _c?.pause();
            notifyListeners();
            _notif();
          }
          return;
        }
      }
    }
    await _open(i);
  }

  Future<void> prev() async {
    if (queue.isEmpty) return;
    if (position > const Duration(seconds: 3) || index <= 0) {
      if (index <= 0 && repeat == 1 && position <= const Duration(seconds: 3)) {
        await _open(queue.length - 1);
        return;
      }
      await seek(Duration.zero);
      return;
    }
    await _open(index - 1);
  }

  Future<void> toggle() async {
    final c = _c;
    if (c == null) {
      if (current != null && !loading) await _open(index);
      return;
    }
    if (c.value.isPlaying) {
      await c.pause();
    } else {
      if (_ended) {
        _ended = false;
        await c.seekTo(Duration.zero);
      }
      _hook();
      await c.play();
    }
  }

  Future<void> pause() async {
    await _c?.pause();
  }

  Future<void> seek(Duration d) async {
    final c = _c;
    if (c == null) return;
    var t = d;
    if (t < Duration.zero) t = Duration.zero;
    if (duration > Duration.zero && t > duration) t = duration;
    _ended = false;
    await c.seekTo(t);
    position = t;
    notifyListeners();
    _notif();
  }

  void toggleShuffle() {
    shuffle = !shuffle;
    notifyListeners();
  }

  void cycleRepeat() {
    repeat = (repeat + 1) % 3;
    notifyListeners();
  }

  /// Thêm bài vào cuối hàng đợi (bấm "Phát tiếp").
  void enqueue(Track t) {
    queue.add(t);
    if (index < 0) {
      _open(queue.length - 1);
    } else {
      notifyListeners();
    }
  }

  Future<void> stop() async {
    _gen++;
    final old = _c;
    _c = null;
    if (old != null) {
      old.removeListener(_onTick);
      await old.dispose();
    }
    queue.clear();
    index = -1;
    playing = false;
    loading = false;
    position = Duration.zero;
    duration = Duration.zero;
    error = '';
    _tick?.cancel();
    _tick = null;
    _idle?.cancel();
    BgAudio.instance.external = null;
    await BgAudio.instance.stopExternal();
    notifyListeners();
  }

  void _notif() {
    final t = current;
    if (t == null) return;
    final title = t.artist.isEmpty ? t.title : '${t.title} · ${t.artist}';
    BgAudio.instance.showExternal(
        title, playing, position.inMilliseconds, duration.inMilliseconds);
  }
}
