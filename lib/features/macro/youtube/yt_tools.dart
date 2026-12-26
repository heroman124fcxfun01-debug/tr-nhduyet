import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_inappwebview/flutter_inappwebview.dart';
import 'package:ffmpeg_kit_flutter_new/ffmpeg_kit.dart';
import 'package:ffmpeg_kit_flutter_new/return_code.dart';
import 'package:flutter_tts/flutter_tts.dart';
import 'package:phosphor_flutter/phosphor_flutter.dart';
import 'package:youtube_explode_dart/youtube_explode_dart.dart' as yx;

import '../../../core/toast.dart';
import '../../web/web_tools.dart';
import 'yt_library.dart';

List<yx.YoutubeApiClient> _clients() => [
      yx.YoutubeApiClient.androidVr,
      yx.YoutubeApiClient.ios,
      yx.YoutubeApiClient.tvSimplyEmbedded,
    ];

/// Tải video và lồng tiếng cho mục YouTube thường.
class YtTools {
  /// Chạy ffmpeg; trả null nếu thành công, hoặc dòng báo lỗi.
  static Future<String?> ffmpeg(List<String> args) async {
    try {
      final session = await FFmpegKit.executeWithArguments(args);
      final rc = await session.getReturnCode();
      if (ReturnCode.isSuccess(rc)) return null;
      final log = (await session.getAllLogsAsString()) ?? '';
      final lines = log.trim().split('\n').where((l) => l.trim().isNotEmpty).toList();
      return 'ffmpeg lỗi: ${lines.isEmpty ? rc : lines.last}';
    } catch (e) {
      return 'ffmpeg lỗi: $e';
    }
  }

  static String safeName(String t) {
    var s = t
        .replaceAll(RegExp(r'[\\/:*?"<>|\u0000-\u001f]'), ' ')
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim();
    if (s.length > 80) s = s.substring(0, 80).trim();
    return s.isEmpty ? 'video' : s;
  }

  /// Chọn các bộ sưu tập để lưu video đang xem vào (dùng được cả từ trình phát nổi).
  static Future<void> saveSheet(BuildContext context, String id, String title) async {
    if (id.isEmpty) {
      showToast(context, 'Mở một video rồi hãy lưu.');
      return;
    }
    final lib = YtLibrary.instance;
    await lib.load();
    if (!context.mounted) return;
    Future<String?> ask() {
      final ctl = TextEditingController();
      return showDialog<String>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text('Bộ sưu tập mới'),
          content: TextField(controller: ctl, autofocus: true),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Hủy')),
            FilledButton(
                onPressed: () => Navigator.pop(ctx, ctl.text.trim()),
                child: const Text('Lưu')),
          ],
        ),
      );
    }

    await showModalBottomSheet<void>(
      context: context,
      backgroundColor: Colors.transparent,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, set) => SafeArea(
          child: Container(
            margin: const EdgeInsets.all(12),
            padding: const EdgeInsets.symmetric(vertical: 8),
            decoration: BoxDecoration(
              color: Theme.of(ctx).colorScheme.surface,
              borderRadius: BorderRadius.circular(22),
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Padding(
                  padding: EdgeInsets.fromLTRB(18, 8, 18, 4),
                  child: Align(
                      alignment: Alignment.centerLeft,
                      child: Text('Lưu vào bộ sưu tập',
                          style: TextStyle(fontWeight: FontWeight.w800, fontSize: 15))),
                ),
                for (final c in lib.colls)
                  CheckboxListTile(
                    dense: true,
                    value: lib.has(c, id),
                    title: Text(c.name),
                    onChanged: (_) {
                      lib.toggle(c, id, title);
                      set(() {});
                    },
                  ),
                ListTile(
                  dense: true,
                  leading: const PhosphorIcon(PhosphorIconsDuotone.plus),
                  title: const Text('Bộ sưu tập mới'),
                  onTap: () async {
                    final n = await ask();
                    if (n != null && n.isNotEmpty) {
                      final c = lib.add(n);
                      lib.toggle(c, id, title);
                      set(() {});
                    }
                  },
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  /// Mở bảng chọn chất lượng rồi tải; xong thì mở danh sách Tải xuống.
  static Future<void> download(BuildContext context, String id, String title) async {
    if (id.isEmpty) {
      showToast(context, 'Mở một video rồi hãy tải.');
      return;
    }
    final started = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => _DlSheet(id: id, title: title),
    );
    if (started == true && context.mounted) {
      await showDownloads(context);
    }
  }

  /// Bật/tắt lồng tiếng cho video đang xem. [say] nhận lời báo (mặc định hiện thanh thông báo).
  static Future<void> toggleDub(
      BuildContext context, InAppWebViewController? c, String id,
      {void Function(String)? say}) async {
    void tell(String m) {
      if (say != null) {
        say(m);
      } else if (context.mounted) {
        showToast(context, m);
      }
    }

    final d = YtDub.i;
    if (d.on) {
      await d.stop();
      tell('Đã tắt lồng tiếng.');
      return;
    }
    if (c == null || id.isEmpty) {
      tell('Mở một video rồi hãy bật lồng tiếng.');
      return;
    }
    tell('Đang lấy phụ đề…');
    final err = await d.start(c, id);
    tell(err ??
        'Đã bật lồng tiếng: giọng đọc theo phụ đề tiếng Việt, tiếng gốc nhỏ lại.');
  }
}

class _Opt {
  _Opt(this.label, this.info, this.ext, this.tag, {this.kind = 'plain', this.audio});
  final String kind; // plain, merge (ghép video+tiếng), mp3
  final yx.StreamInfo? audio;
  final String label;
  final yx.StreamInfo info;
  final String ext;
  final String tag;
  int get bytes => info.size.totalBytes;
}

class _DlSheet extends StatefulWidget {
  const _DlSheet({required this.id, required this.title});
  final String id;
  final String title;

  @override
  State<_DlSheet> createState() => _DlSheetState();
}

class _DlSheetState extends State<_DlSheet> {
  final yx.YoutubeExplode _yt = yx.YoutubeExplode();
  List<_Opt>? _opts;
  String _note = '';
  String? _err;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _yt.close();
    super.dispose();
  }

  Future<void> _load() async {
    try {
      // Giống các trang tải: thử từng "máy khách" YouTube riêng, cái nào có link thì dùng; báo rõ lỗi từng cái.
      yx.StreamManifest? m;
      final errs = <String>[];
      for (final c in _clients()) {
        try {
          final r = await _yt.videos.streams
              .getManifest(widget.id, ytClients: [c])
              .timeout(const Duration(seconds: 20));
          if (r.streams.isNotEmpty) {
            m = r;
            break;
          }
          errs.add('một cách lấy link không trả được gì');
        } catch (e) {
          errs.add('${e.toString().split('\n').first}');
        }
      }
      if (m == null) {
        throw errs.isEmpty ? 'YouTube không trả link nào.' : errs.toSet().join(' | ');
      }
      final out = <_Opt>[];
      final mux = m.muxed.toList()
        ..sort((a, b) => b.size.totalBytes.compareTo(a.size.totalBytes));
      for (final s in mux) {
        out.add(_Opt('Video ${s.videoQualityLabel} (có tiếng)', s, s.container.name,
            ' ${s.videoQualityLabel}'));
      }
      var note = '';
      final au = m.audioOnly.toList()
        ..sort((a, b) => b.size.totalBytes.compareTo(a.size.totalBytes));
      // Video chất lượng cao: video và tiếng tải rời rồi ghép bằng ffmpeg (giống các trang tải).
      if (au.isNotEmpty) {
        final vo = m.videoOnly.toList()
          ..sort((a, b) => b.size.totalBytes.compareTo(a.size.totalBytes));
        final seen = <String>{};
        for (final v in vo) {
          if (seen.length >= 4) break;
          if (!seen.add(v.videoQualityLabel)) continue;
          final mp4 = v.container.name == 'mp4';
          // Video mp4 đi với tiếng mp4 (m4a); còn lại ghép vào mkv để chắc chắn ghép được.
          final a = mp4
              ? au.firstWhere((x) => x.container.name == 'mp4', orElse: () => au.first)
              : au.first;
          final okMp4 = mp4 && a.container.name == 'mp4';
          out.add(_Opt(
              'Video ${v.videoQualityLabel} (ghép tiếng, ${okMp4 ? 'mp4' : 'mkv'})',
              v,
              okMp4 ? 'mp4' : 'mkv',
              ' ${v.videoQualityLabel}',
              kind: 'merge',
              audio: a));
        }
      }
      if (au.isNotEmpty) {
        final s = au.first;
        final ext = s.container.name == 'mp4' ? 'm4a' : s.container.name;
        out.add(_Opt('Chỉ âm thanh MP3', s, 'mp3', ' mp3', kind: 'mp3'));
        out.add(_Opt('Chỉ âm thanh gốc ($ext)', s, ext, ' am thanh'));
      }
      if (!mounted) return;
      setState(() {
        _opts = out;
        _note = note;
        if (out.isEmpty) _err = 'YouTube không đưa link tải cho video này.';
      });
    } catch (e) {
      if (mounted) setState(() => _err = 'Không lấy được link tải: $e');
    }
  }

  Stream<List<int>> Function() _src(yx.StreamInfo info) => () async* {
        final yt = yx.YoutubeExplode();
        try {
          yield* yt.videos.streams.get(info);
        } finally {
          yt.close();
        }
      };

  void _go(_Opt o) {
    final info = o.info;
    final name = '${YtTools.safeName(widget.title)}${o.tag}.${o.ext}';
    if (o.kind == 'plain') {
      final yt = yx.YoutubeExplode();
      DownloadCenter.instance.startMulti(
        name,
        info.url,
        o.bytes,
        sub: 'YouTube',
        // Nếu tải nhiều luồng bị từ chối thì quay về cách tải một luồng của thư viện.
        fallback: () async* {
          try {
            yield* yt.videos.streams.get(info);
          } finally {
            yt.close();
          }
        },
      );
    } else if (o.kind == 'merge') {
      final a = o.audio!;
      DownloadCenter.instance.startConvert(
        name,
        [
          DlPart(info.url, o.bytes, info.container.name, fallback: _src(info)),
          DlPart(a.url, a.size.totalBytes, a.container.name, fallback: _src(a)),
        ],
        (temps, out) => YtTools.ffmpeg([
          '-y', '-i', temps[0].path, '-i', temps[1].path,
          '-map', '0:v:0', '-map', '1:a:0', '-c', 'copy',
          if (o.ext == 'mp4') ...['-movflags', '+faststart'],
          '-f', o.ext == 'mp4' ? 'mp4' : 'matroska',
          out.path,
        ]),
        sub: 'YouTube',
      );
    } else {
      DownloadCenter.instance.startConvert(
        name,
        [DlPart(info.url, o.bytes, info.container.name, fallback: _src(info))],
        (temps, out) => YtTools.ffmpeg([
          '-y', '-i', temps[0].path, '-vn',
          '-c:a', 'libmp3lame', '-b:a', '192k', '-f', 'mp3',
          out.path,
        ]),
        sub: 'YouTube',
      );
    }
    Navigator.of(context).pop(true);
  }

  String _mb(int b) => '${(b / 1048576).toStringAsFixed(1)} MB';

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    Widget body;
    if (_err != null) {
      body = Padding(
        padding: const EdgeInsets.all(20),
        child: Text(_err!, style: TextStyle(color: cs.onSurface)),
      );
    } else if (_opts == null) {
      body = const Padding(
        padding: EdgeInsets.all(28),
        child: Center(child: CircularProgressIndicator()),
      );
    } else {
      body = Flexible(
        child: ListView(
          shrinkWrap: true,
          children: [
            for (final o in _opts!)
              ListTile(
                key: ValueKey('dl-${o.label}'),
                leading: PhosphorIcon(o.label.startsWith('Chỉ âm')
                    ? PhosphorIconsDuotone.musicNote
                    : PhosphorIconsDuotone.filmStrip),
                title: Text(o.label),
                subtitle: Text(_mb(o.bytes)),
                onTap: () => _go(o),
              ),
            if (_note.isNotEmpty)
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 4, 20, 12),
                child: Text(_note,
                    style: TextStyle(color: cs.onSurfaceVariant, fontSize: 12)),
              ),
          ],
        ),
      );
    }
    return SafeArea(
      child: Container(
        margin: const EdgeInsets.all(12),
        padding: const EdgeInsets.symmetric(vertical: 8),
        decoration: BoxDecoration(
          color: cs.surface,
          borderRadius: BorderRadius.circular(20),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 10, 20, 6),
              child: Row(
                children: [
                  const PhosphorIcon(PhosphorIconsDuotone.downloadSimple),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      widget.title.isEmpty ? 'Tải video' : widget.title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontWeight: FontWeight.w700),
                    ),
                  ),
                ],
              ),
            ),
            body,
          ],
        ),
      ),
    );
  }
}

class _Seg {
  _Seg(this.ms, this.endMs, this.text);
  final int ms;
  final int endMs;
  final String text;
}

/// Lồng tiếng: đọc phụ đề (tự dịch sang tiếng Việt nếu cần) bằng giọng của máy, theo đúng giây của video.
class YtDub extends ChangeNotifier {
  YtDub._();
  static final YtDub i = YtDub._();

  FlutterTts? _tts;
  Timer? _timer;
  InAppWebViewController? _c;
  List<_Seg> _segs = const [];
  int _last = -1;
  bool _polling = false;
  bool _speaking = false;
  bool on = false;
  bool busy = false;
  String videoId = '';

  /// Trả về lời báo lỗi, hoặc null nếu đã bật.
  Future<String?> start(InAppWebViewController c, String id) async {
    await stop();
    busy = true;
    notifyListeners();
    try {
      var tts = _tts;
      if (tts == null) {
        tts = FlutterTts();
        tts.setCompletionHandler(() => _speaking = false);
        tts.setCancelHandler(() => _speaking = false);
        tts.setErrorHandler((_) => _speaking = false);
        _tts = tts;
      }
      await tts.setLanguage('vi-VN');
      final ok = await tts.isLanguageAvailable('vi-VN');
      if (ok == false || ok == 0) {
        return 'Máy chưa có giọng đọc tiếng Việt. Cài "Dịch vụ giọng nói của Google" trong Cài đặt Android.';
      }
      await tts.setVolume(1.0);
      await tts.setPitch(1.0);
      final segs = await _captions(c);
      if (segs.isEmpty) return 'Video này không có phụ đề để lồng tiếng.';
      _segs = segs;
      videoId = id;
      _c = c;
      _last = -1;
      on = true;
      _timer = Timer.periodic(const Duration(milliseconds: 300), (_) => _tick());
      return null;
    } catch (e) {
      return 'Không lấy được phụ đề: $e';
    } finally {
      busy = false;
      notifyListeners();
    }
  }

  Future<void> stop() async {
    _timer?.cancel();
    _timer = null;
    final was = on;
    on = false;
    _segs = const [];
    _last = -1;
    videoId = '';
    _speaking = false;
    try {
      await _tts?.stop();
    } catch (_) {}
    if (was) {
      try {
        await _c?.evaluateJavascript(
            source: "document.querySelectorAll('video').forEach(function(v){v.volume=1;})");
      } catch (_) {}
    }
    notifyListeners();
  }

  // Chạy ngay trong trang YouTube (cùng phiên và cookie của trang): lấy phụ đề của video, tự dịch sang tiếng Việt
  // nếu cần. Thử lấy thẳng địa chỉ phụ đề; không được thì nhờ chính trình phát tải rồi chặn lấy kết quả.
  static const String _cuesJs = r'''
var player = document.getElementById('movie_player');
var resp = null;
try { resp = (player && player.getPlayerResponse && player.getPlayerResponse()) || window.ytInitialPlayerResponse; } catch (e) {}
if (!resp) return { ok: false, error: 'Trang chưa có dữ liệu video, chờ video tải xong rồi thử lại.' };
var vid = new URL(location.href).searchParams.get('v') || '';
if (resp.videoDetails && vid && resp.videoDetails.videoId !== vid) return { ok: false, error: 'Trang chưa chuyển xong sang video này.' };
if (resp.videoDetails && resp.videoDetails.isLiveContent) return { ok: false, error: 'Không lồng tiếng được video phát trực tiếp.' };
var tracks = (resp.captions && resp.captions.playerCaptionsTracklistRenderer && resp.captions.playerCaptionsTracklistRenderer.captionTracks) || [];
if (!tracks.length) return { ok: false, error: 'Video này không có phụ đề.' };
function base(c) { return String(c.languageCode || '').split('-')[0].toLowerCase(); }
var same = tracks.filter(function (c) { return base(c) === lang; });
var pick = same.find(function (c) { return c.kind !== 'asr'; }) || same[0];
var needTrans = false;
if (!pick) {
  pick = tracks.find(function (c) { return base(c) === 'en' && c.isTranslatable; }) || tracks.find(function (c) { return c.isTranslatable; });
  needTrans = true;
}
if (!pick) return { ok: false, error: 'Phụ đề của video này không dịch được sang tiếng Việt.' };
function parse(text) {
  var a = JSON.parse(text);
  if (!a || !Array.isArray(a.events)) throw new Error('captions');
  var raw = [];
  a.events.forEach(function (e, i) {
    if (!e || !Array.isArray(e.segs)) return;
    var t = e.segs.map(function (s) { return (s && typeof s.utf8 === 'string') ? s.utf8 : ''; }).join('').replace(/\s+/g, ' ').trim();
    if (!t) return;
    var st = (e.tStartMs || 0) / 1000, du = (e.dDurationMs || 0) / 1000;
    if (du <= 0) du = 2;
    raw.push({ start: st, end: st + du, text: t, order: i });
  });
  raw.sort(function (x, y) { return x.start - y.start || x.order - y.order; });
  var cues = [];
  raw.forEach(function (c) {
    var l = cues[cues.length - 1];
    if (l && c.start <= l.end && (l.text === c.text || c.text.indexOf(l.text + ' ') === 0)) { l.text = c.text; l.end = Math.max(l.end, c.end); return; }
    if (l && c.start < l.end) l.end = c.start;
    if (l && l.end <= l.start) cues.pop();
    cues.push({ start: c.start, end: c.end, text: c.text });
  });
  var out = [];
  cues.forEach(function (c) {
    var l = out[out.length - 1];
    if (l && c.start >= l.end && c.start - l.end <= 0.25 && !/[.!?\u2026\u3002\uff01\uff1f][)"'\u2019\u201d\u00bb]*$/.test(l.text) && l.text.length + 1 + c.text.length <= 180 && c.end - l.start <= 8) {
      l.text += ' ' + c.text; l.end = c.end;
    } else out.push({ start: c.start, end: c.end, text: c.text });
  });
  return out;
}
async function direct() {
  var u = new URL(pick.baseUrl, location.href);
  if (u.protocol !== 'https:' || u.pathname !== '/api/timedtext') throw new Error('Địa chỉ phụ đề lạ.');
  u.searchParams.set('fmt', 'json3');
  if (needTrans) u.searchParams.set('tlang', lang); else u.searchParams.delete('tlang');
  var r = await fetch(u.href, { credentials: 'same-origin', cache: 'no-store' });
  if (!r.ok) throw new Error('http ' + r.status);
  var t = await r.text();
  if (!t.trim()) throw new Error('empty');
  return parse(t);
}
function viaPlayer() {
  return new Promise(function (resolve, reject) {
    if (!player || !player.setOption || !player.loadModule) { reject(new Error('Trình phát không cho lấy phụ đề.')); return; }
    var P = XMLHttpRequest.prototype, o = P.open, s = P.send, done = false, timer = null, wasOn = false;
    try { wasOn = !!(player.isSubtitlesOn && player.isSubtitlesOn()); } catch (e) {}
    function finish(err, val) {
      if (done) return;
      done = true;
      P.open = o; P.send = s;
      clearTimeout(timer);
      try { if (!wasOn && player.isSubtitlesOn && player.isSubtitlesOn() && player.toggleSubtitles) player.toggleSubtitles(); } catch (e) {}
      if (err) reject(err); else resolve(val);
    }
    P.open = function (m, u) { this.__ytu = typeof u === 'string' ? u : ''; return o.apply(this, arguments); };
    P.send = function () {
      var x = this;
      if (/\/api\/timedtext/.test(x.__ytu || '')) {
        x.addEventListener('load', function () {
          try { var c = parse(x.responseText); if (c.length) finish(null, c); } catch (e) {}
        });
      }
      return s.apply(this, arguments);
    };
    timer = setTimeout(function () { finish(new Error('Hết giờ chờ phụ đề.')); }, 9000);
    try {
      player.loadModule('captions');
      var track = { languageCode: pick.languageCode };
      if (pick.kind) track.kind = pick.kind;
      if (pick.vssId) track.vss_id = pick.vssId;
      if (needTrans) track.translationLanguage = { languageCode: lang };
      player.setOption('captions', 'track', track);
      player.setOption('captions', 'reload', true);
    } catch (e) { finish(e); }
  });
}
var cues = null, why = '';
try { cues = await direct(); } catch (e) { why = String(e && e.message || e); }
if (!cues || !cues.length) {
  try { cues = await viaPlayer(); } catch (e) { why = String(e && e.message || e); }
}
if (!cues || !cues.length) return { ok: false, error: 'YouTube không đưa phụ đề (' + why + ').' };
return { ok: true, cues: cues, translated: needTrans };
''';

  Future<List<_Seg>> _captions(InAppWebViewController c) async {
    final r = await c
        .callAsyncJavaScript(functionBody: _cuesJs, arguments: {'lang': 'vi'})
        .timeout(const Duration(seconds: 25));
    if (r == null) throw 'Không chạy được lệnh trong trang.';
    if (r.error != null) throw '${r.error}';
    final v = r.value;
    if (v is! Map) throw 'YouTube trả lời lạ.';
    if (v['ok'] != true) throw '${v['error']}';
    final list = v['cues'];
    if (list is! List) return const [];
    final out = <_Seg>[];
    for (final e in list) {
      if (e is! Map) continue;
      final st = ((e['start'] as num?) ?? 0) * 1000;
      final en = ((e['end'] as num?) ?? 0) * 1000;
      final text = '${e['text'] ?? ''}'.trim();
      if (text.isEmpty) continue;
      out.add(_Seg(st.round(), en.round(), text));
    }
    out.sort((a, b) => a.ms.compareTo(b.ms));
    return out;
  }

  Future<void> _tick() async {
    final c = _c;
    final tts = _tts;
    if (!on || c == null || tts == null || _polling) return;
    _polling = true;
    try {
      final r = await c.evaluateJavascript(
          source:
              "(function(){var v=document.querySelector('video');if(!v)return 'n';if(document.querySelector('.ad-showing,.ad-interrupting'))return 'a0';if(!v.paused)v.volume=0.12;return (v.paused?'p':'y')+v.currentTime+'|'+v.playbackRate})()");
      final s = '$r'.replaceAll('"', '');
      if (s.length < 2) return;
      if (!s.startsWith('y')) {
        if (_speaking) {
          await tts.stop();
          _speaking = false;
        }
        return;
      }
      final parts = s.substring(1).split('|');
      final ms = ((double.tryParse(parts.first) ?? 0) * 1000).round();
      final pr = parts.length > 1 ? (double.tryParse(parts[1]) ?? 1.0) : 1.0;
      var lo = 0, hi = _segs.length - 1, idx = -1;
      while (lo <= hi) {
        final mid = (lo + hi) >> 1;
        if (_segs[mid].ms <= ms) {
          idx = mid;
          lo = mid + 1;
        } else {
          hi = mid - 1;
        }
      }
      if (idx == _last) return;
      _last = idx;
      final seg = idx >= 0 ? _segs[idx] : null;
      // Chỉ đọc khi vừa bước vào đoạn; tua vào giữa đoạn thì chờ đoạn kế tiếp.
      if (seg != null && ms - seg.ms < 1500) {
        final dur = (seg.endMs - seg.ms) / 1000.0 / (pr <= 0 ? 1.0 : pr);
        final need = seg.text.runes.length / (dur < 0.5 ? 0.5 : dur) / 13.0;
        final rate = (0.5 * need).clamp(0.45, 0.85).toDouble();
        await tts.setSpeechRate(rate);
        _speaking = true;
        await tts.speak(seg.text);
      } else if (_speaking) {
        await tts.stop();
        _speaking = false;
      }
    } catch (_) {
    } finally {
      _polling = false;
    }
  }
}
