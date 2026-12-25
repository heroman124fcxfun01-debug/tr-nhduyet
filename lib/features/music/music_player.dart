import 'dart:async';
import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:video_player/video_player.dart';
import 'package:youtube_explode_dart/youtube_explode_dart.dart' as yx;

import '../../core/bg_audio.dart';
import '../../core/media_busy.dart';
import 'local_proxy.dart';
import 'vision_yt.dart';
import 'music_models.dart';
import 'music_store.dart';
import 'music_yt.dart';
import 'online/platform_api.dart';

/// Điều khiển trình phát nhúng chính thức đang hiện trên màn hình.
abstract class EmbedBridge {
  Future<void> play();
  Future<void> pause();
  Future<void> seek(Duration d);
  Future<void> skip(int i);
}

/// Trình phát nhạc dùng chung của mục Music: hàng đợi, phát nền, hiện thông báo có nút.
/// Bài trong máy / đã tải phát từ tệp; bài YouTube của Thư viện phát trực tiếp; Deezer phát đoạn
/// nghe thử 30 giây; YouTube Music, Spotify, SoundCloud phát bằng trình phát nhúng của họ ([embed]).
class MusicPlayer extends ChangeNotifier {
  @override
  void notifyListeners() {
    // Bài nhúng hoặc có hình mới làm màn hình vẽ lại liên tục.
    MediaBusy.set('lib', playing && (embed || _v != null));
    super.notifyListeners();
  }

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

  /// Chế độ "Xem" (hình + tiếng) hay "Nghe" (chỉ tiếng). Chỉ có tác dụng với bài YouTube.
  bool video = false;

  /// Bước đang chờ (hiện lên màn hình để dễ tìm chỗ nghẽn) và ghi chú khi phải đổi cách phát.
  String step = '';
  String note = '';

  /// Các chất lượng hình + tiếng của bài đang xem và mục đang chọn.
  List<MuxOpt> muxList = [];
  int qIdx = -1;
  bool _vidOk = false;
  Duration position = Duration.zero;
  Duration duration = Duration.zero;

  VideoPlayerController? _c;

  /// Bài hiện tại đang chạy trong trình phát nhúng.
  bool embed = false;
  EmbedBridge? bridge;

  /// Tên bài đang chạy bên trong một album / danh sách nhúng, và cả danh sách nếu nền tảng cho biết.
  String embedTitle = '';
  String embedArtist = '';
  int embedIndex = 0;
  List<(String, String)> embedItems = [];

  /// Số thứ tự lần mở bài, để khung nhúng biết khi nào phải nạp lại.
  int get openSerial => _gen;

  /// Luồng chỉ-hình (tắt tiếng) chạy song song với luồng tiếng [_c] khi xem video kiểu tách luồng.
  VideoPlayerController? _v;
  VideoPlayerController? _pendingV;
  DateTime _lastSync = DateTime(2000);
  int _gen = 0;
  bool _ended = false;
  Timer? _tick;
  Timer? _idle;
  final math.Random _rnd = math.Random();

  /// Có luồng hình đang phát để vẽ không.
  VideoPlayerController? get videoCtl => _v ?? _c;
  bool get hasVideo => _vidOk && videoCtl != null && videoCtl!.value.isInitialized;
  VideoPlayerController? get controller => _c;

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

  /// Phát [list] bắt đầu từ bài số [start]. [video] true = xem hình + tiếng (bài YouTube).
  Future<void> playQueue(List<Track> list, int start, {bool video = false}) async {
    if (list.isEmpty) return;
    this.video = video;
    qIdx = -1;
    queue
      ..clear()
      ..addAll(list);
    await _open(start.clamp(0, list.length - 1));
  }

  /// Phát một bài ngay (hàng đợi chỉ còn bài đó).
  Future<void> playOne(Track t, {bool video = false}) => playQueue([t], 0, video: video);

  /// Chuyển giữa "Nghe" và "Xem", giữ nguyên vị trí đang nghe.
  Future<void> setVideo(bool v) async {
    if (video == v) return;
    video = v;
    if (current == null) {
      notifyListeners();
      return;
    }
    await _open(index, at: position);
  }

  /// Đổi chất lượng hình, giữ nguyên vị trí.
  Future<void> setQuality(int i) async {
    if (i < 0 || i >= muxList.length || i == qIdx) return;
    qIdx = i;
    await _open(index, at: position);
  }

  Future<void> _open(int i, {Duration? at}) async {
    final gen = ++_gen;
    index = i;
    loading = true;
    error = '';
    note = '';
    step = '';
    _vidOk = false;
    if (at == null) qIdx = -1;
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
    final oldV = _v;
    _v = null;
    _pendingV = null;
    if (oldV != null) unawaited(oldV.dispose());
    final t = queue[i];
    embed = t.isEmbed;
    embedTitle = '';
    embedArtist = '';
    embedIndex = 0;
    embedItems = [];
    MusicStore.instance.markPlayed(t);
    if (embed) {
      // Trình phát nhúng tự tải và báo lại qua embedState / embedEnded / embedError.
      step = 'Đang mở trình phát…';
      notifyListeners();
      if (t.source == 'ytmusic') {
        // YouTube không cho phát nền nên không hiện thông báo phát nền.
        unawaited(BgAudio.instance.stopExternal());
      } else {
        _notif();
        _ensureTick();
      }
      return;
    }
    VideoPlayerController? c;
    try {
      c = await _create(t, gen);
      if (gen != _gen) {
        await c.dispose();
        await _pendingV?.dispose();
        _pendingV = null;
        return;
      }
      _c = c;
      _v = _pendingV;
      _pendingV = null;
      c.addListener(_onTick);
      if (at != null && at > Duration.zero) {
        await c.seekTo(at);
        await _v?.seekTo(at);
      }
      await c.play();
      await _v?.play();
      loading = false;
      step = '';
      _onTick();
    } catch (e) {
      if (gen != _gen) return;
      loading = false;
      error = '$e'.replaceFirst('Exception: ', '');
    }
    notifyListeners();
    _notif();
    _ensureTick();
  }

  void _ensureTick() {
    _tick ??= Timer.periodic(const Duration(seconds: 5), (_) {
      if (playing) _notif();
    });
  }

  // ---------------------------------------------------------------- báo về từ trình phát nhúng

  void embedState(int serial,
      {bool? playing, int? posMs, int? durMs, String? title, String? artist, int? index}) {
    if (serial != _gen || !embed) return;
    loading = false;
    step = '';
    error = '';
    if (posMs != null) position = Duration(milliseconds: posMs);
    if (durMs != null && durMs > 0) duration = Duration(milliseconds: durMs);
    if (title != null && title.isNotEmpty) embedTitle = title;
    if (artist != null) embedArtist = artist;
    if (index != null && index >= 0) embedIndex = index;
    if (playing != null && playing != this.playing) {
      this.playing = playing;
      _notif();
    }
    notifyListeners();
  }

  void embedList(int serial, List<(String, String)> items) {
    if (serial != _gen) return;
    embedItems = items;
    notifyListeners();
  }

  void embedEnded(int serial) {
    if (serial != _gen || !embed) return;
    if (repeat == 2) {
      final b = bridge;
      if (b != null) unawaited(b.seek(Duration.zero).then((_) => b.play()));
      return;
    }
    unawaited(next(auto: true));
  }

  void embedError(int serial, String message) {
    if (serial != _gen || !embed) return;
    loading = false;
    playing = false;
    step = '';
    error = message;
    notifyListeners();
  }

  /// Chờ một bước tối đa [sec] giây; quá hạn thì báo lỗi chữ rõ ràng (nói bước nào) thay vì quay vòng mãi.
  Future<T> _step<T>(String name, Future<T> f, {int sec = 30}) async {
    step = name;
    notifyListeners();
    try {
      return await f.timeout(Duration(seconds: sec));
    } on TimeoutException {
      throw 'Quá $sec giây ở bước "$name".';
    }
  }

  String _lastTry = '';

  VisionInfo? _vis;
  String _visId = '';

  Future<VisionInfo> _vision(String id) async {
    if (_vis != null && _visId == id) return _vis!;
    final v = await _step('Đang lấy luồng YouTube (máy khách visionOS)…', VisionYt.get(id));
    _vis = v;
    _visId = id;
    return v;
  }

  /// Mở một link HLS đã qua cầu nối cục bộ.
  Future<VideoPlayerController?> _openHls(Uri local) async {
    VideoPlayerController? c;
    try {
      c = VideoPlayerController.networkUrl(local, formatHint: VideoFormat.hls);
      await _step('Đang mở luồng HLS…', c.initialize());
      return c;
    } catch (e) {
      _lastTry = '$e'.replaceFirst('Exception: ', '');
      try {
        await c?.dispose();
      } catch (_) {}
      return null;
    }
  }

  /// Mở một link luồng: thử qua cầu nối cục bộ (có User-Agent, Range) trước, rồi mở trực tiếp.
  Future<VideoPlayerController?> _tryOpen(Uri real) async {
    for (final via in const ['bridge', 'direct']) {
      VideoPlayerController? c;
      try {
        final u = via == 'bridge' ? await LocalProxy.serve(real) : real;
        c = VideoPlayerController.networkUrl(u);
        await _step(
            via == 'bridge' ? 'Đang mở luồng qua cầu nối cục bộ…' : 'Đang mở luồng trực tiếp…',
            c.initialize());
        return c;
      } catch (e) {
        _lastTry = '$e';
        try {
          await c?.dispose();
        } catch (_) {}
      }
    }
    return null;
  }

  int _defaultQ(List<MuxOpt> o) {
    // Chất lượng cao nhất không quá 720p (mở nhanh, đỡ tốn dữ liệu).
    final i = o.indexWhere((x) => x.height <= 720);
    return i < 0 ? 0 : i;
  }

  Future<VideoPlayerController> _create(Track t, int gen) async {
    if (t.hasFile) {
      step = 'Đang mở tệp…';
      final c = VideoPlayerController.file(File(t.localPath));
      await c.initialize();
      return c;
    }
    if (t.source == 'local') throw 'Không thấy tệp nhạc "${t.title}" trong máy.';
    if (t.source == 'deezer') {
      final url = await _step('Đang lấy đoạn nghe thử…', PlatformApi.deezerPreview(t.sourceId));
      final c = VideoPlayerController.networkUrl(Uri.parse(url));
      try {
        await _step('Đang mở đoạn nghe thử…', c.initialize());
      } catch (_) {
        await c.dispose();
        rethrow;
      }
      note = 'Deezer chỉ cho nghe thử 30 giây.';
      return c;
    }
    if (t.source == 'url') {
      final c = VideoPlayerController.networkUrl(Uri.parse(t.sourceId));
      try {
        await _step('Đang mở link âm thanh…', c.initialize());
      } catch (_) {
        await c.dispose();
        rethrow;
      }
      return c;
    }
    var id = t.ytId;
    if (id.isEmpty) {
      id = await _step('Đang tìm bản phát trên YouTube…', MusicYt.match(t));
      if (id.isEmpty) throw 'Không tìm được bản để phát cho "${t.title}".';
      t.matchId = id;
      MusicStore.instance.touch();
    }
    // Cách 1 (chạy được khi YouTube chặn các cách cũ): máy khách visionOS, HLS không cần PO Token.
    var visErr = '';
    try {
      final vi = await _vision(id);
      if (gen != _gen) throw 'huy';
      if (video && vi.vars.isNotEmpty) {
        final opts = [for (final v in vi.vars) MuxOpt(v.label, v.height, null, hls: v)];
        muxList = opts;
        if (qIdx < 0 || qIdx >= opts.length) qIdx = _defaultQ(opts);
        final u = await LocalProxy.serveText(vi.masterFor(opts[qIdx].hls!));
        final c = await _openHls(u);
        if (c != null) {
          _vidOk = true;
          return c;
        }
        visErr = _lastTry;
      } else if (!video && vi.audio != null) {
        final c = await _openHls(await LocalProxy.hls(vi.audio!));
        if (c != null) return c;
        visErr = _lastTry;
      } else {
        visErr = 'không có luồng phù hợp';
      }
    } catch (e) {
      if (gen != _gen) rethrow;
      visErr = '$e'.replaceFirst('Exception: ', '');
    }
    muxList = [];
    qIdx = -1;
    if (video) {
      try {
        final opts = await _step('Đang lấy link hình + tiếng (cách dự phòng)…', MusicYt.muxed(id));
        if (gen != _gen) throw 'huy';
        muxList = opts;
        if (qIdx < 0 || qIdx >= opts.length) qIdx = _defaultQ(opts);
        final o = opts[qIdx];
        if (o.split) {
          // Tiếng chạy ở bộ phát chính, hình chạy ở bộ phát phụ tắt tiếng, tự canh cho khớp nhau.
          final ac = await _tryOpen(o.audio!.url);
          if (ac != null) {
            final vc = await _tryOpen(o.info!.url);
            if (vc != null) {
              await vc.setVolume(0);
              _pendingV = vc;
              _vidOk = true;
              return ac;
            }
            await ac.dispose();
          }
        } else {
          final c = await _tryOpen(o.info!.url);
          if (c != null) {
            _vidOk = true;
            return c;
          }
        }
        throw _lastTry.isEmpty ? 'không mở được luồng hình' : _lastTry;
      } catch (e) {
        if (gen != _gen) rethrow;
        // Không có hoặc không mở được luồng hình + tiếng: quay về chỉ nghe, vẫn phát tiếp.
        video = false;
        muxList = [];
        final why = '$e'.replaceFirst('Exception: ', '');
        final all = 'visionOS: $visErr | dự phòng: $why';
        note = 'Không xem được hình (${all.length > 260 ? '${all.substring(0, 260)}…' : all}). Đang chuyển sang chỉ nghe.';
      }
    }
    yx.AudioOnlyStreamInfo info;
    try {
      info = await _step('Đang lấy link âm thanh (cách dự phòng)…', MusicYt.audio(id, forPlay: true));
    } catch (e) {
      if (gen != _gen) rethrow;
      throw 'visionOS: $visErr | dự phòng: $e';
    }
    if (gen != _gen) throw 'huy';
    final c = await _tryOpen(info.url);
    if (c != null) return c;
    // Cầu nối và mở trực tiếp đều bị từ chối: tải trọn bài về tạm rồi phát từ tệp.
    final f = await _step('Đang tải trọn bài về máy tạm…', MusicYt.cacheFile(id, info), sec: 150);
    final fc = VideoPlayerController.file(f);
    await _step('Đang mở tệp tạm…', fc.initialize());
    return fc;
  }

  void _onTick() {
    final c = _c;
    if (c == null) return;
    final v = c.value;
    position = v.position;
    if (v.duration > Duration.zero) duration = v.duration;
    final was = playing;
    playing = v.isPlaying;
    _syncV(v);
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

  /// Giữ luồng hình khớp luồng tiếng: cùng chạy / dừng, lệch quá nửa giây thì kéo lại.
  void _syncV(VideoPlayerValue m) {
    final vc = _v;
    if (vc == null || !vc.value.isInitialized) return;
    if (m.isPlaying != vc.value.isPlaying) {
      if (m.isPlaying) {
        unawaited(vc.play());
      } else {
        unawaited(vc.pause());
      }
    }
    final now = DateTime.now();
    if (now.difference(_lastSync) < const Duration(seconds: 2)) return;
    _lastSync = now;
    final d = (vc.value.position - m.position).inMilliseconds.abs();
    if (d > 500) unawaited(vc.seekTo(m.position));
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
            if (embed) await bridge?.pause();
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
    if (!playing && current != null) _hook();
    if (embed) {
      final b = bridge;
      if (b == null || error.isNotEmpty) {
        if (current != null) await _open(index);
      } else if (playing) {
        await b.pause();
      } else {
        _hook();
        await b.play();
      }
      return;
    }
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
    if (embed) await bridge?.pause();
    await _c?.pause();
  }

  Future<void> seek(Duration d) async {
    final c = _c;
    if (c == null && !embed) return;
    var t = d;
    if (t < Duration.zero) t = Duration.zero;
    if (duration > Duration.zero && t > duration) t = duration;
    _ended = false;
    if (embed) await bridge?.seek(t);
    await c?.seekTo(t);
    await _v?.seekTo(t);
    position = t;
    notifyListeners();
    _notif();
  }

  /// Nhảy tới bài số [i] trong hàng đợi hiện tại.
  Future<void> jump(int i) async {
    if (i < 0 || i >= queue.length) return;
    await _open(i);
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
    final mine = BgAudio.instance.external == null || BgAudio.instance.external == _onAction;
    _gen++;
    final old = _c;
    _c = null;
    if (old != null) {
      old.removeListener(_onTick);
      await old.dispose();
    }
    final oldV = _v;
    _v = null;
    await oldV?.dispose();
    queue.clear();
    index = -1;
    embed = false;
    embedItems = [];
    playing = false;
    loading = false;
    position = Duration.zero;
    duration = Duration.zero;
    error = '';
    note = '';
    step = '';
    _vidOk = false;
    _tick?.cancel();
    _tick = null;
    _idle?.cancel();
    // Thông báo đang thuộc về trang nhạc thì để nguyên.
    if (mine) {
      BgAudio.instance.external = null;
      await BgAudio.instance.stopExternal();
    }
    notifyListeners();
  }

  void _notif() {
    final t = current;
    if (t == null || (embed && t.source == 'ytmusic')) return;
    if (BgAudio.instance.external != _onAction) return; // trang nhạc đang giữ thông báo
    final title = t.artist.isEmpty ? t.title : '${t.title} · ${t.artist}';
    BgAudio.instance.showExternal(
        title, playing, position.inMilliseconds, duration.inMilliseconds);
  }
}
