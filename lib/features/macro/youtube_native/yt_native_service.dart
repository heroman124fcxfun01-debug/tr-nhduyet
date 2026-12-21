import 'dart:isolate';

import 'package:youtube_explode_dart/youtube_explode_dart.dart';

/// Một kết quả tìm kiếm (video).
class YtResult {
  const YtResult({
    required this.id,
    required this.title,
    required this.author,
    required this.duration,
    required this.live,
  });

  final String id;
  final String title;
  final String author;
  final Duration? duration;
  final bool live;

  String get thumb => 'https://i.ytimg.com/vi/$id/mqdefault.jpg';
}

/// Một nguồn phát video đã lấy được (link trực tiếp tới luồng).
class YtSource {
  const YtSource({
    required this.label,
    required this.url,
    required this.hls,
    required this.headers,
  });

  /// Nhãn hiển thị.
  final String label;
  final Uri url;

  /// true: luồng HLS (hình + tiếng ghép sẵn, nhiều chất lượng). false: file mp4 ghép sẵn (tối đa ~360p).
  final bool hls;

  /// Header gửi kèm khi phát (User-Agent của kiểu ứng dụng đã lấy luồng, nếu có).
  final Map<String, String> headers;
}

/// Kết quả hỏi YouTube bằng một kiểu "giả làm ứng dụng".
class YtManifest {
  const YtManifest({required this.client, required this.sources, required this.summary});
  final String client;
  final List<YtSource> sources;

  /// Mô tả ngắn để chẩn đoán (có bao nhiêu luồng mỗi loại).
  final String summary;
}

// ---- Phần chạy trong luồng nền (isolate) để giao diện không bị đứng khi YouTube trả dữ liệu lớn ----

const List<String> _clientNames = [
  'androidVr',
  'ios',
  'tvSimplyEmbedded',
  'mediaConnect',
  'mweb',
  'androidSdkless',
];

YoutubeApiClient _clientAt(int i) {
  switch (i) {
    case 0:
      return YoutubeApiClient.androidVr;
    case 1:
      return YoutubeApiClient.ios;
    case 2:
      return YoutubeApiClient.tvSimplyEmbedded;
    case 3:
      return YoutubeApiClient.mediaConnect;
    case 4:
      return YoutubeApiClient.mweb;
    default:
      return YoutubeApiClient.androidSdkless;
  }
}

// User-Agent dự phòng nếu không đọc được từ thư viện.
const Map<String, String> _fallbackUa = {
  'androidVr':
      'com.google.android.apps.youtube.vr.oculus/1.65.10 (Linux; U; Android 12L; eureka-user Build/SQ3A.220605.009.A1) gzip',
  'ios': 'com.google.ios.youtube/20.10.4 (iPhone16,2; U; CPU iOS 18_3_2 like Mac OS X;)',
};

String? _userAgentOf(YoutubeApiClient c, String name) {
  try {
    final dynamic d = c;
    final h = d.headers;
    if (h is Map) {
      for (final e in h.entries) {
        if ('${e.key}'.toLowerCase() == 'user-agent') return '${e.value}';
      }
    }
  } catch (_) {}
  try {
    final dynamic d = c;
    final ua = d.payload['context']['client']['userAgent'];
    if (ua is String && ua.isNotEmpty) return ua;
  } catch (_) {}
  return _fallbackUa[name];
}

Future<List<Map<String, Object?>>> _searchIso(String query) async {
  final yt = YoutubeExplode();
  try {
    final list = await yt.search.search(query);
    return [
      for (final v in list)
        {
          'id': v.id.value,
          'title': v.title,
          'author': v.author,
          'sec': v.duration?.inSeconds,
          'live': v.isLive,
        },
    ];
  } finally {
    yt.close();
  }
}

Future<List<String>> _suggestIso(String query) async {
  final yt = YoutubeExplode();
  try {
    return await yt.search.getQuerySuggestions(query);
  } finally {
    yt.close();
  }
}

Future<Map<String, Object?>> _manifestIso(String id, int idx) async {
  final name = _clientNames[idx];
  final client = _clientAt(idx);
  final yt = YoutubeExplode();
  try {
    final m = await yt.videos.streams.getManifest(id, ytClients: [client]);
    final out = <Map<String, Object?>>[];

    if (m.muxed.isNotEmpty) {
      var best = m.muxed.first;
      for (final s in m.muxed) {
        if (s.bitrate.bitsPerSecond > best.bitrate.bitsPerSecond) best = s;
      }
      out.add({
        'label': 'Mượt ${best.videoResolution.height}p',
        'url': best.url.toString(),
        'hls': false,
      });
    }
    // HLS đọc kiểu động: nếu kiểu dữ liệu của thư viện khác dự kiến thì chỉ bỏ nguồn này.
    var hlsCount = 0;
    try {
      dynamic bestHls;
      var bestBps = -1;
      for (final dynamic s in m.hls) {
        hlsCount++;
        final int bps = (s.bitrate.bitsPerSecond as num).toInt();
        if (bps > bestBps) {
          bestBps = bps;
          bestHls = s;
        }
      }
      if (bestHls != null) {
        out.add({'label': 'Nét (HLS)', 'url': '${bestHls.url}', 'hls': true});
      }
    } catch (_) {}

    return {
      'client': name,
      'ua': _userAgentOf(client, name),
      'sources': out,
      'summary':
          '$name: ${m.muxed.length} mp4 ghép sẵn, $hlsCount HLS, ${m.videoOnly.length} chỉ hình, ${m.audioOnly.length} chỉ tiếng',
    };
  } finally {
    yt.close();
  }
}

/// Lấy dữ liệu YouTube không qua WebView: tìm kiếm, gợi ý, luồng phát.
/// Dùng gói youtube_explode_dart (thuần Dart, không cần khóa API). Mọi việc nặng chạy trong luồng nền.
/// YouTube đổi là có thể hỏng, khi đó cần nâng phiên bản gói hoặc đổi kiểu lấy luồng.
class YtNativeService {
  YtNativeService._();
  static final YtNativeService i = YtNativeService._();

  static int get clientCount => _clientNames.length;
  static String clientName(int i) => _clientNames[i];

  Future<List<YtResult>> search(String query) async {
    final raw = await Isolate.run(() => _searchIso(query));
    return [
      for (final m in raw)
        YtResult(
          id: m['id'] as String,
          title: m['title'] as String,
          author: m['author'] as String,
          duration: m['sec'] == null ? null : Duration(seconds: m['sec'] as int),
          live: m['live'] as bool,
        ),
    ];
  }

  Future<List<String>> suggestions(String query) async {
    try {
      return await Isolate.run(() => _suggestIso(query));
    } catch (_) {
      return const [];
    }
  }

  /// Hỏi YouTube bằng kiểu thứ [idx]. Lỗi thì ném ra để người gọi ghi lại rồi thử kiểu kế.
  Future<YtManifest> manifest(String id, int idx) async {
    final raw = await Isolate.run(() => _manifestIso(id, idx))
        .timeout(const Duration(seconds: 25));
    final ua = raw['ua'] as String?;
    final headers = <String, String>{if (ua != null) 'User-Agent': ua};
    final list = <YtSource>[
      for (final s in (raw['sources'] as List))
        YtSource(
          label: (s as Map)['label'] as String,
          url: Uri.parse(s['url'] as String),
          hls: s['hls'] as bool,
          headers: headers,
        ),
    ];
    return YtManifest(
      client: raw['client'] as String,
      sources: list,
      summary: raw['summary'] as String,
    );
  }
}
