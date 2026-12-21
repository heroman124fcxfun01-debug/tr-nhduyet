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
  const YtSource({required this.label, required this.url, required this.hls});

  /// Nhãn hiển thị cho nút chọn chất lượng.
  final String label;
  final Uri url;

  /// true: luồng HLS (hình + tiếng ghép sẵn, nhiều chất lượng). false: file mp4 ghép sẵn (tối đa ~360p).
  final bool hls;
}

/// Lấy dữ liệu YouTube không qua WebView: tìm kiếm, gợi ý, luồng phát.
/// Dùng gói youtube_explode_dart (thuần Dart, không cần khóa API). YouTube đổi là có thể hỏng,
/// khi đó chỉ cần nâng phiên bản gói.
class YtNativeService {
  YtNativeService._();
  static final YtNativeService i = YtNativeService._();

  YoutubeExplode? _yt;
  YoutubeExplode get _client => _yt ??= YoutubeExplode();

  /// Thứ tự thử các "giả làm ứng dụng" khác nhau. Mỗi cái được YouTube trả luồng khác nhau,
  /// cái này lỗi thì thử cái sau. null = mặc định của thư viện.
  List<List<YoutubeApiClient>?> _clients() => [
        null,
        [YoutubeApiClient.androidVr],
        [YoutubeApiClient.ios],
        [YoutubeApiClient.mediaConnect],
        [YoutubeApiClient.mweb],
      ];

  Future<List<YtResult>> search(String query) async {
    final list = await _client.search.search(query);
    return [
      for (final v in list)
        YtResult(
          id: v.id.value,
          title: v.title,
          author: v.author,
          duration: v.duration,
          live: v.isLive,
        ),
    ];
  }

  Future<List<String>> suggestions(String query) async {
    try {
      return await _client.search.getQuerySuggestions(query);
    } catch (_) {
      return const [];
    }
  }

  /// Lần lượt trả các nguồn phát khả dụng. Người gọi thử phát nguồn đầu, lỗi thì lấy nguồn kế.
  /// Mỗi lần lấy là một lần hỏi YouTube nên chỉ lấy khi cần.
  Stream<List<YtSource>> sources(String id) async* {
    for (final c in _clients()) {
      try {
        final m = c == null
            ? await _client.videos.streams.getManifest(id)
            : await _client.videos.streams.getManifest(id, ytClients: c);
        final out = <YtSource>[];

        if (m.muxed.isNotEmpty) {
          var best = m.muxed.first;
          for (final s in m.muxed) {
            if (s.bitrate.bitsPerSecond > best.bitrate.bitsPerSecond) best = s;
          }
          out.add(YtSource(
            label: 'Mượt ${best.videoResolution.height}p',
            url: best.url,
            hls: false,
          ));
        }
        // HLS đọc kiểu động: nếu kiểu dữ liệu của thư viện khác dự kiến thì chỉ bỏ nguồn này, không hỏng cả lượt.
        try {
          dynamic bestHls;
          var bestBps = -1;
          for (final dynamic s in m.hls) {
            final int bps = (s.bitrate.bitsPerSecond as num).toInt();
            if (bps > bestBps) {
              bestBps = bps;
              bestHls = s;
            }
          }
          if (bestHls != null) {
            out.add(YtSource(label: 'Nét (HLS)', url: bestHls.url as Uri, hls: true));
          }
        } catch (_) {}
        if (out.isNotEmpty) yield out;
      } catch (_) {
        // thử kiểu kế tiếp
      }
    }
  }

  void dispose() {
    _yt?.close();
    _yt = null;
  }
}
