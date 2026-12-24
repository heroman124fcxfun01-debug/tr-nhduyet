import 'dart:convert';

import 'package:http/http.dart' as http;

/// Một mức chất lượng hình + tiếng (đã ghép sẵn) trong danh sách HLS của YouTube.
class HlsVar {
  HlsVar(this.height, this.bw, this.fps, this.codecs, this.uri, this.infLine, this.audioGroup);
  final int height;
  final int bw;
  final double fps;
  final String codecs;
  final Uri uri;
  final String infLine;
  final String audioGroup;

  String get label => '${height}p${fps > 40 ? fps.round() : ''}';
}

class VisionInfo {
  VisionInfo(this.master, this.vars, this.mediaLines, this.audio);
  final Uri master;
  final List<HlsVar> vars;
  final List<String> mediaLines;

  /// Danh sách phát chỉ có tiếng (nhẹ nhất), null nếu YouTube không đưa.
  final Uri? audio;

  /// Danh sách "master" chỉ chứa một mức chất lượng [v] (kèm các dòng tiếng nếu có), link đều là link đầy đủ.
  String masterFor(HlsVar v) {
    final b = StringBuffer('#EXTM3U\n#EXT-X-INDEPENDENT-SEGMENTS\n');
    for (final m in mediaLines) {
      b.writeln(m);
    }
    b.writeln(v.infLine);
    b.writeln(v.uri.toString());
    return b.toString();
  }
}

/// Lấy luồng YouTube bằng "máy khách visionOS" (cách yt-dlp dùng khi không có trình chạy JavaScript):
/// không cần mã PO Token, không cần giải mã chữ ký, trả về danh sách HLS. Gọi thẳng API nội bộ của YouTube,
/// tránh bước kiểm tra HEAD không đăng nhập của thư viện (bước đó bị 403).
class VisionYt {
  static const String ua =
      'Mozilla/5.0 (Macintosh; Intel Mac OS X 15_7_3) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/26.0 Safari/605.1.15';

  static String? _vd;

  /// Mã khách (visitorData): YouTube đòi mã này, thiếu là báo "Sign in to confirm you're not a bot".
  /// Lấy từ trang xem video, giữ lại dùng cho các video sau.
  static Future<String> _visitor(String id, {bool fresh = false}) async {
    if (!fresh && _vd != null) return _vd!;
    for (final url in ['https://www.youtube.com/watch?v=$id', 'https://www.youtube.com/']) {
      try {
        final r = await http.get(Uri.parse(url), headers: {
          'User-Agent': ua,
          'Accept-Language': 'en-US,en;q=0.9',
          'Cookie': 'CONSENT=YES+1; SOCS=CAI',
        }).timeout(const Duration(seconds: 15));
        final t = utf8.decode(r.bodyBytes, allowMalformed: true);
        final m = RegExp(r'"visitorData":"([^"]+)"').firstMatch(t) ??
            RegExp(r'"VISITOR_DATA":"([^"]+)"').firstMatch(t);
        if (m != null) {
          _vd = m.group(1)!;
          return _vd!;
        }
      } catch (_) {}
    }
    throw 'không lấy được mã khách (visitorData) từ YouTube';
  }

  static Future<Map<String, dynamic>> _player(String id, String vd) async {
    final body = jsonEncode({
      'context': {
        'client': {
          'clientName': 'VISIONOS',
          'clientVersion': '1.02',
          'deviceMake': 'Apple',
          'deviceModel': 'RealityDevice17,1',
          'osName': 'visionOS',
          'osVersion': '26.5.23O471',
          'userAgent': ua,
          'hl': 'en',
          'gl': 'US',
          'visitorData': vd,
        },
      },
      'videoId': id,
      'contentCheckOk': true,
      'racyCheckOk': true,
      'playbackContext': {
        'contentPlaybackContext': {'html5Preference': 'HTML5_PREF_WANTS'},
      },
    });
    final r = await http
        .post(
          Uri.parse('https://www.youtube.com/youtubei/v1/player?prettyPrint=false'),
          headers: {
            'Content-Type': 'application/json',
            'User-Agent': ua,
            'X-YouTube-Client-Name': '101',
            'X-YouTube-Client-Version': '1.02',
            'X-Goog-Visitor-Id': vd,
            'Origin': 'https://www.youtube.com',
            'Accept-Language': 'en-US,en;q=0.9',
          },
          body: body,
        )
        .timeout(const Duration(seconds: 20));
    if (r.statusCode != 200) throw 'visionOS: YouTube trả HTTP ${r.statusCode}';
    return jsonDecode(utf8.decode(r.bodyBytes)) as Map<String, dynamic>;
  }

  static Future<VisionInfo> get(String id) async {
    var vd = await _visitor(id);
    var j = await _player(id, vd);
    var ps = j['playabilityStatus'] as Map? ?? {};
    if (ps['status'] == 'LOGIN_REQUIRED') {
      // Mã khách cũ có thể đã hết hạn: lấy mã mới rồi thử lại một lần.
      vd = await _visitor(id, fresh: true);
      j = await _player(id, vd);
      ps = j['playabilityStatus'] as Map? ?? {};
    }
    if (ps['status'] != 'OK') {
      final why = '${ps['reason'] ?? ''}';
      throw 'visionOS: ${ps['status']} $why${ps['status'] == 'LOGIN_REQUIRED' ? ' (YouTube đang chặn địa chỉ mạng này, thử tắt VPN/đổi mạng)' : ''}'.trim();
    }
    final sd = j['streamingData'] as Map? ?? {};
    final hls = sd['hlsManifestUrl'];
    if (hls is! String || hls.isEmpty) throw 'visionOS: không có danh sách HLS';
    final master = Uri.parse(hls);
    final m = await http
        .get(master, headers: {'User-Agent': ua, 'Origin': 'https://www.youtube.com'})
        .timeout(const Duration(seconds: 20));
    if (m.statusCode != 200) throw 'visionOS: danh sách HLS trả HTTP ${m.statusCode}';
    return parse(master, utf8.decode(m.bodyBytes));
  }

  static String _attr(String line, String key) {
    final m = RegExp('(?:^|[:,])$key=("([^"]*)"|[^,]*)').firstMatch(line);
    if (m == null) return '';
    return m.group(2) ?? m.group(1) ?? '';
  }

  static VisionInfo parse(Uri base, String text) {
    final lines = const LineSplitter().convert(text);
    final vars = <HlsVar>[];
    final media = <String>[];
    final audioOnly = <(int, Uri)>[];
    for (var i = 0; i < lines.length; i++) {
      final l = lines[i].trim();
      if (l.startsWith('#EXT-X-MEDIA:')) {
        final isAudio = _attr(l, 'TYPE') == 'AUDIO';
        final uri = _attr(l, 'URI');
        var fixed = l;
        if (uri.isNotEmpty) {
          final abs = base.resolve(uri).toString();
          fixed = l.replaceFirst('URI="$uri"', 'URI="$abs"');
          if (isAudio) audioOnly.add((int.tryParse(_attr(l, 'BANDWIDTH')) ?? 0, base.resolve(uri)));
        }
        media.add(fixed);
      } else if (l.startsWith('#EXT-X-STREAM-INF:') && i + 1 < lines.length) {
        final u = lines[i + 1].trim();
        if (u.isEmpty || u.startsWith('#')) continue;
        final abs = base.resolve(u);
        final bw = int.tryParse(_attr(l, 'BANDWIDTH')) ?? 0;
        final res = _attr(l, 'RESOLUTION');
        final codecs = _attr(l, 'CODECS');
        if (res.isEmpty) {
          audioOnly.add((bw, abs));
        } else {
          final h = int.tryParse(res.split('x').last) ?? 0;
          if (h > 0) {
            vars.add(HlsVar(h, bw, double.tryParse(_attr(l, 'FRAME-RATE')) ?? 30, codecs, abs, l,
                _attr(l, 'AUDIO')));
          }
        }
      }
    }
    // Mỗi độ cao một mục: ưu tiên avc1 (giải mã bằng phần cứng, máy nào cũng chạy), rồi bitrate cao.
    final best = <int, HlsVar>{};
    for (final v in vars) {
      final cur = best[v.height];
      final vAvc = v.codecs.contains('avc1');
      final cAvc = cur?.codecs.contains('avc1') ?? false;
      if (cur == null || (vAvc && !cAvc) || (vAvc == cAvc && v.bw > cur.bw)) best[v.height] = v;
    }
    final list = best.values.toList()..sort((a, b) => b.height.compareTo(a.height));
    Uri? audio;
    if (audioOnly.isNotEmpty) {
      audioOnly.sort((a, b) => a.$1.compareTo(b.$1));
      final ok = audioOnly.where((a) => a.$1 >= 40000).toList();
      audio = (ok.isNotEmpty ? ok.first : audioOnly.first).$2;
    }
    return VisionInfo(base, list, media, audio);
  }
}
