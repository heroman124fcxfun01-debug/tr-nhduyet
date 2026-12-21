import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_inappwebview/flutter_inappwebview.dart';
import 'package:flutter_tts/flutter_tts.dart';
import 'package:http/http.dart' as http;
import 'package:youtube_explode_dart/youtube_explode_dart.dart' as yx;

import '../../../core/toast.dart';
import '../../web/web_tools.dart';

const String _ua =
    'Mozilla/5.0 (Linux; Android 14; Pixel 8) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/124.0.0.0 Mobile Safari/537.36';

List<yx.YoutubeApiClient> _clients() => [
      yx.YoutubeApiClient.androidVr,
      yx.YoutubeApiClient.ios,
      yx.YoutubeApiClient.tvSimplyEmbedded,
    ];

/// Tải video và lồng tiếng cho mục YouTube thường.
class YtTools {
  static String safeName(String t) {
    var s = t
        .replaceAll(RegExp(r'[\\/:*?"<>|\u0000-\u001f]'), ' ')
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim();
    if (s.length > 80) s = s.substring(0, 80).trim();
    return s.isEmpty ? 'video' : s;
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
  _Opt(this.label, this.info, this.ext, this.tag);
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
      final m = await _yt.videos.streams
          .getManifest(widget.id, ytClients: _clients())
          .timeout(const Duration(seconds: 30));
      final out = <_Opt>[];
      final mux = m.muxed.toList()
        ..sort((a, b) => b.size.totalBytes.compareTo(a.size.totalBytes));
      for (final s in mux) {
        out.add(_Opt('Video ${s.videoQualityLabel} (có tiếng)', s, s.container.name,
            ' ${s.videoQualityLabel}'));
      }
      var note = '';
      if (mux.isEmpty) {
        final vo = m.videoOnly.toList()
          ..sort((a, b) => b.size.totalBytes.compareTo(a.size.totalBytes));
        if (vo.isNotEmpty) {
          final s = vo.first;
          out.add(_Opt('Video ${s.videoQualityLabel} (KHÔNG có tiếng)', s,
              s.container.name, ' ${s.videoQualityLabel} khong tieng'));
        }
        note =
            'YouTube chỉ đưa bản có tiếng ở chất lượng thấp cho máy này, lần này không có. Bản video và tiếng đang tách rời, app chưa có công cụ ghép.';
      }
      final au = m.audioOnly.toList()
        ..sort((a, b) => b.size.totalBytes.compareTo(a.size.totalBytes));
      if (au.isNotEmpty) {
        final s = au.first;
        final ext = s.container.name == 'mp4' ? 'm4a' : s.container.name;
        out.add(_Opt('Chỉ âm thanh ($ext)', s, ext, ' am thanh'));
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

  void _go(_Opt o) {
    final yt = yx.YoutubeExplode();
    final info = o.info;
    final name = '${YtTools.safeName(widget.title)}${o.tag}.${o.ext}';
    DownloadCenter.instance.startStream(
      name,
      () async* {
        try {
          yield* yt.videos.streams.get(info);
        } finally {
          yt.close();
        }
      },
      total: o.bytes,
    );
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
                leading: Icon(o.label.startsWith('Chỉ âm')
                    ? Icons.music_note_rounded
                    : Icons.movie_outlined),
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
                  const Icon(Icons.download_rounded),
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
      final segs = await _captions(id);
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

  Future<List<_Seg>> _captions(String id) async {
    final yt = yx.YoutubeExplode();
    try {
      final m = await yt.videos.closedCaptions.getManifest(id, autoGenerated: true);
      final tracks = m.tracks.toList();
      if (tracks.isEmpty) return const [];
      bool isVi(yx.ClosedCaptionTrackInfo t) =>
          t.language.code.toLowerCase().startsWith('vi');
      final vi = tracks.where(isVi).toList();
      final manual = tracks.where((t) => !t.isAutoGenerated).toList();
      final track = vi.isNotEmpty ? vi.first : (manual.isNotEmpty ? manual.first : tracks.first);
      final q = Map<String, String>.from(track.url.queryParameters);
      q['fmt'] = 'json3';
      if (!isVi(track)) q['tlang'] = 'vi';
      final res = await http
          .get(track.url.replace(queryParameters: q),
              headers: {'User-Agent': _ua, 'Accept-Language': 'vi'})
          .timeout(const Duration(seconds: 20));
      if (res.statusCode != 200 || res.bodyBytes.isEmpty) {
        throw 'YouTube không trả phụ đề (mã ${res.statusCode})';
      }
      final j = jsonDecode(utf8.decode(res.bodyBytes));
      final ev = (j is Map ? j['events'] : null);
      if (ev is! List) return const [];
      final out = <_Seg>[];
      final tag = RegExp(r'^[\[\(].*[\]\)]$');
      for (final e in ev) {
        if (e is! Map) continue;
        final segs = e['segs'];
        if (segs is! List) continue;
        final text = segs
            .map((s) => s is Map ? '${s['utf8'] ?? ''}' : '')
            .join()
            .replaceAll('\n', ' ')
            .replaceAll(RegExp(r'\s+'), ' ')
            .trim();
        if (text.isEmpty || tag.hasMatch(text)) continue;
        final st = (e['tStartMs'] as num?)?.toInt() ?? 0;
        final du = (e['dDurationMs'] as num?)?.toInt() ?? 2000;
        out.add(_Seg(st, st + du, text));
      }
      out.sort((a, b) => a.ms.compareTo(b.ms));
      return out;
    } finally {
      yt.close();
    }
  }

  Future<void> _tick() async {
    final c = _c;
    final tts = _tts;
    if (!on || c == null || tts == null || _polling) return;
    _polling = true;
    try {
      final r = await c.evaluateJavascript(
          source:
              "(function(){var v=document.querySelector('video');if(!v)return 'n';if(document.querySelector('.ad-showing,.ad-interrupting'))return 'a0';if(!v.paused)v.volume=0.12;return (v.paused?'p':'y')+v.currentTime})()");
      final s = '$r'.replaceAll('"', '');
      if (s.length < 2) return;
      if (!s.startsWith('y')) {
        if (_speaking) {
          await tts.stop();
          _speaking = false;
        }
        return;
      }
      final ms = ((double.tryParse(s.substring(1)) ?? 0) * 1000).round();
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
        final dur = (seg.endMs - seg.ms) / 1000.0;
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
