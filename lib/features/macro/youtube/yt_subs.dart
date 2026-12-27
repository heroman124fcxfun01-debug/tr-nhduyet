/// Phụ đề và lồng tiếng cho trình phát riêng, làm ngay trong app (không mở trang YouTube).
/// Danh sách phụ đề lấy bằng NewPipeExtractor [KOTLIN-IOS-8]; chữ phụ đề tải thẳng từ YouTube.
/// Chỉ xin phụ đề gốc: YouTube từ chối (429) phụ đề tự dịch, nên tiếng Việt do Google Translate (ML Kit)
/// dịch ngay trên máy.
library;

import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_tts/flutter_tts.dart';
import 'package:google_mlkit_translation/google_mlkit_translation.dart';

import '../../../core/native_player.dart';
import 'yt_native_player.dart';
import 'yt_translate.dart';

export 'yt_translate.dart' show SubCue;

/// Mã tiếng của phụ đề YouTube -> tiếng mà bộ dịch hiểu (null = không dịch được).
TranslateLanguage? _translatable(String base) {
  const alias = {'iw': 'he', 'fil': 'tl', 'in': 'id', 'nb': 'no'};
  final lang = BCP47Code.fromRawValue(alias[base] ?? base);
  return lang == TranslateLanguage.vietnamese ? null : lang;
}

class SubTrack {
  const SubTrack({required this.url, required this.lang, required this.name, required this.auto, required this.ua});
  final String url, lang, name, ua;
  final bool auto;
  String get base => lang.split('-').first.toLowerCase();
}

/// Một lựa chọn phụ đề: [track] có sẵn, [translate] = dịch sang tiếng Việt ngay trên máy.
class SubPick {
  const SubPick(this.track, {this.translate = false});
  final SubTrack track;
  final bool translate;

  String get label => translate
      ? 'Tiếng Việt (Google Translate dịch từ ${track.name})'
      : '${track.name}${track.auto ? ' (tự tạo)' : ''}';

  bool same(SubPick? o) => o != null && o.track.url == track.url && o.translate == translate;
}

class YtSubs extends ChangeNotifier {
  YtSubs._() {
    NativeYt.i.addListener(_changed);
    NativeYt.i.position.addListener(_moved);
    _url = NativeYt.i.current?.url ?? '';
  }

  static final YtSubs i = YtSubs._();

  static const _data = MethodChannel('cubix/newpipe'); // [KOTLIN-IOS-8]

  /// Dòng phụ đề đang hiện (rỗng = không hiện gì).
  final ValueNotifier<String> line = ValueNotifier('');

  /// Phụ đề đang hiện; null = tắt.
  SubPick? pick;
  bool dubbing = false;

  String _url = '';
  Future<List<SubTrack>>? _tracks;
  List<SubCue> _shown = const [];
  List<SubCue> _spoken = const [];

  /// Tệp phụ đề đã tải (mỗi tệp chỉ hỏi YouTube một lần) và việc dịch tương ứng.
  final Map<String, Future<List<SubCue>>> _files = {};
  final Map<String, ViJob> _jobs = {};
  ViJob? _showJob;
  ViJob? _dubJob;
  DateTime? _blockedUntil;

  /// Lồng tiếng đang đọc bản dịch (để ghi nguồn dịch).
  bool get dubTranslated => dubbing && _dubJob != null;

  /// Ngôn ngữ phụ đề người dùng đã chọn, giữ cho video sau ('' = không hiện).
  String _want = '';
  bool _pending = false;

  FlutterTts? _tts;
  Timer? _timer;
  bool _speaking = false;
  int _said = -1;
  int _pos = 0;
  DateTime _posAt = DateTime.now();

  /// Danh sách phụ đề của video đang xem.
  Future<List<SubTrack>> list() {
    final url = NativeYt.i.current?.url ?? '';
    if (url != _url) _forget(url);
    return _tracks ??= _load(url).catchError((Object e) {
      _tracks = null; // lỗi mạng thì lần sau thử lại
      throw e;
    });
  }

  Future<List<SubTrack>> _load(String url) async {
    final r = await _data
        .invokeListMethod<dynamic>('subtitles', {'query': url}).timeout(const Duration(seconds: 45));
    return [
      for (final m in r ?? const [])
        SubTrack(
          url: (m as Map)['url'] as String? ?? '',
          lang: m['lang'] as String? ?? '',
          name: m['name'] as String? ?? '',
          auto: m['auto'] == true,
          ua: m['ua'] as String? ?? '',
        ),
    ];
  }

  /// Phụ đề tiếng Việt tốt nhất: bản người làm, bản tự tạo, rồi mới đến bản dịch (ưu tiên dịch từ tiếng Anh).
  SubPick? vietnamese(List<SubTrack> tracks) {
    if (tracks.isEmpty) return null;
    SubTrack? find(bool Function(SubTrack) ok) {
      for (final t in tracks) {
        if (ok(t)) return t;
      }
      return null;
    }

    final vi = find((t) => t.base == 'vi' && !t.auto) ?? find((t) => t.base == 'vi');
    if (vi != null) return SubPick(vi);
    bool can(SubTrack t) => _translatable(t.base) != null;
    final from = find((t) => t.base == 'en' && !t.auto) ??
        find((t) => t.base == 'en') ??
        find((t) => !t.auto && can(t)) ??
        find(can);
    return from == null ? null : SubPick(from, translate: true);
  }

  /// Hiện phụ đề [p] (null = tắt). Trả về lời báo lỗi, hoặc null nếu xong. [say] báo tiến trình.
  Future<String?> show(SubPick? p, {void Function(String)? say}) async {
    if (p == null) {
      _want = '';
      pick = null;
      _shown = const [];
      _showJob = null;
      line.value = '';
      _arm();
      notifyListeners();
      return null;
    }
    final url = _url;
    try {
      final (cues, job) = await _cues(p, say);
      if (url != _url) return null; // đã sang video khác
      if (cues.isEmpty) return 'YouTube không đưa được chữ phụ đề này.';
      _shown = cues;
      _showJob = job;
      pick = p;
      _want = p.translate ? 'vi' : p.track.base;
      _arm();
      _tick();
      notifyListeners();
      return null;
    } catch (e) {
      return 'Không lấy được phụ đề: $e';
    }
  }

  /// Bật/tắt đọc phụ đề tiếng Việt bằng giọng của máy. Trả về lời báo lỗi, hoặc null nếu xong.
  Future<String?> setDub(bool on, {void Function(String)? say}) async {
    if (!on) {
      dubbing = false;
      _spoken = const [];
      _dubJob = null;
      _said = -1;
      _hush();
      _volume(1);
      _arm();
      notifyListeners();
      return null;
    }
    try {
      final url = NativeYt.i.current?.url ?? '';
      var tts = _tts;
      if (tts == null) {
        tts = FlutterTts();
        tts.setCompletionHandler(() => _speaking = false);
        tts.setCancelHandler(() => _speaking = false);
        tts.setErrorHandler((_) => _speaking = false);
        _tts = tts;
      }
      await tts.setLanguage('vi-VN');
      final has = await tts.isLanguageAvailable('vi-VN');
      if (has == false || has == 0) {
        return 'Máy chưa có giọng đọc tiếng Việt. Cài "Dịch vụ giọng nói của Google" trong Cài đặt Android.';
      }
      final tracks = await list();
      if (tracks.isEmpty) return 'Video này không có phụ đề để lồng tiếng.';
      final p = vietnamese(tracks);
      if (p == null) return 'Phụ đề video này là thứ tiếng bộ dịch chưa hỗ trợ.';
      final (found, job) = await _cues(p, say);
      // Bản dịch đã gộp câu sẵn và còn được điền dần, nên dùng đúng danh sách đó.
      final cues = job != null ? found : joinSentences(found);
      if (url != _url) return 'Video đã đổi, bấm lồng tiếng lại.';
      if (cues.isEmpty) return 'YouTube không đưa được chữ phụ đề để lồng tiếng.';
      _spoken = cues;
      _dubJob = job;
      _said = -1;
      dubbing = true;
      _volume(0.15);
      _arm();
      notifyListeners();
      return null;
    } catch (e) {
      return 'Không lồng tiếng được: $e';
    }
  }

  // ---------------- Theo dõi trình phát ----------------

  void _volume(double v) => unawaited(NativePlayer.control.invokeMethod<void>('volume', {'v': v}).catchError((_) {}));

  void _hush() {
    if (_speaking) {
      _speaking = false;
      unawaited(_tts?.stop());
    }
  }

  /// Bỏ dữ liệu của video cũ.
  void _forget(String url) {
    _url = url;
    _tracks = null;
    _shown = const [];
    _spoken = const [];
    _showJob = null;
    _dubJob = null;
    for (final j in _jobs.values) {
      unawaited(j.close());
    }
    _said = -1;
    pick = null;
    line.value = '';
    _hush();
  }

  void _changed() {
    final yt = NativeYt.i;
    final v = yt.current;
    if (v == null || yt.shorts) {
      // Đóng video, sang Nhạc hoặc Shorts: tắt hết.
      if (pick != null || dubbing || _want.isNotEmpty || _url.isNotEmpty) {
        final was = dubbing;
        dubbing = false;
        _want = '';
        _pending = false;
        _forget('');
        if (was) _volume(1);
        _arm();
        notifyListeners();
      }
      return;
    }
    if (v.url != _url) {
      _forget(v.url);
      _pending = _want.isNotEmpty || dubbing;
      notifyListeners();
    }
    // Chờ trình phát lấy xong luồng rồi mới hỏi phụ đề, khỏi lấy trang video hai lần cùng lúc.
    if (_pending && !yt.opening && yt.playError.isEmpty) {
      _pending = false;
      unawaited(_again());
    }
  }

  /// Sang video mới mà đang bật phụ đề / lồng tiếng thì bật lại cho video đó.
  Future<void> _again() async {
    final url = _url;
    if (_want.isNotEmpty) {
      try {
        final tracks = await list();
        if (url != _url) return;
        SubPick? p;
        if (_want == 'vi') {
          p = vietnamese(tracks);
        } else {
          for (final t in tracks) {
            if (t.base == _want) {
              p = SubPick(t);
              break;
            }
          }
        }
        if (p != null) await show(p);
      } catch (_) {}
    }
    if (dubbing && url == _url) {
      final err = await setDub(true);
      if (err != null && url == _url) await setDub(false);
    }
  }

  void _moved() {
    _pos = NativeYt.i.position.value;
    _posAt = DateTime.now();
  }

  void _arm() {
    final need = pick != null || dubbing;
    if (!need) {
      _timer?.cancel();
      _timer = null;
    } else {
      _moved();
      _timer ??= Timer.periodic(const Duration(milliseconds: 200), (_) => _tick());
    }
  }

  static int _find(List<SubCue> cues, int ms) {
    var lo = 0, hi = cues.length - 1, at = -1;
    while (lo <= hi) {
      final mid = (lo + hi) >> 1;
      if (cues[mid].ms <= ms) {
        at = mid;
        lo = mid + 1;
      } else {
        hi = mid - 1;
      }
    }
    return at;
  }

  /// Cho bộ dịch chạy tiếp khi phụ đề dịch hoặc lồng tiếng đang cần.
  void _drive() {
    for (final j in {_showJob, _dubJob}) {
      if (j != null) unawaited(j.run(() => _pos, () => identical(j, _showJob) || identical(j, _dubJob)));
    }
  }

  void _tick() {
    _drive();
    final yt = NativeYt.i;
    final running = yt.playing && !yt.buffering;
    // Vị trí từ máy chỉ về mỗi nửa giây nên tính thêm khoảng đã trôi.
    final since = running ? DateTime.now().difference(_posAt).inMilliseconds.clamp(0, 700) : 0;
    final ms = _pos + (since * yt.speed).round();
    if (pick != null) {
      final k = _find(_shown, ms);
      line.value = k >= 0 && ms < _shown[k].endMs ? _shown[k].text : '';
    }
    if (!dubbing) return;
    if (!running) {
      _hush();
      return;
    }
    final k = _find(_spoken, ms);
    if (k == _said) return;
    final c = k >= 0 ? _spoken[k] : null;
    // Câu chưa dịch xong: chờ một chút, đừng đánh dấu là đã đọc.
    if (c != null && c.text.isEmpty && ms - c.ms < 1500) return;
    _said = k;
    // Chỉ đọc khi vừa bước vào đoạn; tua vào giữa đoạn thì chờ đoạn kế tiếp.
    if (c != null && ms - c.ms < 1500) {
      unawaited(_say(c, yt.speed));
    } else {
      _hush();
    }
  }

  Future<void> _say(SubCue c, double speed) async {
    final tts = _tts;
    if (tts == null) return;
    final secs = (c.endMs - c.ms) / 1000.0 / (speed <= 0 ? 1.0 : speed);
    final need = c.text.runes.length / (secs < 0.5 ? 0.5 : secs) / 13.0;
    await tts.setSpeechRate((0.5 * need).clamp(0.45, 0.85).toDouble());
    _speaking = true;
    await tts.speak(c.text);
  }

  // ---------------- Tải, dịch và đọc tệp phụ đề ----------------

  static const _busy = 'YouTube đang giới hạn lượt lấy phụ đề (lỗi 429). App ngừng hỏi 10 phút để khỏi bị chặn lâu hơn.';

  /// Câu phụ đề cho lựa chọn [p]; nếu phải dịch thì kèm việc dịch (chữ được điền dần).
  Future<(List<SubCue>, ViJob?)> _cues(SubPick p, void Function(String)? say) async {
    final key = '$_url|${p.track.lang}|${p.track.auto}';
    final raw = await _file(key, p.track);
    if (!p.translate || raw.isEmpty) return (raw, null);
    final from = _translatable(p.track.base)!;
    await _models(from, say);
    var job = _jobs[key];
    if (job == null) {
      if (_jobs.length >= 4) unawaited(_jobs.remove(_jobs.keys.first)!.close());
      OnDeviceTranslator? tr;
      job = ViJob(
        joinSentences(raw, max: 120, span: 7000),
        translate: (text) => (tr ??=
                OnDeviceTranslator(sourceLanguage: from, targetLanguage: TranslateLanguage.vietnamese))
            .translateText(text),
        release: () async {
          final t = tr;
          tr = null;
          await t?.close();
        },
      );
      _jobs[key] = job;
    }
    try {
      await job.first(_pos);
    } catch (_) {
      throw 'Bộ dịch trên máy chưa chạy được, thử lại sau ít phút.';
    }
    return (job.cues, job);
  }

  /// Tải bộ dịch của Google về máy (mỗi thứ tiếng một lần; tiếng Anh có sẵn).
  Future<void> _models(TranslateLanguage from, void Function(String)? say) async {
    final manager = OnDeviceTranslatorModelManager();
    try {
      for (final lang in [from, TranslateLanguage.vietnamese]) {
        if (lang == TranslateLanguage.english || await manager.isModelDownloaded(lang.bcpCode)) continue;
        say?.call('Đang tải bộ dịch của Google (khoảng 30 MB, chỉ tải một lần)…');
        await manager.downloadModel(lang.bcpCode, isWifiRequired: false).timeout(const Duration(minutes: 3));
      }
    } catch (_) {
      throw 'Không tải được bộ dịch. Kiểm tra mạng và bộ nhớ trống rồi thử lại.';
    }
  }

  /// Tệp phụ đề gốc, mỗi tệp chỉ tải một lần rồi giữ lại dùng chung.
  Future<List<SubCue>> _file(String key, SubTrack t) {
    final have = _files[key];
    if (have != null) return have;
    if (_files.length >= 6) _files.remove(_files.keys.first);
    final f = _download(t);
    _files[key] = f;
    void drop() => _files.remove(key);
    unawaited(f.then<void>((cues) {
      if (cues.isEmpty) drop();
    }, onError: (Object _) => drop()));
    return f;
  }

  Future<List<SubCue>> _download(SubTrack t) async {
    final until = _blockedUntil;
    if (until != null && DateTime.now().isBefore(until)) throw _busy;
    var link = t.url.replaceAll(RegExp(r'&fmt=[^&]*'), '').replaceAll(RegExp(r'&tlang=[^&]*'), '');
    link += '&fmt=json3';
    final client = HttpClient()..connectionTimeout = const Duration(seconds: 15);
    try {
      final req = await client.getUrl(Uri.parse(link));
      if (t.ua.isNotEmpty) req.headers.set('user-agent', t.ua);
      final res = await req.close().timeout(const Duration(seconds: 20));
      final body = await res.transform(utf8.decoder).join().timeout(const Duration(seconds: 20));
      if (res.statusCode == 429) {
        _blockedUntil = DateTime.now().add(const Duration(minutes: 10));
        throw _busy;
      }
      if (res.statusCode != 200) throw 'YouTube từ chối (HTTP ${res.statusCode}).';
      if (body.trim().isEmpty) return const [];
      return parse(body);
    } finally {
      client.close(force: true);
    }
  }

  /// Đọc phụ đề kiểu json3, bỏ dòng lặp và không cho hai dòng chồng giờ nhau.
  @visibleForTesting
  static List<SubCue> parse(String body) {
    final events = (jsonDecode(body) as Map)['events'] as List? ?? const [];
    final raw = <SubCue>[];
    for (final e in events) {
      if (e is! Map || e['segs'] is! List) continue;
      final text = [for (final s in e['segs'] as List) (s is Map ? s['utf8'] : null) ?? '']
          .join()
          .replaceAll(RegExp(r'\s+'), ' ')
          .trim();
      if (text.isEmpty) continue;
      final start = (e['tStartMs'] as num?)?.toInt() ?? 0;
      var long = (e['dDurationMs'] as num?)?.toInt() ?? 0;
      if (long <= 0) long = 2000;
      raw.add(SubCue(start, start + long, text));
    }
    raw.sort((a, b) => a.ms.compareTo(b.ms));
    final out = <SubCue>[];
    for (final c in raw) {
      if (out.isNotEmpty) {
        final l = out.last;
        if (c.ms <= l.endMs && (l.text == c.text || c.text.startsWith('${l.text} '))) {
          l.text = c.text;
          if (c.endMs > l.endMs) l.endMs = c.endMs;
          continue;
        }
        if (c.ms < l.endMs) l.endMs = c.ms;
        if (l.endMs <= l.ms) out.removeLast();
      }
      out.add(c);
    }
    return out;
  }
}
