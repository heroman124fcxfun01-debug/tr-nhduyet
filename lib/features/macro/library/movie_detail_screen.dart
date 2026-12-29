import 'dart:async';
import 'dart:collection';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:flutter/material.dart';

import '../../../core/widgets/cat_route.dart';
import 'package:flutter/services.dart';
import 'package:flutter_inappwebview/flutter_inappwebview.dart';
import 'package:phosphor_flutter/phosphor_flutter.dart';

import '../../../core/app_settings.dart';
import '../../../core/bg_audio.dart';
import '../../../core/widgets/mini_disc.dart';
import '../macro_mini.dart';
import '../youtube/yt_player.dart';
import '../../../core/net_speed.dart';
import '../../../core/video_assist.dart';
import '../../../core/video_ctl.dart';
import '../../../core/widgets/learn_banner.dart';
import '../../../core/widgets/video_overlay.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/lux.dart';
import '../../../core/toast.dart';
import '../../../core/widgets/rise_in.dart';
import '../../../core/widgets/slide_stack.dart';
import '../../../core/widgets/glass.dart';
import '../../../core/widgets/lumia_dots.dart';
import '../../../core/widgets/floating_nav.dart' show kTopButton;
import '../../../core/widgets/lux_widgets.dart';
import '../../../core/widgets/neo_components.dart';
import '../../../core/widgets/neo_controls.dart';
import '../../web/web_state.dart';
import 'embed_resolver.dart';
import 'macro_models.dart';
import 'macro_store.dart';
import 'macro_widgets.dart';
import 'player_screen.dart';
import 'shelf_edit.dart';
import '../../../core/widgets/unzoomed.dart';

/// Chi tiết một phim, giao diện kính lỏng. Trên cùng là ô phát phim (quay lại,
/// nút phát, yêu thích và các tùy chọn máy chủ/chất lượng nếu trang có), bên
/// dưới là bìa kèm mô tả trong một ô kính, rồi danh sách tập.
class MovieDetailScreen extends StatefulWidget {
  const MovieDetailScreen({super.key, required this.item, this.ext});

  final MovieItem item;
  final MacroInfo? ext;

  @override
  State<MovieDetailScreen> createState() => _MovieDetailScreenState();
}

class _MovieDetailScreenState extends State<MovieDetailScreen> {
  final _store = MacroStore.instance;
  MacroInfo? _ext;
  List<Episode> _episodes = [];

  /// Movie, OVA, phần khác của bộ này, tìm theo tên trong cùng nguồn.
  List<MovieItem> _related = const [];
  bool _relatedAsked = false;

  /// Tập đã thấy phát ở đoạn đầu/giữa; chỉ tập này mới được tự đánh dấu đã xem khi tới cuối.
  int _armedEp = -1;
  bool _loading = true;
  String _error = '';
  bool _descOpen = false;
  bool _stop = false;
  bool _allEps = false;
  final _jump = TextEditingController();

  /// Tùy chọn phát của trang (4K, 2K, VIETSUB 1080 V1...) và lựa chọn hiện tại.
  List<String> _options = [];
  bool _optionsLoading = false;
  bool _pinned = false;
  Timer? _enlT;
  Timer? _playRetT;
  // Video đã từng chạy chưa (chưa thì còn đang nạp), và lần cuối thấy thời gian phim nhích.
  bool _everPlayed = false;
  bool _seekWait = false;
  double _seekBase = -1;
  double _seekFrom = 0;
  DateTime _seekAt = DateTime.now();
  final ValueNotifier<int> _tick = ValueNotifier<int>(0);
  Timer? _tickT;
  Listenable get _ticker => _tick;
  double _vcLastPos = -1;
  DateTime _posAt = DateTime.now();
  DateTime _openAt = DateTime.now();
  String _pick = '';

  /// Web chạy ẩn bên dưới giao diện: đã mở sẵn trang tập phim, chọn sẵn máy chủ.
  InAppWebViewController? _wc;
  String _embedUrl = '';
  int _embedEp = -1;
  bool _theater = false;
  // Đang chờ trình phát tự phóng to: che bằng màn đen để không lộ trang web phía sau.
  bool _vcWait = false;
  // Đang dạy nút phóng to: gỡ màn đen và lớp điều khiển để chạm được vào trình phát của trang.
  bool _learn = false;
  Timer? _learnT;
  // Trang đòi bấm đúng nút phát của nó: tạm trả trang ra cho chạm, phim chạy thì phóng to lại.
  bool _hand = false;
  Timer? _handT;
  Timer? _startChk;
  // WebView được giữ sống (keepAlive) để chuyển thành trình phát nổi khi thoát ra.
  InAppWebViewKeepAlive _keep = InAppWebViewKeepAlive();
  bool _handed = false;

  /// Nguồn chính chủ có bản quyền (script "chap" trả type "official"): chỉ mở
  /// đúng trang xem và trình phát của trang. Không dò link video, không phát nền,
  /// không can thiệp giao diện hay quảng cáo của trang.
  bool _official = false;
  Timer? _vcWaitT;
  bool _landscape = false;
  bool _ready = false;
  // Trang phim chỉ hiện khi đã có nội dung: trong lúc chờ là nền trơn với bốn chấm chạy.
  bool _shown = false;
  bool _veilGone = false;
  bool _optionsAsked = false;
  DateTime? _epsAt;
  Timer? _showT;
  // Trang trình phát đang tải (đổi tập, đổi server, video đang nạp).
  bool _pageBusy = false;
  // Mở thẳng trang phát (iframe) toàn màn hình thay vì ghim khung trong trang tập:
  // trình phát tự co giãn đúng khung và hiện đủ thanh điều khiển gốc.
  bool _playerMode = false;
  DateTime _fsToastAt = DateTime.fromMillisecondsSinceEpoch(0);
  // Chạm đúp trái/phải để tua lùi/tới 10 giây.
  DateTime _lastUp = DateTime.fromMillisecondsSinceEpoch(0);
  Offset _lastPos = Offset.zero;
  DateTime _lastSeekAt = DateTime.fromMillisecondsSinceEpoch(0);
  int _lastSeekSide = 0;
  String _hint = '';
  int _hintSide = 0;
  Timer? _hintTimer;
  bool _noDirect = true;
  DateTime _directAt = DateTime.now();
  bool _busy = false;
  bool _polling = false;
  Timer? _playTimer;
  Timer? _hideTimer;
  bool _controls = true;
  bool _leaving = false;
  bool _twinOpen = false;
  String _delKey = '';
  Timer? _delTimer;

  MovieItem get item => widget.item;

  @override
  void initState() {
    super.initState();
    _ext = widget.ext ?? _store.extOf(item);
    _store.addListener(_changed);
    VideoCtl.instance.addListener(_vcTick);
    _loadPick();
    _tickT = Timer.periodic(const Duration(milliseconds: 500), (_) => _tick.value++);
  }

  // Đợi hiệu ứng vào màn chạy XONG hẳn rồi mới nạp danh sách tập và tạo WebView. Chờ theo số mili giây
  // cố định thì việc nặng rơi đúng giữa lúc đang chuyển cảnh.
  bool _loadAsked = false;
  Animation<double>? _enter;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_loadAsked) return;
    _loadAsked = true;
    final a = ModalRoute.of(context)?.animation;
    if (a == null || a.isCompleted) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _load();
      });
    } else {
      _enter = a..addStatusListener(_entered);
    }
  }

  void _entered(AnimationStatus s) {
    if (s != AnimationStatus.completed) return;
    _enter?.removeStatusListener(_entered);
    _enter = null;
    if (mounted) _load();
  }

  @override
  void dispose() {
    _stop = true;
    _enter?.removeStatusListener(_entered);
    _tickT?.cancel();
    _tick.dispose();
    _playTimer?.cancel();
    _showT?.cancel();
    _enlT?.cancel();
    _vcWaitT?.cancel();
    _learnT?.cancel();
    _handT?.cancel();
    _startChk?.cancel();
    _hideTimer?.cancel();
    _hintTimer?.cancel();
    _delTimer?.cancel();
    BgAudio.instance.release(_wc);
    if (!_handed) {
      InAppWebViewController.disposeKeepAlive(_keep).catchError((_) {});
    }
    if (_theater) {
      SystemChrome.setPreferredOrientations(DeviceOrientation.values);
      SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
    }
    _jump.dispose();
    _panelJump.dispose();
    _store.removeListener(_changed);
    VideoCtl.instance.removeListener(_vcTick);
    _playRetT?.cancel();
    super.dispose();
  }

  void _changed() {
    if (mounted) setState(() {});
  }

  /// Theo dõi trình phát: thời gian phim nhích thì không đơ; đã phát được một lần thì không còn là "đang nạp".
  void _vcTick() {
    final v = VideoCtl.instance;
    if (_seekWait) {
      if (_seekBase < 0) {
        if ((v.pos - _seekFrom).abs() > 0.3) _seekBase = v.pos;
      } else if (v.playing && (v.pos - _seekBase).abs() > 0.4) {
        _seekWait = false;
      }
    }
    if (v.pos != _vcLastPos) {
      _vcLastPos = v.pos;
      _posAt = DateTime.now();
    }
    if (v.playing) _everPlayed = true;
    _markSeen(v);
  }

  /// Phát tới 90% thì ghi "đã xem" (trang nguồn không tự báo xong). Bỏ qua video ngắn như quảng cáo.
  void _markSeen(VideoCtl v) {
    if (!_theater || v.dur <= 180 || _embedEp < 0 || _embedEp >= _episodes.length) return;
    if (v.pos < v.dur * 0.85) {
      _armedEp = _embedEp;
    } else if (v.pos >= v.dur * 0.9 && _armedEp == _embedEp && !item.done.contains(_embedEp)) {
      _store.saveProgress(item,
          episode: _embedEp,
          total: _episodes.length,
          positionMs: (v.pos * 1000).round(),
          durationMs: (v.dur * 1000).round(),
          finished: true);
    }
  }

  /// Tùy chọn phát chọn gần nhất của nguồn này, dùng làm mặc định cho lần sau.
  String get _pickKey => 'macro_pick_${item.extId}';

  Future<void> _loadPick() async {
    try {
      final p = await SharedPreferences.getInstance();
      final v = p.getString(_pickKey) ?? '';
      if (v.isNotEmpty && _pick.isEmpty && mounted) setState(() => _pick = v);
    } catch (_) {}
  }

  Future<void> _savePick(String v) async {
    try {
      final p = await SharedPreferences.getInstance();
      if (v.isEmpty) {
        await p.remove(_pickKey);
      } else {
        await p.setString(_pickKey, v);
      }
    } catch (_) {}
  }

  /// Chấm Lumia giữa màn hình khi video chưa chạy lần nào hoặc đang đứng hình chờ nạp.
  Widget _bufferDots() {
    return Positioned.fill(
      child: IgnorePointer(
        // Đứng hình thì không còn tin nhắn nào gửi về, nên phải tự kiểm tra lại mỗi nửa giây.
        child: ListenableBuilder(
          listenable: Listenable.merge([
            VideoCtl.instance,
            _ticker,
          ]),
          builder: (context, _) {
            final v = VideoCtl.instance;
            final stalled = v.playing &&
                DateTime.now().difference(_posAt) > const Duration(milliseconds: 1800);
            if (_seekWait &&
                DateTime.now().difference(_seekAt) > const Duration(seconds: 12)) {
              _seekWait = false;
            }
            final seeking = _seekWait;
            final show = _theater && _ready && !_official && !_learn && !_hand && (!_everPlayed || stalled || seeking);
            if (!show) return const SizedBox.shrink();
            return const Center(child: LumiaDots(dot: 5, width: 64));
          },
        ),
      ),
    );
  }

  /// Đợi có danh sách tập và các nút chất lượng rồi mới mở trang. Nguồn chậm thì không chờ mãi:
  /// có tập 2,2 giây mà chưa thấy nút chất lượng, hoặc quá 6 giây, thì mở luôn.
  void _waitToShow() {
    if (_shown || _showT != null) return;
    final from = DateTime.now();
    _showT = Timer.periodic(const Duration(milliseconds: 100), (t) {
      if (!mounted) return t.cancel();
      final now = DateTime.now();
      final age = now.difference(from).inMilliseconds;
      final eps = _epsAt;
      final ready = !_loading &&
          (_error.isNotEmpty ||
              (_optionsAsked && !_optionsLoading) ||
              (eps != null && now.difference(eps).inMilliseconds >= 2200));
      // Tối thiểu 0,5 giây để không chớp một cái rồi mở.
      if ((ready && age >= 500) || age >= 6000) {
        t.cancel();
        setState(() => _shown = true);
      }
    });
  }

  Future<void> _load({bool refresh = false}) async {
    _waitToShow();
    final ext = _ext;
    if (ext == null) {
      setState(() {
        _loading = false;
        _error = 'Nguồn của phim này đã bị gỡ. Cài lại nguồn để xem tiếp.';
      });
      return;
    }
    setState(() {
      _loading = true;
      _error = '';
    });
    try {
      final eps = await _store.toc(ext, item,
          refresh: refresh, stop: () => _stop);
      if (!mounted) return;
      if (eps.isEmpty) throw const MacroError('Không tìm thấy tập nào.');
      setState(() {
        _episodes = eps;
        _loading = false;
        _epsAt = DateTime.now();
      });
      await _store.markLink(item, lost: false);
      // Lấy link tập trước để trang phim bắt đầu nạp sớm; thông tin phim (bìa, mô tả) lấy sau cùng.
      Future<void>.delayed(const Duration(milliseconds: 250), () {
        if (mounted && !_stop) _loadOptions();
      });
      Future<void>.delayed(const Duration(milliseconds: 700), () {
        if (mounted && !_stop) _loadRelated(ext);
      });
      // Đã có bìa và mô tả từ lần trước thì khỏi chạy lại nguồn.
      if (refresh || item.description.isEmpty || item.cover.isEmpty) {
        _store.detail(ext, item).then((_) {
          if (mounted) setState(() {});
        }).catchError((Object _) {});
      }
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = '$e';
      });
      await _store.markLink(item, lost: true);
    }
  }

  Future<void> _loadRelated(MacroInfo ext) async {
    if (_relatedAsked) return;
    _relatedAsked = true;
    try {
      final found = await _store.related(ext, item, stale: () => _stop || !mounted);
      if (mounted && found.isNotEmpty) setState(() => _related = found);
    } catch (_) {
      // Tìm không được thì thôi, trang phim vẫn dùng bình thường.
    }
  }

  /// Khung "Movie & phần khác": mỗi dòng một phim cùng tên, bấm là mở trang phim đó.
  /// Phần đang xem dở gần nhất lên đầu; xem rồi thì có tích xanh.
  Widget _relatedBox() {
    if (_related.isEmpty) return const SizedBox.shrink();
    // Lấy bản trong tủ (nếu có) để tiến độ luôn mới.
    final list = [for (final r in _related) _store.shelf[r.key] ?? r];
    MovieItem? now;
    for (final i in list) {
      if (i.watching && !_seen(i) && (now == null || i.openedAt > now.openedAt)) now = i;
    }
    if (now != null) {
      list.remove(now);
      list.insert(0, now);
    }
    final cs = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: GlassBox(
        blur: 0,
        radius: 20,
        padding: const EdgeInsets.fromLTRB(10, 8, 10, 8),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            Text('Movie & phần khác · ${list.length}',
                style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w900)),
            const SizedBox(height: 4),
            ConstrainedBox(
              constraints: const BoxConstraints(maxHeight: 148),
              child: ListView.builder(
                shrinkWrap: true,
                padding: EdgeInsets.zero,
                physics: const ClampingScrollPhysics(),
                itemCount: list.length,
                itemBuilder: (_, i) {
                  final it = list[i];
                  return GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTap: () => _openTwin(it),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(vertical: 3),
                      child: Row(
                        children: [
                          CoverImage(it.cover, referer: _ext?.site ?? '', width: 30, height: 42, radius: 5),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Text(it.title,
                                    maxLines: 2,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(fontSize: 11.5, height: 1.25, fontWeight: FontWeight.w800)),
                                _seenLine(it),
                              ],
                            ),
                          ),
                          PhosphorIcon(PhosphorIconsDuotone.caretRight, size: 14, color: cs.onSurfaceVariant),
                        ],
                      ),
                    ),
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }

  /// Movie chỉ cần xem xong một lần; phim bộ thì phải xong hết các tập.
  bool _seen(MovieItem i) => MacroStore.isMovieTitle(i.title) ? i.done.isNotEmpty : i.finished;

  /// Dòng nhỏ dưới tên: "Movie ✓ Đã xem", "Đang xem · tập 5/20"...
  Widget _seenLine(MovieItem i) {
    const green = Color(0xFF1F9D55);
    final movie = MacroStore.isMovieTitle(i.title);
    final seen = _seen(i);
    final String text;
    if (seen) {
      text = movie ? 'Đã xem' : 'Đã xem hết';
    } else if (i.watching) {
      text = movie || i.episodeCount <= 1
          ? 'Đang xem'
          : 'Đang xem · tập ${i.episodeIndex + 1}/${i.episodeCount}';
    } else {
      text = '';
    }
    if (!movie && text.isEmpty) return const SizedBox.shrink();
    final color = seen ? green : (i.watching ? Lux.accentText(Lux.isDark(context)) : null);
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (movie)
          Text('Movie',
              style: TextStyle(
                  fontSize: 10, fontWeight: FontWeight.w800, color: Theme.of(context).colorScheme.onSurfaceVariant)),
        if (movie && text.isNotEmpty) const SizedBox(width: 5),
        if (seen) ...[
          const PhosphorIcon(PhosphorIconsDuotone.checkCircle,
              size: 13, color: green, duotoneSecondaryOpacity: 0.3),
          const SizedBox(width: 3),
        ],
        Flexible(
          child: Text(text,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(fontSize: 10, fontWeight: FontWeight.w800, color: color)),
        ),
      ],
    );
  }

  int get _targetIndex => item.watching && _episodes.isNotEmpty
      ? item.episodeIndex.clamp(0, _episodes.length - 1).toInt()
      : 0;

  /// Xác định kiểu phát của tập sắp xem. Trang nhúng thì mở sẵn trang đó trong
  /// web ẩn (tùy chọn 4K/1080p... đọc ngay từ trang); link trực tiếp thì lấy
  /// danh sách chất lượng của macro.
  Future<void> _loadOptions() async {
    final ext = _ext;
    if (ext == null || _episodes.isEmpty) return;
    setState(() {
      _optionsAsked = true;
      _optionsLoading = true;
    });
    try {
      final idx = _targetIndex;
      final info = await _store.stream(ext, _episodes[idx]);
      if (!mounted) return;
      final first = info.sources.isEmpty ? '' : info.sources.first.url;
      // Sau vài giây, tải trước link của tập kế tiếp để chuyển tập là phát ngay.
      if (idx + 1 < _episodes.length) {
        Timer(const Duration(seconds: 5), () {
          if (mounted && !_busy) _store.warmStream(ext, _episodes[idx + 1]);
        });
      }
      if (info.hint == 'official') {
        // Không mở trang ẩn trước: trang chính chủ chỉ tải khi người dùng bấm phát.
        setState(() {
          _official = true;
          _optionsLoading = false;
        });
        return;
      }
      if (first.isNotEmpty &&
          streamKindOf(first, info.hint) == StreamKind.embed) {
        setState(() {
          _embedUrl = first;
          _embedEp = idx;
        });
        return; // tùy chọn sẽ hiện khi trang ẩn tải xong
      }
      if (info.sources.length > 1) {
        setState(() {
          _options = [for (final s in info.sources) s.label];
          _optionsLoading = false;
        });
        return;
      }
    } catch (_) {}
    if (mounted) setState(() => _optionsLoading = false);
  }

  /// Đọc danh sách máy chủ/chất lượng từ trang ẩn (trang nạp xong chưa chắc đã có).
  Future<void> _pollOptions(InAppWebViewController c) async {
    if (_polling) return;
    _polling = true;
    try {
      for (var i = 0; i < 8 && mounted; i++) {
        final raw = await c.evaluateJavascript(source: EmbedResolver.optionsJs);
        if (raw is List && raw.isNotEmpty) {
          final found = <String>[];
          for (final o in raw) {
            final t = '$o';
            if (!found.contains(t)) found.add(t);
          }
          if (mounted) {
            setState(() {
              _options = found;
              _optionsLoading = false;
            });
          }
          return;
        }
        await Future<void>.delayed(const Duration(milliseconds: 900));
      }
    } catch (_) {
    } finally {
      _polling = false;
    }
    if (mounted) setState(() => _optionsLoading = false);
  }

  InAppWebViewSettings _webSettings(bool needGesture) => InAppWebViewSettings(
        useHybridComposition: false,
        javaScriptEnabled: true,
        allowBackgroundAudioPlaying: !_official,
        javaScriptCanOpenWindowsAutomatically: false,
        supportMultipleWindows: false,
        // Cứng hóa: trang phim không đọc được tệp trong máy, bật cảnh báo trang độc hại.
        allowFileAccess: false,
        allowContentAccess: false,
        allowFileAccessFromFileURLs: false,
        allowUniversalAccessFromFileURLs: false,
        safeBrowsingEnabled: true,
        saveFormData: false,
        useShouldOverrideUrlLoading: true,
        mediaPlaybackRequiresUserGesture: needGesture,
        allowsInlineMediaPlayback: true,
        contentBlockers: _official ? const [] : WebState.instance.rules,
      );

  /// Bấm phát: trang nhúng thì hiện web ẩn lên và xoay ngang; còn lại mở trình
  /// phát riêng ngay tại chỗ vừa bấm.
  Future<void> _play(int index, {Offset? from}) async {
    final ext = _ext;
    if (ext == null || _episodes.isEmpty || _busy) return;
    _busy = true;
    try {
      var url = _embedEp == index ? _embedUrl : '';
      var official = url.isNotEmpty && _official;
      if (url.isEmpty) {
        final info = await _store.stream(ext, _episodes[index]);
        if (!mounted) return;
        official = info.hint == 'official';
        final first = info.sources.isEmpty ? '' : info.sources.first.url;
        if (first.isNotEmpty &&
            streamKindOf(first, info.hint) == StreamKind.embed) {
          url = first;
        }
      }
      if (url.isNotEmpty) {
        _useOfficial(official);
        if (!official && AppSettings.instance.nativePlayer) {
          // Thử lấy link video thật và phát bằng trình phát riêng; không được thì
          // trình phát trả về 'web' và mới mở trang web như trước.
          final r = await _playDirect(index, from);
          if (r == 'web' && mounted) await _startTheater(index, url);
        } else {
          await _startTheater(index, url);
        }
      } else {
        await _playDirect(index, from);
      }
    } catch (e) {
      if (mounted) showToast(context, '$e');
    } finally {
      _busy = false;
    }
  }

  /// Đổi giữa trang chính chủ và trang thường thì dựng web mới, vì hai kiểu
  /// được cài khác nhau.
  void _useOfficial(bool value) {
    if (_official == value) return;
    _official = value;
    // Đã trao web cho trình phát nổi thì _startTheater tự dựng web mới.
    if (_wc != null && !_handed) {
      InAppWebViewController.disposeKeepAlive(_keep).catchError((_) {});
      _wc = null;
      _keep = InAppWebViewKeepAlive();
      _embedUrl = '';
    }
  }

  Future<String?> _playDirect(int index, Offset? from) async {
    final ext = _ext;
    if (ext == null) return null;
    final resume = index == item.episodeIndex && !item.done.contains(index);
    final size = MediaQuery.sizeOf(context);
    final origin = from == null
        ? Alignment.center
        : Alignment((from.dx / size.width) * 2 - 1,
            (from.dy / size.height) * 2 - 1);
    final result = await Navigator.of(context).push(PageRouteBuilder<String>(
      transitionDuration: const Duration(milliseconds: 380),
      reverseTransitionDuration: const Duration(milliseconds: 260),
      pageBuilder: (_, __, ___) => PlayerScreen(
        item: item,
        ext: ext,
        episodes: _episodes,
        index: index,
        resume: resume,
        pick: _pick,
      ),
      transitionsBuilder: (_, anim, __, child) {
        final curved = CurvedAnimation(parent: anim, curve: Curves.easeOutCubic);
        return FadeTransition(
          opacity: curved,
          child: ScaleTransition(
            alignment: origin,
            scale: Tween<double>(begin: 0.15, end: 1).animate(curved),
            child: child,
          ),
        );
      },
    ));
    if (mounted) setState(() {});
    return result;
  }

  // ------------------------------------------------------------- xem phim

  Future<void> _setLandscape(bool on) async {
    _landscape = on;
    await SystemChrome.setPreferredOrientations(on
        ? [DeviceOrientation.landscapeLeft, DeviceOrientation.landscapeRight]
        : [DeviceOrientation.portraitUp]);
    await SystemChrome.setEnabledSystemUIMode(
        on ? SystemUiMode.immersiveSticky : SystemUiMode.edgeToEdge);
    if (mounted) setState(() {});
  }

  /// Hiện web ẩn lên toàn màn hình, xoay ngang (nếu bật) và bấm phát trong trang.
  Future<void> _startTheater(int index, String url) async {
    _store.beginEpisode(item, index, _episodes.length);
    // Xem phim mới: tắt trình phát nổi của phim trước.
    if (MacroMini.instance.active) MacroMini.instance.close();
    YtPlayer.instance.close();
    final recreate = _handed;
    if (recreate) {
      _handed = false;
      _wc = null;
      _keep = InAppWebViewKeepAlive();
    }
    final changed = recreate || _embedEp != index || _embedUrl != url;
    if (changed) {
      _playerMode = false;
      _noDirect = true;
    }
    if (changed || !VideoCtl.instance.fullscreen) VideoCtl.instance.reset();
    _vcWaitT?.cancel();
    _vcWaitT = Timer(const Duration(seconds: 45), () {
      if (mounted) setState(() => _vcWait = false);
    });
    _openAt = DateTime.now();
    _pinned = false;
    _enlT?.cancel();
    _everPlayed = false;
    _playRetT?.cancel();
    _handT?.cancel();
    _startChk?.cancel();
    _hand = false;
    setState(() {
      _theater = true;
      _vcWait = !_official;
      _ready = _official;
      _controls = true;
      _embedEp = index;
      _embedUrl = url;
    });
    // Trang chính chủ để dọc như trình duyệt; bấm phóng to của trang thì mới xoay.
    if (_official) {
      _vcWaitT?.cancel();
      _playTimer?.cancel();
      if (changed) {
        await _wc?.loadUrl(urlRequest: URLRequest(url: WebUri(url)));
      }
      return;
    }
    if (AppSettings.instance.autoRotate) await _setLandscape(true);
    final c = _wc;
    if (changed && c != null) {
      await c.loadUrl(urlRequest: URLRequest(url: WebUri(url)));
    }
    _runPlay();
  }

  /// Gửi lệnh phát vào trang (và mọi khung con) cho tới khi khung video hiện ra.
  void _runPlay() {
    _playTimer?.cancel();
    final started = DateTime.now();
    var allowed = false;
    _playTimer = Timer.periodic(const Duration(milliseconds: 300), (t) async {
      if (!mounted || !_theater) {
        t.cancel();
        return;
      }
      final waited = DateTime.now().difference(started);
      final c = _wc;
      if (c != null) {
        try {
          if (!allowed) {
            await c.setSettings(settings: _webSettings(false));
            allowed = true;
          }
          if (!_playerMode && !_noDirect) {
            final src = await c.evaluateJavascript(
                source: 'window.__cwSrc ? window.__cwSrc() : ""');
            if (src is String && src.startsWith('http')) {
              _playerMode = true;
              _directAt = DateTime.now();
              await c.loadUrl(
                  urlRequest: URLRequest(
                      url: WebUri(src), headers: {'Referer': _embedUrl}));
              return;
            }
          }
          final sinceDirect = DateTime.now().difference(_directAt);
          if (_playerMode && !_ready && sinceDirect > const Duration(seconds: 14)) {
            // Trang phát không tự chạy ngoài trang tập: quay về cách ghim khung cũ.
            _playerMode = false;
            _noDirect = true;
            await c.loadUrl(urlRequest: URLRequest(url: WebUri(_embedUrl)));
            return;
          }
          await c.evaluateJavascript(
              source: 'window.__cwGo && window.__cwGo();');
          final st = await c.evaluateJavascript(
              source: 'window.__cwStatus ? window.__cwStatus() : ""');
          if (st == 'pinned' &&
              !_ready &&
              (!_playerMode || sinceDirect > const Duration(milliseconds: 1500)) &&
              waited > const Duration(milliseconds: 1400)) {
            if (mounted) {
              setState(() => _ready = true);
              _showControls();
            }
            // Tự bấm nút phóng to nổi trên video (như người dùng tự bấm). Video có thể chưa kịp
            // hiện trong khung nên thử lại mỗi 1,2 giây tới khi vào được toàn màn hình (tối đa 40 giây).
            _pinned = true;
            _runEnlarge();
            _checkStarted(const Duration(seconds: 15));
            // Gửi lại lệnh phát tới khi video chạy được lần đầu (trang nặng nạp chậm thì lệnh trước đã hết hạn).
            _playRetT?.cancel();
            final retStart = DateTime.now();
            _playRetT = Timer.periodic(const Duration(milliseconds: 800), (rt) {
              if (!mounted ||
                  !_theater ||
                  _everPlayed ||
                  VideoCtl.instance.playing ||
                  DateTime.now().difference(retStart) > const Duration(seconds: 45)) {
                rt.cancel();
                return;
              }
              try {
                _wc?.evaluateJavascript(source: 'window.__cwGo && window.__cwGo();');
              } catch (_) {}
              VideoCtl.send(_wc, 'play');
            });
            // Đã hiện khung video: ngừng gửi lệnh phát để nút tạm dừng dùng được.
            t.cancel();
            return;
          }
        } catch (_) {}
      }
      if (waited > const Duration(seconds: 25)) {
        if (!_ready && mounted) {
          setState(() => _ready = true);
          _showControls();
        }
        t.cancel();
      }
    });
  }

  /// Gửi lệnh phóng to lặp lại tới khi trình phát vào toàn màn hình (tối đa 40 giây).
  void _runEnlarge() {
    _enlT?.cancel();
    final from = DateTime.now();
    _enlT = Timer.periodic(const Duration(milliseconds: 600), (et) {
      if (!mounted ||
          !_theater ||
          VideoCtl.instance.fullscreen ||
          DateTime.now().difference(from) > const Duration(seconds: 40)) {
        et.cancel();
        return;
      }
      VideoCtl.send(_wc, 'full');
    });
  }

  /// Sau [wait] mà phim vẫn chưa chạy lần nào thì mở trang cho người dùng bấm nút phát của nó.
  void _checkStarted(Duration wait) {
    _startChk?.cancel();
    _startChk = Timer(wait, () {
      if (mounted && !_everPlayed && !VideoCtl.instance.playing) _openHand();
    });
  }

  void _openHand() {
    if (!_theater || _hand || _learn) return;
    _enlT?.cancel();
    _startChk?.cancel();
    _vcWaitT?.cancel();
    setState(() {
      _hand = true;
      _vcWait = false;
    });
    VideoCtl.send(_wc, 'page');
    _handT?.cancel();
    _handT = Timer.periodic(const Duration(milliseconds: 400), (t) {
      if (!mounted || !_theater || !_hand) {
        t.cancel();
        return;
      }
      if (VideoCtl.instance.playing) _closeHand();
    });
  }

  /// Phim đã chạy (hoặc người dùng bấm "Phóng to"): che lại và phóng to như bình thường.
  void _closeHand() {
    _handT?.cancel();
    if (!mounted || !_hand) return;
    _vcWaitT?.cancel();
    _vcWaitT = Timer(const Duration(seconds: 20), () {
      if (mounted) setState(() => _vcWait = false);
    });
    setState(() {
      _hand = false;
      _vcWait = true;
    });
    if (AppSettings.instance.autoRotate) _setLandscape(true);
    _runEnlarge();
  }

  /// Dải nhắc khi đang mở trang để bấm nút phát.
  Widget _handBar() {
    return SafeArea(
      child: Container(
        margin: const EdgeInsets.fromLTRB(12, 8, 12, 0),
        padding: const EdgeInsets.fromLTRB(8, 8, 8, 8),
        decoration: BoxDecoration(
          color: Colors.black87,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: Colors.white24),
        ),
        child: Row(
          children: [
            VideoRoundButton(icon: PhosphorIconsDuotone.x, onTap: _exitTheater),
            const SizedBox(width: 10),
            const Expanded(
              child: Text(
                'Trang này cần bấm nút ▶ của nó một lần. Phim chạy là app tự phóng to lại.',
                style: TextStyle(color: Colors.white, fontSize: 12.5, height: 1.35),
              ),
            ),
            const SizedBox(width: 8),
            VideoRoundButton(icon: PhosphorIconsDuotone.cornersOut, onTap: _closeHand),
          ],
        ),
      ),
    );
  }

  /// Thoát chế độ xem nhưng giữ phim chạy: chuyển thành trình phát nổi ở góc dưới.
  Future<void> _exitTheater() async {
    _playTimer?.cancel();
    _vcWaitT?.cancel();
    _handT?.cancel();
    _startChk?.cancel();
    _hand = false;
    _vcWait = false;
    VideoCtl.instance.reset();
    final c = _official ? null : _wc;
    final url = _embedUrl;
    _playerMode = false;
    _noDirect = true;
    setState(() {
      _theater = false;
      _ready = false;
      // Trang chính chủ: bỏ hẳn web khi thoát (dừng tiếng, không chạy ẩn).
      if (_official) {
        InAppWebViewController.disposeKeepAlive(_keep).catchError((_) {});
        _wc = null;
        _keep = InAppWebViewKeepAlive();
        _embedUrl = '';
      }
    });
    await SystemChrome.setPreferredOrientations(DeviceOrientation.values);
    await SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
    _landscape = false;
    // Dừng tiếng ngay: nạp trang trống rồi mở sẵn lại trang tập phim.
    if (c != null) {
      try {
        await c.setSettings(settings: _webSettings(true));
        await c.loadUrl(urlRequest: URLRequest(url: WebUri('about:blank')));
        await Future<void>.delayed(const Duration(milliseconds: 350));
        if (mounted) {
          await c.loadUrl(urlRequest: URLRequest(url: WebUri(url)));
        }
      } catch (_) {}
    }
    if (mounted) setState(() {});
  }

  /// Chạm đúp bên trái/phải (hoặc chạm tiếp ngay sau khi vừa tua) thì tua 10 giây.
  bool _maybeSeek(Offset pos, Size size) {
    final now = DateTime.now();
    final side = pos.dx < size.width * 0.4
        ? -1
        : (pos.dx > size.width * 0.6 ? 1 : 0);
    final dbl = now.difference(_lastUp).inMilliseconds < 320 &&
        (pos - _lastPos).distance < 90;
    final chain = side != 0 &&
        side == _lastSeekSide &&
        now.difference(_lastSeekAt).inMilliseconds < 700;
    _lastUp = now;
    _lastPos = pos;
    if (side == 0 || !(dbl || chain)) return false;
    _lastSeekSide = side;
    _lastSeekAt = now;
    _lastUp = DateTime.fromMillisecondsSinceEpoch(0);
    _wc?.evaluateJavascript(source: 'window.__cwSeek && window.__cwSeek(${side * 10});');
    _hintTimer?.cancel();
    setState(() {
      _hint = side > 0 ? '+10 giây' : '-10 giây';
      _hintSide = side;
    });
    _hintTimer = Timer(const Duration(milliseconds: 700), () {
      if (mounted) setState(() => _hint = '');
    });
    return true;
  }

  /// Bảng xác nhận kính nhỏ giữa màn hình. Trả về true nếu bấm nút đồng ý.
  Future<bool> _askConfirm(String title, String sub, String okText) async {
    _hideTimer?.cancel();
    final ok = await showGeneralDialog<bool>(
      context: context,
      barrierDismissible: true,
      barrierLabel: 'Đóng',
      barrierColor: Colors.black45,
      transitionDuration: const Duration(milliseconds: 220),
      transitionBuilder: (ctx, a, _, child) => FadeTransition(
        opacity: a,
        child: ScaleTransition(
          scale: Tween<double>(begin: 0.9, end: 1)
              .animate(CurvedAnimation(parent: a, curve: Curves.easeOutCubic)),
          child: child,
        ),
      ),
      pageBuilder: (ctx, _, __) => Center(
        child: Material(
          type: MaterialType.transparency,
          child: GlassBox(
            blur: 0,
            radius: 26,
            width: 300,
            padding: const EdgeInsets.fromLTRB(20, 20, 20, 16),
            tint: Colors.black,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(title,
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                        color: Colors.white,
                        fontSize: 15,
                        fontWeight: FontWeight.w800)),
                const SizedBox(height: 6),
                Text(sub,
                    textAlign: TextAlign.center,
                    style:
                        const TextStyle(color: Colors.white70, fontSize: 13)),
                const SizedBox(height: 16),
                Row(
                  children: [
                    Expanded(
                      child: LuxButton(
                          label: 'Ở lại', height: 40, expand: true, onTap: () => Navigator.pop(ctx, false)),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: LuxButton(
                          label: okText, black: true, height: 40, expand: true, onTap: () => Navigator.pop(ctx, true)),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
    return ok == true;
  }

  /// Hỏi lại trước khi chuyển tập để khỏi bấm nhầm.
  Future<void> _confirmSwitch(int delta) async {
    final target = _embedEp + delta + 1;
    final ok = await _askConfirm(
        delta > 0 ? 'Chuyển sang tập tiếp theo?' : 'Quay lại tập trước?',
        'Tập $target',
        'Chuyển');
    if (!mounted) return;
    if (ok) {
      await _switchEpisode(delta);
    } else {
      _showControls();
    }
  }

  final TextEditingController _panelJump = TextEditingController();

  Widget _panelChip(String text, bool on, VoidCallback onTap) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 8),
        decoration: on
            ? const LuxDecoration(black: true, depth: 2, shadow: false)
            : BoxDecoration(
                borderRadius: BorderRadius.circular(99),
                color: Colors.white.withValues(alpha: 0.16),
                border: Border.all(color: Colors.white.withValues(alpha: 0.35)),
              ),
        child: Text(text,
            style: TextStyle(
                fontSize: 12.5,
                fontWeight: FontWeight.w800,
                color: on ? Lux.goldOnBlack : Colors.white)),
      ),
    );
  }

  /// Một nút gộp: chọn tập (các tập quanh tập đang xem) và đổi máy chủ.
  /// Chọn khác đi thì hiện thông báo xác nhận rồi mới đổi.
  Future<void> _openPanel() async {
    _hideTimer?.cancel();
    final total = _episodes.length;
    final last = total > 0 ? total - 1 : 0;
    final from = (_embedEp - 7).clamp(0, last).toInt();
    final to = (_embedEp + 7).clamp(0, last).toInt();
    _panelJump.clear();
    // Kết quả: ('ep', số tập 0-based) hoặc ('srv', tên máy chủ).
    final res = await showGeneralDialog<(String, Object)>(
      context: context,
      barrierDismissible: true,
      barrierLabel: 'Đóng',
      barrierColor: Colors.black38,
      transitionDuration: const Duration(milliseconds: 260),
      transitionBuilder: (ctx, a, _, child) {
        final c = CurvedAnimation(parent: a, curve: Curves.easeOutCubic);
        return FadeTransition(
          opacity: c,
          child: ScaleTransition(
              alignment: Alignment.topLeft,
              scale: Tween<double>(begin: 0.6, end: 1).animate(c),
              child: child),
        );
      },
      pageBuilder: (ctx, _, __) {
        void jump() {
          final n = int.tryParse(_panelJump.text.trim());
          if (n != null && n >= 1 && n <= total) {
            Navigator.pop(ctx, ('ep', n - 1));
          }
        }

        final mq = MediaQuery.of(ctx);
        return SafeArea(
          child: Align(
            alignment: Alignment.topLeft,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(12, 56, 12, 12),
              child: ConstrainedBox(
                constraints: BoxConstraints(
                    maxWidth: 420, maxHeight: mq.size.height - 90),
                child: Material(
                  type: MaterialType.transparency,
                  child: GlassBox(
                    blur: 0,
                    radius: 26,
                    tint: Colors.black,
                    padding: const EdgeInsets.all(16),
                    child: SingleChildScrollView(
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text('Tập · đang xem ${_embedEp + 1}/$total',
                              style: const TextStyle(
                                  color: Colors.white,
                                  fontSize: 13.5,
                                  fontWeight: FontWeight.w900)),
                          const SizedBox(height: 10),
                          Wrap(
                            spacing: 8,
                            runSpacing: 8,
                            children: [
                              for (var i = from; i <= to; i++)
                                _panelChip('${i + 1}', i == _embedEp,
                                    () => Navigator.pop(ctx, ('ep', i))),
                            ],
                          ),
                          const SizedBox(height: 10),
                          Row(
                            children: [
                              Expanded(
                                child: Container(
                                  height: 38,
                                  padding: const EdgeInsets.symmetric(
                                      horizontal: 12),
                                  decoration: const LuxDecoration(depth: 2, shadow: false),
                                  child: TextField(
                                    controller: _panelJump,
                                    keyboardType: TextInputType.number,
                                    style: const TextStyle(
                                        color: Colors.black87, fontSize: 13),
                                    decoration: const InputDecoration(
                                      isDense: true,
                                      filled: false,
                                      border: InputBorder.none,
                                      enabledBorder: InputBorder.none,
                                      focusedBorder: InputBorder.none,
                                      hintText: 'Nhập số tập khác',
                                      hintStyle: TextStyle(
                                          color: Colors.black38, fontSize: 13),
                                      contentPadding:
                                          EdgeInsets.symmetric(vertical: 11),
                                    ),
                                    onSubmitted: (_) => jump(),
                                  ),
                                ),
                              ),
                              const SizedBox(width: 8),
                              GestureDetector(
                                onTap: jump,
                                child: Container(
                                  width: 38,
                                  height: 38,
                                  decoration: const LuxDecoration(black: true, depth: 2),
                                  child: const PhosphorIcon(PhosphorIconsDuotone.arrowRight,
                                      size: 20, color: Lux.goldOnBlack),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 16),
                          const Text('Máy chủ · chất lượng',
                              style: TextStyle(
                                  color: Colors.white,
                                  fontSize: 13.5,
                                  fontWeight: FontWeight.w900)),
                          const SizedBox(height: 10),
                          if (_options.isEmpty)
                            const Text('Trang chưa có danh sách máy chủ.',
                                style: TextStyle(
                                    color: Colors.white70, fontSize: 12.5))
                          else
                            Wrap(
                              spacing: 8,
                              runSpacing: 8,
                              children: [
                                for (final o in _options)
                                  _panelChip(o, _pick == o,
                                      () => Navigator.pop(ctx, ('srv', o))),
                              ],
                            ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        );
      },
    );
    if (!mounted) return;
    if (res == null) {
      if (_ready) _showControls();
      return;
    }
    if (res.$1 == 'ep') {
      final idx = res.$2 as int;
      if (idx == _embedEp) {
        _showControls();
        return;
      }
      final ok = await _askConfirm(
          'Đổi tập?', 'Chuyển sang tập ${idx + 1}', 'Đổi tập');
      if (!mounted) return;
      if (ok) {
        await _switchEpisode(idx - _embedEp);
      } else {
        _showControls();
      }
    } else {
      final name = res.$2 as String;
      if (name == _pick) {
        _showControls();
        return;
      }
      final ok = await _askConfirm('Đổi máy chủ?', name, 'Đổi máy chủ');
      if (!mounted) return;
      if (!ok) {
        _showControls();
        return;
      }
      setState(() {
        _pick = name;
        _savePick(name);
        _ready = false;
        _controls = true;
      });
      final c = _wc;
      if (c != null) {
        await c.reload();
        _runPlay();
      }
    }
  }

  Future<void> _switchEpisode(int delta) async {
    final next = _embedEp + delta;
    if (next < 0 || next >= _episodes.length || _busy) return;
    final ext = _ext;
    if (ext == null) return;
    _busy = true;
    try {
      if (delta > 0) {
        await _store.saveProgress(item,
            episode: _embedEp,
            total: _episodes.length,
            positionMs: 0,
            durationMs: 0,
            finished: true);
      }
      final info = await _store.stream(ext, _episodes[next]);
      if (!mounted || info.sources.isEmpty) return;
      _useOfficial(info.hint == 'official');
      await _startTheater(next, info.sources.first.url);
    } catch (e) {
      if (mounted) showToast(context, '$e');
    } finally {
      _busy = false;
    }
  }

  // ------------------------------------------------ phim trùng ở nguồn khác

  /// Thông báo khi cùng một phim có ở nguồn khác trong tủ: xem, hoặc xóa ở một
  /// nguồn (bấm hai lần để xác nhận).
  Widget _twinBox() {
    final twins = _store.twinsOf(item);
    if (twins.isEmpty) return const SizedBox.shrink();
    final cs = Theme.of(context).colorScheme;
    final rows = [item, ...twins];
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: GlassBox(
        blur: 0,
        radius: 22,
        padding: const EdgeInsets.fromLTRB(14, 10, 10, 10),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            Row(
              children: [
                PhosphorIcon(PhosphorIconsDuotone.stack, size: 18, color: cs.onSurfaceVariant),
                const SizedBox(width: 8),
                Expanded(
                  child: Text('Phim này cũng có ở ${twins.length} nguồn khác',
                      style: const TextStyle(
                          fontSize: 12.5, fontWeight: FontWeight.w800)),
                ),
                _smallChip(_twinOpen ? 'Ẩn' : 'Xem',
                    () => setState(() => _twinOpen = !_twinOpen)),
              ],
            ),
            AnimatedSize(
              duration: const Duration(milliseconds: 260),
              curve: Curves.easeOutCubic,
              alignment: Alignment.topCenter,
              child: _twinOpen
                  ? Column(
                      children: [for (final r in rows) _twinRow(r)],
                    )
                  : const SizedBox(width: double.infinity),
            ),
          ],
        ),
      ),
    );
  }

  Widget _smallChip(String label, VoidCallback onTap,
      {bool danger = false, bool filled = false}) {
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
        decoration: LuxDecoration(
          black: filled && !danger,
          dark: Lux.isDark(context),
          depth: 2,
          shadow: false,
          fill: danger ? const Color(0xFFE5484D) : null,
        ),
        child: Text(label,
            style: TextStyle(
                fontSize: 11.5,
                fontWeight: FontWeight.w800,
                color: danger
                    ? Colors.white
                    : (filled
                        ? Lux.goldOnBlack
                        : Theme.of(context).colorScheme.onSurface))),
      ),
    );
  }

  Widget _twinRow(MovieItem it) {
    final cs = Theme.of(context).colorScheme;
    final cur = it.key == item.key;
    final src = _store.extOf(it)?.name ?? kExpiredSource;
    final prog = it.watching
        ? 'Tập ${it.episodeIndex + 1}${it.episodeCount > 0 ? '/${it.episodeCount}' : ''}'
        : (it.inShelf ? 'Trong tủ' : 'Chưa xem');
    final arm = _delKey == it.key;
    return Padding(
      padding: const EdgeInsets.only(top: 10),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(cur ? '$src (đang mở)' : src,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                        fontSize: 13, fontWeight: FontWeight.w800)),
                Text(prog,
                    style: TextStyle(fontSize: 11.5, color: cs.onSurfaceVariant)),
              ],
            ),
          ),
          if (!cur) ...[
            _smallChip('Xem', () => _openTwin(it), filled: true),
            const SizedBox(width: 6),
          ],
          if (it.inShelf)
            _smallChip(arm ? 'Bấm lại để xóa' : 'Xóa', () => _deleteTwin(it),
                danger: arm),
        ],
      ),
    );
  }

  /// Bấm lần một: chờ xác nhận (tự hủy sau 4 giây). Bấm lần hai: xóa khỏi tủ.
  void _deleteTwin(MovieItem it) {
    if (_delKey != it.key) {
      _delTimer?.cancel();
      setState(() => _delKey = it.key);
      _delTimer = Timer(const Duration(seconds: 4), () {
        if (mounted) setState(() => _delKey = '');
      });
      return;
    }
    _delTimer?.cancel();
    final src = _store.extOf(it)?.name ?? kExpiredSource;
    final cur = it.key == item.key;
    setState(() => _delKey = '');
    _store.removeFromShelf(it);
    showToast(context, 'Đã xóa phim khỏi tủ ở nguồn $src.');
    if (cur) {
      _leave();
    } else {
      setState(() {});
    }
  }

  Future<void> _openTwin(MovieItem it) async {
    if (_leaving) return;
    setState(() => _leaving = true);
    await Future<void>.delayed(const Duration(milliseconds: 90));
    if (!mounted) return;
    await Navigator.of(context)
        .pushReplacement(cardsRoute<void>((_) => MovieDetailScreen(item: it)));
  }

  /// Hiện các nút điều khiển rồi tự ẩn sau vài giây để không che phim.
  void _showControls() {
    _hideTimer?.cancel();
    if (!_controls && mounted) setState(() => _controls = true);
    _hideTimer = Timer(const Duration(seconds: 3), () {
      if (mounted && _theater && _ready) setState(() => _controls = false);
    });
  }

  /// Rời trang: gỡ web ẩn trước rồi mới quay lại, để chuyển cảnh không bị giật.
  Future<void> _leave() async {
    if (_leaving) return;
    setState(() => _leaving = true);
    await Future<void>.delayed(const Duration(milliseconds: 90));
    if (mounted) Navigator.of(context).pop();
  }

  Widget _webView() {
    return Unzoomed(child: InAppWebView(
      key: ValueKey(_keep),
      keepAlive: _keep,
      initialUrlRequest: URLRequest(url: WebUri(_embedUrl)),
      initialSettings: _webSettings(!_official),
      initialUserScripts: UnmodifiableListView<UserScript>(_official ? const [] : [
        UserScript(
          source: EmbedResolver.frameHook,
          injectionTime: UserScriptInjectionTime.AT_DOCUMENT_START,
          forMainFrameOnly: false,
        ),
        UserScript(
          source: VideoCtl.source,
          injectionTime: UserScriptInjectionTime.AT_DOCUMENT_START,
          forMainFrameOnly: false,
        ),
        UserScript(
          source: BgAudio.js,
          injectionTime: UserScriptInjectionTime.AT_DOCUMENT_START,
          forMainFrameOnly: false,
        ),
        if (WebState.instance.cosmeticUserScript case final hide?) hide,
      ]),
      onConsoleMessage: (c, m) {
        if (VideoCtl.instance.handle(m.message, (on) {
          // Trang vào/ra toàn màn hình giả: xoay ngang theo.
          if (on) _vcWait = false;
          // Vừa phóng to mà phim chưa chạy lần nào: chờ thêm ít giây rồi mở trang cho bấm.
          if (on && _theater && !_everPlayed) _checkStarted(const Duration(seconds: 6));
          if (!on && _theater && !_hand) {
            _vcWait = true;
            _vcWaitT?.cancel();
            _vcWaitT = Timer(const Duration(seconds: 45), () {
              if (mounted) setState(() => _vcWait = false);
            });
          }
          if (_theater && !_hand) _setLandscape(on);
        }, controller: c,
            onLearned: (host, sel) {
          _learnT?.cancel();
        })) {
          return;
        }
        if (m.message.startsWith(BgAudio.prefix)) {
          BgAudio.instance.onMessage(c, m.message);
          return;
        }
        if (m.message == VideoAssist.rotateMessage && _theater) {
          _setLandscape(!_landscape);
        } else if (m.message.startsWith(VideoAssist.diagPrefix)) {
          if (VideoAssist.takeDiag() && mounted) {
            showToast(context, m.message.substring(VideoAssist.diagPrefix.length));
          }
        } else if (m.message == VideoAssist.fullFailMessage && _theater) {
          final now = DateTime.now();
          if (now.difference(_fsToastAt).inSeconds >= 4) {
            _fsToastAt = now;
            showToast(context, 'Android chưa cho tự phóng to, bấm nút phóng to ở góc video nhé.');
          }
        }
      },
      onWebViewCreated: (c) => _wc = c,
      onProgressChanged: (c, p) {
        if (p >= 100 && _pageBusy && mounted) setState(() => _pageBusy = false);
      },
      onLoadStart: (c, url) {
        if (url?.toString() != 'about:blank' && mounted) setState(() => _pageBusy = true);
        // Trang vừa nạp lại (đổi tập, đổi server): che bằng màn đen tới khi trình phát tự phóng to.
        // Trang chính chủ thì để nguyên cho người dùng thấy và bấm.
        if (!_theater || _official || !WebState.instance.videoCtl) return;
        if (url?.toString() == 'about:blank') return;
        VideoCtl.instance.reset();
        _everPlayed = false;
        _vcWaitT?.cancel();
        _vcWaitT = Timer(const Duration(seconds: 45), () {
          if (mounted) setState(() => _vcWait = false);
        });
        if (mounted) setState(() => _vcWait = true);
      },
      onLoadStop: (c, url) async {
        if (mounted && _pageBusy) setState(() => _pageBusy = false);
        if (url == null || url.toString() == 'about:blank') return;
        // Trang phát mở thẳng hoặc trang chính chủ: không ghim/ẩn gì thêm.
        if (_playerMode || _official) return;
        try {
          await c.evaluateJavascript(source: EmbedResolver.embedScript(_pick));
        } catch (_) {}
        _pollOptions(c);
      },
      shouldOverrideUrlLoading: (c, action) async {
        final u = action.request.url;
        if (u == null || !u.scheme.startsWith('http')) {
          if (u?.toString() == 'about:blank') return NavigationActionPolicy.ALLOW;
          return NavigationActionPolicy.CANCEL;
        }
        // Trang chính chủ: đăng nhập / mua gói chuyển trang như trình duyệt.
        if (_official) return NavigationActionPolicy.ALLOW;
        // Đang để người dùng chạm vào trang: lớp quảng cáo không được kéo đi trang khác.
        if (_hand && action.isForMainFrame) {
          final here = (await c.getUrl())?.host ?? '';
          if (here.isNotEmpty && u.host != here) return NavigationActionPolicy.CANCEL;
        }
        if (!_playerMode && action.isForMainFrame && !(action.hasGesture ?? false)) {
          final from = Uri.tryParse(_embedUrl)?.host ?? '';
          if (from.isNotEmpty && u.host != from) {
            return NavigationActionPolicy.CANCEL;
          }
        }
        return NavigationActionPolicy.ALLOW;
      },
      onCreateWindow: (c, a) async => false,
      // Trình phát vào/ra chế độ phóng to: xoay ngang theo, như bình thường.
      onEnterFullscreen: (c) {
        if (_theater) _setLandscape(true);
      },
      onExitFullscreen: (c) {},
      onPermissionRequest: (c, r) async {
        // Trang chính chủ được dùng mã bản quyền (Widevine) như trong trình duyệt,
        // ngoài ra không cấp quyền gì.
        final drm = _official &&
            r.resources
                .every((x) => x == PermissionResourceType.PROTECTED_MEDIA_ID);
        return PermissionResponse(
            resources: r.resources,
            action: drm
                ? PermissionResponseAction.GRANT
                : PermissionResponseAction.DENY);
      },
    ));
  }

  Widget _theaterBtn(PhosphorDuotoneIconData icon, VoidCallback onTap) =>
      VideoRoundButton(icon: icon, onTap: onTap);

  /// Viên thuốc nền đen mờ dùng chung cho chữ trong hàng nút (tập, tốc độ mạng).
  Widget _pillBox(Widget child) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
        decoration: BoxDecoration(
            color: Colors.black45, borderRadius: BorderRadius.circular(18)),
        child: child,
      );

  /// Hàng nút công cụ của chế độ xem: thoát, dạy nút, xoay, đổi tập, chọn tập/server.
  void _startLearn() {
    VideoCtl.startLearn(_wc);
    _vcWaitT?.cancel();
    _learnT?.cancel();
    _learnT = Timer(const Duration(seconds: 150), _stopLearn);
    setState(() {
      _learn = true;
      _vcWait = false;
    });
  }

  void _teachNow() {
    _enlT?.cancel();
    _playRetT?.cancel();
    VideoCtl.send(_wc, 'exit');
    _startLearn();
  }

  void _stopLearn() {
    _learnT?.cancel();
    VideoCtl.stopLearn(_wc);
    if (mounted && _learn) setState(() => _learn = false);
  }

  Widget _toolBar() {
    return Padding(
                    padding: const EdgeInsets.all(8),
                    child: Wrap(
                      runSpacing: 8,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        _theaterBtn(PhosphorIconsDuotone.x, _exitTheater),
                        const SizedBox(width: 8),
                        if (!_official) ...[
                          _theaterBtn(
                              PhosphorIconsDuotone.cursorClick, _startLearn),
                          const SizedBox(width: 8),
                        ],
                        _theaterBtn(
                            _landscape
                                ? PhosphorIconsDuotone.deviceMobile
                                : PhosphorIconsDuotone.deviceRotate, () {
                          _setLandscape(!_landscape);
                          _showControls();
                        }),
                        if (_embedEp > 0) ...[
                          const SizedBox(width: 8),
                          _theaterBtn(PhosphorIconsDuotone.skipBack,
                              () => _confirmSwitch(-1)),
                        ],
                        if (_embedEp + 1 < _episodes.length) ...[
                          const SizedBox(width: 8),
                          _theaterBtn(PhosphorIconsDuotone.skipForward,
                              () => _confirmSwitch(1)),
                        ],
                        const SizedBox(width: 8),
                        GestureDetector(
                          behavior: HitTestBehavior.opaque,
                          onTap: _openPanel,
                          child: _pillBox(Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text('Tập ${_embedEp + 1}',
                                  style: const TextStyle(
                                      color: Colors.white,
                                      fontSize: 13,
                                      fontWeight: FontWeight.w800)),
                              const SizedBox(width: 2),
                              const PhosphorIcon(PhosphorIconsDuotone.caretDown,
                                  size: 18, color: Colors.white),
                            ],
                          )),
                        ),
                        if (!_official) ...[
                          const SizedBox(width: 8),
                          // [KOTLIN-IOS-2] tốc độ mạng
                          _pillBox(const NetSpeedText(
                              style: TextStyle(
                                  color: Lux.goldOnBlack,
                                  fontSize: 12,
                                  fontWeight: FontWeight.w800))),
                        ],
                      ],
                    ),
                  );
  }

  /// Chấm chạy khi trang đang tải + tốc độ mạng, luôn thấy được trong trình phát.
  Widget _loadChip() {
    return Positioned(
      top: MediaQuery.paddingOf(context).top + 8,
      left: 12,
      child: IgnorePointer(
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
          decoration: BoxDecoration(
              color: Colors.black.withOpacity(0.55),
              borderRadius: BorderRadius.circular(14)),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (_pageBusy) ...[
                const LumiaDots(dot: 4, width: 44),
                const SizedBox(width: 8),
              ],
              const NetSpeedText(
                  style: TextStyle(
                      color: Lux.goldOnBlack,
                      fontSize: 11,
                      fontWeight: FontWeight.w800)),
            ],
          ),
        ),
      ),
    );
  }

  Widget _theaterOverlay() {
    final size = MediaQuery.sizeOf(context);
    return Positioned.fill(
      child: Stack(
        children: [
          // Mọi cú chạm đều đi thẳng xuống trình phát của trang (để hiện thanh
          // tiến độ gốc). Chạm bất kỳ chỗ nào thì nút của app ẩn ngay; muốn hiện
          // lại thì chạm vào góc trên bên trái.
          Positioned.fill(
            child: Listener(
              behavior: HitTestBehavior.translucent,
              onPointerUp: (e) {
                if (!_ready) return;
                final corner = e.position.dx < 96 && e.position.dy < 72;
                if (corner) {
                  _showControls();
                } else if (_controls) {
                  _hideTimer?.cancel();
                  setState(() => _controls = false);
                }
              },
              child: const SizedBox.expand(),
            ),
          ),
          Positioned(
            top: 0,
            bottom: 0,
            left: _hintSide < 0 ? 0 : null,
            right: _hintSide > 0 ? 0 : null,
            width: size.width * 0.3,
            child: IgnorePointer(
              child: AnimatedOpacity(
                duration: const Duration(milliseconds: 160),
                opacity: _hint.isEmpty ? 0 : 1,
                child: Center(
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                        horizontal: 16, vertical: 10),
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(99),
                      color: Colors.black.withValues(alpha: 0.5),
                    ),
                    child: Text(_hint.isEmpty ? '+10 giây' : _hint,
                        style: const TextStyle(
                            color: Colors.white,
                            fontSize: 14,
                            fontWeight: FontWeight.w800)),
                  ),
                ),
              ),
            ),
          ),
          if (!_ready)
            Positioned.fill(
              child: ColoredBox(
                color: Colors.black,
                child: Center(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const LumiaDots(),
                      const SizedBox(height: 18),
                      _waitText(),
                    ],
                  ),
                ),
              ),
            ),
          // Đã vào được trang mà đang tải lại / đổi tập: vẫn thấy chấm chạy và tốc độ mạng.
          _bufferDots(),
          if (_ready && !_official && (_pageBusy || !_controls)) _loadChip(),
          Positioned(
            top: 0,
            left: 0,
            child: SafeArea(
              child: IgnorePointer(
                ignoring: false,
                child: AnimatedOpacity(
                  duration: const Duration(milliseconds: 220),
                  opacity: 1,
                  child: _toolBar(),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  // ------------------------------------------------------------------ giao diện

  @override
  Widget build(BuildContext context) {
    final bg = Theme.of(context).scaffoldBackgroundColor;
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (didPop) return;
        if (_theater) {
          // Back là thoát hẳn (dừng phim); muốn thu nhỏ thì bấm nút thu nhỏ trên thanh trình phát.
          _exitTheater();
        } else {
          _leave();
        }
      },
      child: Scaffold(
        backgroundColor: Colors.black,
        resizeToAvoidBottomInset: !_theater,
        body: Stack(
          fit: StackFit.expand,
          children: [
            // Web ẩn nằm dưới giao diện, đã mở sẵn tập đang chọn.
            // Mọi lớp của Stack có khóa cố định: chèn/bỏ lớp web ẩn không làm dựng lại
            // lớp giao diện (nếu không, hiệu ứng vào màn chạy lại lần hai).
            if (_embedUrl.isNotEmpty && !_leaving && !_handed)
              Positioned.fill(
                  key: const ValueKey('hidden-web'),
                  // Trang chính chủ chừa một dải trên cho nút của app, không che trang.
                  top: _official && _theater
                      ? MediaQuery.paddingOf(context).top + 56
                      : 0,
                  child: _webView()),
            Positioned.fill(
              key: const ValueKey('content'),
              child: IgnorePointer(
                ignoring: _theater,
                child: AnimatedOpacity(
                  duration: const Duration(milliseconds: 320),
                  opacity: _theater ? 0 : 1,
                  child: ColoredBox(
                    color: bg,
                    child: Stack(
                      children: [
                        const Positioned.fill(child: GlassBackdrop()),
                        // Đổi số khi mở trang: các khối nổi lên lần lượt đúng lúc đó.
                        SafeArea(
                          child: PageStamp(
                            stamp: _shown ? 1 : 0,
                            child: IgnorePointer(
                              ignoring: !_shown,
                              child: AnimatedOpacity(
                                opacity: _shown ? 1 : 0,
                                duration: const Duration(milliseconds: 320),
                                curve: Curves.easeOut,
                                child: _content(),
                              ),
                            ),
                          ),
                        ),
                        if (!_veilGone) Positioned.fill(key: const ValueKey('veil'), child: _veil()),
                      ],
                    ),
                  ),
                ),
              ),
            ),
            if (_theater)
              ListenableBuilder(
                key: const ValueKey('theater-overlay'),
                listenable: VideoCtl.instance,
                builder: (context, _) => (((VideoCtl.instance.fullscreen || _vcWait) &&
                            WebState.instance.videoCtl) ||
                        _learn ||
                        _hand)
                    ? const SizedBox.shrink()
                    : _theaterOverlay(),
              ),
            if (_theater && WebState.instance.videoCtl)
              ListenableBuilder(
                key: const ValueKey('video-overlay'),
                listenable: VideoCtl.instance,
                builder: (context, _) => VideoCtl.instance.fullscreen && !_learn && !_hand
                    ? VideoOverlay(
                        ctl: VideoCtl.instance,
                        onCommand: (op, [v]) {
                          if (op == 'by' || op == 'seek') {
                            _seekWait = true;
                            _seekBase = -1;
                            _seekFrom = VideoCtl.instance.pos;
                            _seekAt = DateTime.now();
                            _tick.value++;
                          }
                          VideoCtl.send(_wc, op, v);
                          // Bấm nút phát mà phim chưa từng chạy: không ăn thì mở trang cho bấm.
                          if (op == 'toggle' && !_everPlayed) {
                            _checkStarted(const Duration(milliseconds: 1800));
                          }
                        },
                        onExit: _exitTheater,
                        onRotate: () => _setLandscape(!_landscape),
                        topActions: [
                          // Dạy nút phóng to ngay khi đang xem: thoát phóng to giả, rồi chạm nút của trình phát.
                          VideoRoundButton(
                              icon: PhosphorIconsDuotone.cursorClick, onTap: _teachNow),
                          if (_embedEp > 0)
                            VideoRoundButton(
                                icon: PhosphorIconsDuotone.skipBack,
                                onTap: () => _confirmSwitch(-1)),
                          if (_embedEp + 1 < _episodes.length)
                            VideoRoundButton(
                                icon: PhosphorIconsDuotone.skipForward,
                                onTap: () => _confirmSwitch(1)),
                          GestureDetector(
                            behavior: HitTestBehavior.opaque,
                            onTap: _openPanel,
                            child: Container(
                              padding: const EdgeInsets.symmetric(
                                  horizontal: 12, vertical: 7),
                              decoration: BoxDecoration(
                                  color: Colors.black45,
                                  borderRadius: BorderRadius.circular(18)),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Text('Tập ${_embedEp + 1}',
                                      style: const TextStyle(
                                          color: Colors.white,
                                          fontWeight: FontWeight.w800,
                                          fontSize: 13)),
                                  const SizedBox(width: 2),
                                  const PhosphorIcon(PhosphorIconsDuotone.caretDown,
                                      size: 18, color: Colors.white),
                                ],
                              ),
                            ),
                          ),
                          // [KOTLIN-IOS-2] tốc độ mạng
                          _pillBox(const NetSpeedText(
                              style: TextStyle(
                                  color: Lux.goldOnBlack,
                                  fontSize: 12,
                                  fontWeight: FontWeight.w800))),
                        ],
                      )
                    : const SizedBox.shrink(),
              ),
            // Màn đen chờ trình phát tự phóng to: không lộ trang phim phía sau.
            if (_theater && _learn)
              Positioned(
                key: const ValueKey('learn-hint'),
                top: 0,
                left: 0,
                right: 0,
                child: LearnBanner(onClose: _stopLearn),
              ),
            if (_theater && _hand)
              Positioned(
                key: const ValueKey('hand-hint'),
                top: 0,
                left: 0,
                right: 0,
                child: _handBar(),
              ),
            if (_theater && WebState.instance.videoCtl && _vcWait && !_learn && !_hand)
              ListenableBuilder(
                key: const ValueKey('vc-wait'),
                listenable: VideoCtl.instance,
                builder: (context, _) => VideoCtl.instance.fullscreen
                    ? const SizedBox.shrink()
                    : Positioned.fill(
                        child: ColoredBox(
                          color: Colors.black,
                          child: Stack(
                            children: [
                              Center(
                                child: Column(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    const LumiaDots(),
                                    const SizedBox(height: 18),
                                    _waitText(),
                                  ],
                                ),
                              ),
                              Positioned(
                                top: 0,
                                left: 0,
                                child: SafeArea(child: _toolBar()),
                              ),
                            ],
                          ),
                        ),
                      ),
              ),
          ],
        ),
      ),
    );
  }

  /// Màn chờ lúc mới vào phim: bốn chấm chạy giữa nền trơn, nút quay lại nằm đúng chỗ của trang.
  Widget _veil() => IgnorePointer(
        ignoring: _shown,
        child: AnimatedOpacity(
          opacity: _shown ? 0 : 1,
          duration: const Duration(milliseconds: 220),
          onEnd: () {
            if (_shown && mounted) setState(() => _veilGone = true);
          },
          child: SafeArea(
            child: Stack(
              children: [
                Center(
                  child: LumiaDots(
                      color: Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.75), width: 150),
                ),
                Positioned(
                    left: 20, top: 16, child: _circle(PhosphorIconsDuotone.caretLeft, _leave)),
              ],
            ),
          ),
        ),
      );

  /// Bố cục từ dưới lên: ô bìa và tên phim nằm sát đáy màn hình, số tập nhảy
  /// lên ngay phía trên, cuối cùng là ô bấm phát ở trên cùng.
  static const Duration _rise = Duration(milliseconds: 440);

  Widget _content() {
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 8, 12, 10),
      child: Column(
        children: [
          RiseIn(key: const ValueKey('play-box'), always: true, index: 2, duration: _rise, child: _playBox()),
          Expanded(
            child: Align(
              alignment: Alignment.bottomCenter,
              child: SingleChildScrollView(
                reverse: true,
                padding: const EdgeInsets.symmetric(vertical: 12),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    _relatedBox(),
                    _twinBox(),
                    if (_error.isNotEmpty)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 12),
                        child: GlassBox(
                          blur: 0,
                          radius: 22,
                          padding: const EdgeInsets.all(14),
                          child: Column(
                            children: [
                              Text(_error, textAlign: TextAlign.center),
                              const SizedBox(height: 10),
                              if (_ext != null)
                                NeoPrimaryButton(
                                    text: 'Thử lại',
                                    height: 36,
                                    onTap: () => _load(refresh: true)),
                            ],
                          ),
                        ),
                      ),
                    if (_ext != null && _error.isEmpty)
                      RiseIn(
                        key: const ValueKey('episodes'), always: true,
                        index: 1,
                        duration: _rise,
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            _optionsRow(),
                            GlassBox(
                              blur: 0,
                              radius: 26,
                              padding: const EdgeInsets.all(12),
                              child: Column(
                                mainAxisSize: MainAxisSize.min,
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: [
                                  _episodeHeader(),
                                  const SizedBox(height: 10),
                                  _episodeArea(),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                  ],
                ),
              ),
            ),
          ),
          RiseIn(key: const ValueKey('info-box'), always: true, index: 0, duration: _rise, child: _infoBox()),
        ],
      ),
    );
  }

  /// Tiêu đề danh sách tập kèm một ô trắng gõ số tập và nút mũi tên bên cạnh.
  /// Cao theo số ô đang hiện (tập cuối không bị khuất), tối đa 4 hàng rồi mới cuộn.
  Widget _episodeArea() {
    final row = MediaQuery.textScalerOf(context).scale(11) * 1.45 + 10;
    return ConstrainedBox(
      constraints: BoxConstraints(minHeight: row * 2 + 8, maxHeight: row * 4 + 24),
      // Mỗi ô tập tự hiện lần lượt nên không làm mờ cả khối.
      child: _episodes.isEmpty ? const SizedBox.shrink() : SingleChildScrollView(child: _episodeWrap()),
    );
  }

  Widget _episodeHeader() {
    return Row(
      children: [
        Expanded(
          child: Text(
              'Tập · ${_episodes.isNotEmpty ? _episodes.length : (item.episodeCount > 0 ? item.episodeCount : '…')}',
              style:
                  const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w900)),
        ),
        Container(
          width: 108,
          height: kTopButton,
          padding: const EdgeInsets.only(left: 12),
          decoration: const LuxDecoration(),
          child: Row(
            children: [
              Expanded(
                child: TextField(
                  controller: _jump,
                  keyboardType: TextInputType.number,
                  textInputAction: TextInputAction.go,
                  onSubmitted: (_) => _jumpTo(),
                  style: const TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w800,
                      color: Color(0xFF17130F)),
                  decoration: const InputDecoration(
                    isDense: true,
                    border: InputBorder.none,
                    enabledBorder: InputBorder.none,
                    focusedBorder: InputBorder.none,
                    filled: false,
                    contentPadding: EdgeInsets.zero,
                    hintText: 'Số tập',
                    hintStyle: TextStyle(
                        fontSize: 11,
                        color: Color(0xFF8A8A8A),
                        fontWeight: FontWeight.w500),
                  ),
                ),
              ),
              GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: _jumpTo,
                child: const SizedBox(
                  width: kTopButton,
                  height: kTopButton,
                  child: PhosphorIcon(PhosphorIconsDuotone.arrowRight,
                      size: 15, color: Color(0xFF17130F)),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  void _jumpTo() {
    final n = int.tryParse(_jump.text.trim());
    FocusScope.of(context).unfocus();
    if (n == null || n < 1 || n > _episodes.length) {
      showToast(context, 'Nhập số tập từ 1 đến ${_episodes.length}.');
      return;
    }
    _play(n - 1);
  }

  /// Tập 1 đến 5, dấu "...", tập đang xem và vài tập cuối. Bấm "..." để xổ hết.
  Widget _episodeWrap() {
    final total = _episodes.length;
    final show = <int>{};
    if (_allEps || total <= 12) {
      for (var i = 0; i < total; i++) {
        show.add(i);
      }
    } else {
      for (var i = 0; i < 5; i++) {
        show.add(i);
      }
      for (var i = total - 3; i < total; i++) {
        show.add(i);
      }
      if (item.watching && item.episodeIndex >= 0 && item.episodeIndex < total) {
        show.add(item.episodeIndex);
      }
    }
    final order = show.toList()..sort();
    final children = <Widget>[];
    for (var k = 0; k < order.length; k++) {
      final i = order[k];
      if (k > 0 && !_allEps) {
        final gap = (order[k] - order[k - 1]).abs();
        if (gap > 1) children.add(_PopIn(key: ValueKey('dots$i'), index: k, child: _dotsChip()));
      }
      children.add(_PopIn(key: ValueKey('ep$i'), index: k, child: _episodeChip(i)));
    }
    if (_allEps && total > 12) {
      children.add(GestureDetector(
        onTap: () => setState(() => _allEps = false),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
          decoration: neoRaised(context, radius: 10),
          child: const Text('Thu gọn',
              style: TextStyle(fontSize: 11, fontWeight: FontWeight.w800)),
        ),
      ));
    }
    return Wrap(spacing: 8, runSpacing: 8, children: children);
  }

  Widget _dotsChip() {
    return GestureDetector(
      onTap: () => setState(() => _allEps = true),
      child: Container(
        constraints: const BoxConstraints(minWidth: 36),
        padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
        decoration: neoRaised(context, radius: 10),
        child: const Text('···',
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 12, fontWeight: FontWeight.w900)),
      ),
    );
  }

  Widget _circle(PhosphorDuotoneIconData icon, VoidCallback onTap,
      {double size = kTopButton, Color? color, bool filled = false}) {
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: GlassBox(
        blur: 0,
        width: size,
        height: size,
        child: PhosphorIcon(icon,
            size: size * 0.52,
            color: color ?? Theme.of(context).colorScheme.onSurface,
            duotoneSecondaryOpacity: filled ? 1 : 0.2),
      ),
    );
  }

  /// Ô trên cùng: quay lại, nút phát, yêu thích, tùy chọn phát.
  Widget _playBox() {
    final cs = Theme.of(context).colorScheme;
    final hasProgress = item.watching && _episodes.isNotEmpty;
    final ready = !_loading && _episodes.isNotEmpty;
    final label = !ready
        ? (_loading ? 'Đang tải danh sách tập...' : 'Chưa có tập để phát')
        : (hasProgress
            ? 'Xem tiếp tập ${_targetIndex + 1}'
            : 'Phát từ tập 1');
    return GlassBox(
      blur: 0,
      radius: 22,
      padding: const EdgeInsets.all(8),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              _circle(PhosphorIconsDuotone.caretLeft, _leave),
              const SizedBox(width: 8),
              Expanded(
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTapUp: ready
                      ? (d) => _play(_targetIndex, from: d.globalPosition)
                      : null,
                  child: Container(
                    height: kTopButton + 2,
                    alignment: Alignment.center,
                    decoration: LuxDecoration(black: ready, dark: Lux.isDark(context)),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        PhosphorIcon(PhosphorIconsDuotone.play,
                            size: 16,
                            color: ready ? Lux.goldOnBlack : cs.onSurfaceVariant),
                        const SizedBox(width: 6),
                        Flexible(
                          child: AnimatedSwitcher(
                            duration: const Duration(milliseconds: 220),
                            child: Text(label,
                              key: ValueKey(label),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                  fontSize: 12.5,
                                  fontWeight: FontWeight.w900,
                                  color: ready ? Lux.goldOnBlack : cs.onSurfaceVariant)),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              _circle(
                PhosphorIconsDuotone.star,
                () => showFilmMarks(context, item),
                color: item.favorite ? Lux.thread : null,
                filled: item.favorite,
              ),
            ],
          ),
          if (item.watching && item.episodeCount > 0) ...[
            const SizedBox(height: 10),
            Row(
              children: [
                Expanded(child: ProgressStrip(item.epProgress, height: 6)),
                const SizedBox(width: 8),
                Text('${item.episodeIndex + 1}/${item.episodeCount}',
                    style: const TextStyle(
                        fontSize: 11.5, fontWeight: FontWeight.w800)),
              ],
            ),
          ],
        ],
      ),
    );
  }

  /// Tùy chọn phát xếp ngang, lướt để chọn, nằm ngay trên khung tập.
  // Chừa sẵn chỗ: link 1080p, V2... đến sau chỉ mờ vào, không đẩy các khung khác.
  Widget _optionsRow() => SizedBox(
        height: MediaQuery.textScalerOf(context).scale(10) * 1.4 + MediaQuery.textScalerOf(context).scale(10.5) * 1.45 + 34,
        child: AnimatedSwitcher(
          duration: const Duration(milliseconds: 260),
          child: KeyedSubtree(
            // Chỉ mờ vào / ra cả hàng khi nó xuất hiện hay biến mất; từng nút bên trong tự hiện lần lượt.
            key: ValueKey(_options.isEmpty && !_optionsLoading),
            child: SingleChildScrollView(
                physics: const NeverScrollableScrollPhysics(), child: _optionsBody()),
          ),
        ),
      );

  Widget _optionsBody() {
    if (_options.isEmpty && !_optionsLoading) return const SizedBox(width: double.infinity);
    final cs = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Text('Tùy chọn phát',
                  style: TextStyle(
                      fontSize: 10,
                      fontWeight: FontWeight.w800,
                      color: cs.onSurfaceVariant)),
              if (_optionsLoading) ...[
                const SizedBox(width: 8),
                const SizedBox(
                    width: 10,
                    height: 10,
                    child: CircularProgressIndicator(strokeWidth: 1.6)),
              ],
            ],
          ),
          const SizedBox(height: 6),
          SizedBox(
            height: MediaQuery.textScalerOf(context).scale(10.5) * 1.45 + 14,
            child: ListView(
              padding: const EdgeInsets.only(bottom: 4),
              scrollDirection: Axis.horizontal,
              physics: const BouncingScrollPhysics(),
              children: [
                if (_options.isNotEmpty)
                  _PopIn(
                      key: const ValueKey('opt-default'),
                      index: 0,
                      child: Padding(
                          padding: const EdgeInsets.only(right: 6),
                          child: _optionChip('Mặc định', ''))),
                for (var n = 0; n < _options.length; n++)
                  _PopIn(
                      key: ValueKey('opt-${_options[n]}'),
                      index: n + 1,
                      child: Padding(
                          padding: const EdgeInsets.only(right: 6),
                          child: _optionChip(_options[n], _options[n]))),
              ],
            ),
          ),
        ],
      ),
    );
  }

  /// Dòng chờ khi mở tập: kèm số giây và đang chờ gì, để biết chậm ở khâu nào.
  Widget _waitText() => StreamBuilder<int>(
        stream: Stream<int>.periodic(const Duration(seconds: 1), (i) => i),
        builder: (_, __) {
          final sec = DateTime.now().difference(_openAt).inSeconds;
          final st = _pageBusy
              ? 'đang nạp trang'
              : (_playerMode
                  ? 'chờ trình phát'
                  : (_pinned ? 'chờ phóng to' : 'chờ khung video'));
          return Text('Đang mở tập ${_embedEp + 1}... ${sec}s · $st',
              style: const TextStyle(color: Colors.white70, fontSize: 12.5));
        },
      );

  Widget _optionChip(String label, String value) {
    final selected = _pick == value;
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: () {
        setState(() => _pick = value);
        _savePick(value);
        _wc?.reload();
      },
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 220),
        padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
        decoration: LuxDecoration(black: selected, dark: Lux.isDark(context), depth: 2, shadow: false),
        child: Text(label,
            style: TextStyle(
                fontSize: 10.5,
                fontWeight: FontWeight.w800,
                color: selected
                    ? Lux.goldOnBlack
                    : Theme.of(context).colorScheme.onSurface)),
      ),
    );
  }

  /// Ô kính chứa bìa, tên, thông tin và mô tả.
  Widget _infoBox() {
    final cs = Theme.of(context).colorScheme;
    final count = _episodes.isEmpty
        ? (item.episodeCount > 0 ? '${item.episodeCount} tập' : '')
        : '${_episodes.length} tập';
    return GlassBox(
      blur: 0,
      radius: 20,
      padding: const EdgeInsets.all(10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            height: 108,
            child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              CoverImage(item.cover,
                  referer: _ext?.site ?? '', width: 74, height: 108, radius: 6),
              const SizedBox(width: 12),
              Expanded(
                child: SingleChildScrollView(
                  physics: const NeverScrollableScrollPhysics(),
                  child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(item.title,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                            fontSize: 13, fontWeight: FontWeight.w900)),
                    const SizedBox(height: 4),
                    if (item.info.isNotEmpty)
                      Text(item.info,
                          maxLines: 3,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                              fontSize: 10.5, color: cs.onSurfaceVariant)),
                    const SizedBox(height: 4),
                    if (count.isNotEmpty)
                      Text(count,
                          style: const TextStyle(
                              fontWeight: FontWeight.w800, fontSize: 11)),
                    Text(_ext?.name ?? kExpiredSource,
                        style: TextStyle(
                            fontSize: 10, color: cs.onSurfaceVariant)),
                  ],
                )),
              ),
            ],
          ),
          ),
          const SizedBox(height: 10),
          // Ba dòng mô tả chừa sẵn; mô tả đến sau thì mờ vào đúng chỗ.
          ConstrainedBox(
            constraints: BoxConstraints(
                minHeight: MediaQuery.textScalerOf(context).scale(11.5) * 1.4 * 3 + 1),
            child: AnimatedOpacity(
              duration: const Duration(milliseconds: 300),
              opacity: item.description.isEmpty ? 0 : 1,
              child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: () => setState(() => _descOpen = !_descOpen),
              child: AnimatedSize(
                duration: const Duration(milliseconds: 240),
                curve: Curves.easeOutCubic,
                alignment: Alignment.topCenter,
                child: _descOpen
                    ? ConstrainedBox(
                        constraints: BoxConstraints(
                            maxHeight:
                                MediaQuery.sizeOf(context).height * 0.3),
                        child: SingleChildScrollView(
                          child: Text(item.description,
                              style:
                                  const TextStyle(height: 1.4, fontSize: 11.5)),
                        ),
                      )
                    : Text(item.description,
                        maxLines: 3,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(height: 1.4, fontSize: 11.5)),
              ),
            ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _episodeChip(int index) {
    final e = _episodes[index];
    final done = item.done.contains(index);
    final current = item.watching && item.episodeIndex == index;
    return GestureDetector(
      onTapUp: (d) => _play(index, from: d.globalPosition),
      child: Container(
        constraints: const BoxConstraints(minWidth: 40),
        padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
        decoration: neoRaised(context,
            radius: 10, color: current ? AppColors.amberGold : null),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (done)
              Padding(
                padding: const EdgeInsets.only(right: 4),
                child: PhosphorIcon(PhosphorIconsDuotone.check,
                    size: 11, color: current ? Lux.goldOnBlack : Lux.thread),
              ),
            Text(shortEpisode(e.title.isEmpty ? '${index + 1}' : e.title),
                style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w800,
                    color: current ? Lux.goldOnBlack : null)),
          ],
        ),
      ),
    );
  }
}

/// Một ô trong hàng: hiện sau các ô đứng trước (mờ vào, nhích lên, phồng nhẹ).
class _PopIn extends StatelessWidget {
  const _PopIn({super.key, required this.index, required this.child});

  final int index;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    // Ô ở xa (danh sách dài) hiện luôn, không bắt chờ.
    if (index > 15) return child;
    // Trang vừa mở ra (đổi số) thì chạy lại từ đầu, sau khi khung chứa đã nhích lên.
    final stamp = PageStamp.of(context)?.stamp ?? 0;
    final wait = 110 + index * 42;
    const run = 260;
    return TweenAnimationBuilder<double>(
      key: ValueKey(stamp),
      tween: Tween(begin: 0, end: 1),
      duration: Duration(milliseconds: wait + run),
      curve: Interval(wait / (wait + run), 1, curve: Curves.easeOutCubic),
      child: child,
      builder: (_, v, c) => Opacity(
        opacity: v.clamp(0.0, 1.0),
        child: Transform.translate(
          offset: Offset(0, (1 - v) * 16),
          child: Transform.scale(scale: 0.85 + 0.15 * v, child: c),
        ),
      ),
    );
  }
}
