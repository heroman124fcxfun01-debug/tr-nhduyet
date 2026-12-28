/// Gọi thẳng InnerTube của YouTube Music với khai báo WEB_REMIX (bản web của YouTube Music).
/// Đây không phải API chính thức: YouTube đổi cách trả dữ liệu thì phải sửa `ytm_parser.dart`.
library;

import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:isolate';

import 'ytm_models.dart';
import 'ytm_parser.dart';
import 'ytm_sign.dart';

/// Gửi một yêu cầu, trả về nguyên văn JSON. [path] là phần sau `/youtubei/v1/`, kèm tham số.
typedef YtmTransport = Future<String> Function(String path, Map<String, Object?> body);

/// Bộ lọc tìm kiếm của YouTube Music.
enum YtmFilter { songs, albums, artists, playlists }

// Tham số lọc do chính YouTube Music dùng. Playlist có hai loại: nổi bật và của cộng đồng.
const _songsParam = 'EgWKAQIIAWoMEA4QChADEAQQCRAF';
const _albumsParam = 'EgWKAQIYAWoMEA4QChADEAQQCRAF';
const _artistsParam = 'EgWKAQIgAWoMEA4QChADEAQQCRAF';
const _featuredParam = 'EgeKAQQoADgBagwQDhAKEAMQBBAJEAU%3D';
const _communityParam = 'EgeKAQQoAEABagwQDhAKEAMQBBAJEAU%3D';

const _userAgent = 'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 '
    '(KHTML, like Gecko) Chrome/131.0 Safari/537.36';

const _expired = 'Phiên đăng nhập YouTube Music đã hết hạn, hãy đăng nhập lại.';

final _visitorRe = RegExp(r'"visitorData"\s*:\s*"([^"]+)"');

class YtmClient {
  YtmClient({this.hl = 'vi', this.gl = 'VN', this.cookie, YtmTransport? transport}) : _transport = transport;

  final String hl;
  final String gl;

  /// Cookie phiên đăng nhập (kèm SAPISID). Null, hoặc trả về null, thì gọi như khách.
  final Future<String?> Function()? cookie;
  final YtmTransport? _transport;
  final _http = HttpClient()..connectionTimeout = const Duration(seconds: 10);

  /// YouTube cấp ở lần gọi đầu; gửi lại để các trang sau khớp với trang trước.
  String? _visitor;

  void close() => _http.close(force: true);

  // ---- Trang chủ ----

  Future<YtmHome> home() => _call('browse', const {'browseId': 'FEmusic_home'}, parseHomePage);

  Future<YtmHome> homeMore(YtmNext next) => _continue('browse', next, parseHomePage);

  // ---- Bài thịnh hành ----

  /// Bảng xếp hạng của YouTube Music (theo quốc gia [gl]): bài trong danh sách thịnh hành / hàng đầu.
  Future<List<SongItem>> trending() async {
    final charts = await _call(
        'browse',
        {
          'browseId': 'FEmusic_charts',
          'formData': {
            'selectedValues': [gl]
          }
        },
        parseHomePage);
    final lists = [for (final s in charts.sections) ...s.items.whereType<PlaylistItem>()];
    if (lists.isEmpty) return const [];
    final hot = RegExp('thịnh hành|trending', caseSensitive: false);
    final pick = lists.where((p) => hot.hasMatch(p.title)).firstOrNull ?? lists.first;
    return (await collection(pick.browseId)).songs.take(20).toList();
  }

  // ---- Tìm kiếm ----

  Future<YtmPage<SongItem>> searchSongs(String query) => _search(query, _songsParam);

  Future<YtmPage<AlbumItem>> searchAlbums(String query) => _search(query, _albumsParam);

  Future<YtmPage<ArtistItem>> searchArtists(String query) => _search(query, _artistsParam);

  /// Playlist nổi bật (do YouTube Music soạn) đứng trước, rồi tới playlist của cộng đồng.
  Future<YtmPage<PlaylistItem>> searchPlaylists(String query) async {
    final results = await Future.wait([
      _search<PlaylistItem>(query, _featuredParam),
      _search<PlaylistItem>(query, _communityParam),
    ]);
    final seen = <String>{};
    return YtmPage([
      for (final page in results)
        for (final p in page.items)
          if (seen.add(p.id)) p
    ], results[1].next);
  }

  Future<YtmPage<YtmItem>> search(String query, YtmFilter filter) => switch (filter) {
        YtmFilter.songs => searchSongs(query),
        YtmFilter.albums => searchAlbums(query),
        YtmFilter.artists => searchArtists(query),
        YtmFilter.playlists => searchPlaylists(query),
      };

  /// Tìm cả bốn loại cùng lúc. Một loại lỗi thì nhóm đó để trống; lỗi hết thì báo lỗi.
  Future<YtmSearch> searchAll(String query) async {
    Object? error;
    var failed = 0;
    Future<YtmPage<T>> safe<T extends YtmItem>(Future<YtmPage<T>> f) => f.catchError((Object e) {
          error ??= e;
          failed++;
          return YtmPage<T>(const []);
        });

    final songs = safe(searchSongs(query));
    final albums = safe(searchAlbums(query));
    final artists = safe(searchArtists(query));
    final playlists = safe(searchPlaylists(query));
    final result = YtmSearch(
      songs: await songs,
      albums: await albums,
      artists: await artists,
      playlists: await playlists,
    );
    if (failed == 4) throw error!;
    return result;
  }

  /// Trang tiếp của một kết quả tìm kiếm.
  Future<YtmPage<T>> searchMore<T extends YtmItem>(YtmNext next) async {
    final page = await _continue('search', next, parseSearchPage);
    return YtmPage<T>(page.items.whereType<T>().toList(), page.next);
  }

  Future<YtmPage<T>> _search<T extends YtmItem>(String query, String params) async {
    final page = await _call('search', {'query': query, 'params': params}, parseSearchPage);
    return YtmPage<T>(page.items.whereType<T>().toList(), page.next);
  }

  // ---- Trang album, playlist, nghệ sĩ, hàng đợi ----

  /// [browseId]: `MPREb_...` (album) hoặc `VL...` (playlist).
  Future<YtmCollection> collection(String browseId) =>
      _call('browse', {'browseId': browseId}, parseCollectionPage);

  Future<({List<SongItem> songs, YtmNext? next})> listMore(YtmNext next) =>
      _continue('browse', next, parseListMore);

  Future<YtmArtistPage> artist(String browseId) => _call('browse', {'browseId': browseId}, parseArtistPage);

  Future<({List<YtmItem> items, YtmNext? next})> more(YtmMore more) => _call(
      'browse',
      {'browseId': more.browseId, if (more.params != null) 'params': more.params},
      parseMorePage);

  Future<({List<YtmItem> items, YtmNext? next})> moreNext(YtmNext next) =>
      _continue('browse', next, parseMorePage);

  /// Hàng đợi tự động: quanh [videoId], hoặc theo [playlistId] (đài của nghệ sĩ, album...).
  Future<YtmQueue> queue({String? videoId, String? playlistId}) => _call(
      'next',
      {
        if (videoId != null) 'videoId': videoId,
        'playlistId': playlistId ?? 'RDAMVM$videoId',
        'isAudioOnly': true,
        'enablePersistentPlaylistPanel': true,
      },
      parseQueue);

  Future<YtmQueue> queueMore(String continuation, {required String videoId, String? playlistId}) => _continue(
      'next', YtmNext(continuation), parseQueue, {
        'videoId': videoId,
        'playlistId': playlistId ?? 'RDAMVM$videoId',
        'isAudioOnly': true,
        'enablePersistentPlaylistPanel': true,
      });

  /// Lời bài hát do YouTube Music hiện (không có mốc thời gian); null = bài này không có.
  Future<String?> lyrics(String videoId) async {
    final id = await _call('next', {'videoId': videoId, 'isAudioOnly': true}, parseLyricsId);
    if (id == null) return null;
    return _call('browse', {'browseId': id}, parseLyrics);
  }

  Future<List<String>> suggestions(String input) =>
      _call('music/get_search_suggestions', {'input': input}, parseSuggestions);

  // ---- Ghi vào thư viện (cần đăng nhập) ----

  /// Thích / bỏ thích một bài (hiện trong "Bài hát đã thích").
  Future<void> like(String videoId, bool on) => _write(on ? 'like/like' : 'like/removelike', {
        'target': {'videoId': videoId}
      });

  /// Lưu / bỏ lưu một album hoặc playlist trong thư viện.
  Future<void> savePlaylist(String playlistId, bool on) =>
      _write(on ? 'like/like' : 'like/removelike', {
        'target': {'playlistId': playlistId}
      });

  /// Thêm một bài vào playlist của mình.
  Future<void> addToPlaylist(String playlistId, String videoId) => _write('browse/edit_playlist', {
        'playlistId': playlistId,
        'actions': [
          {'action': 'ACTION_ADD_VIDEO', 'addedVideoId': videoId}
        ],
      });

  /// Tạo playlist riêng tư mới, kèm một bài.
  Future<void> createPlaylist(String title, String videoId) => _write('playlist/create', {
        'title': title,
        'privacyStatus': 'PRIVATE',
        'videoIds': [videoId],
      });

  Future<void> _write(String endpoint, Map<String, Object?> body) async {
    if (await cookie?.call() == null) throw const YtmException('Đăng nhập YouTube Music để làm việc này.');
    final failed = await _call(endpoint, body, _writeFailed);
    if (failed) throw const YtmException('YouTube Music không nhận thao tác này.');
  }

  static bool _writeFailed(Map<String, dynamic> j) {
    final status = j['status'];
    return j['error'] != null || (status is String && status != 'STATUS_SUCCEEDED');
  }

  // ---- Thư viện cá nhân (cần đăng nhập) ----

  /// Playlist trong thư viện: tự tạo và đã lưu.
  Future<YtmPage<PlaylistItem>> libraryPlaylists() => _library({'browseId': 'FEmusic_liked_playlists'});

  /// "Bài hát đã thích" (playlist LM, gồm cả video nhạc bạn đã bấm thích).
  Future<YtmPage<SongItem>> likedSongs() => _library({'browseId': 'VLLM'});

  /// Bài hát đã lưu vào thư viện (thẻ "Bài hát" của thư viện).
  Future<YtmPage<SongItem>> librarySongs() => _library({'browseId': 'FEmusic_liked_videos'});

  /// Album đã lưu.
  Future<YtmPage<AlbumItem>> libraryAlbums() => _library({'browseId': 'FEmusic_liked_albums'});

  /// Nghệ sĩ đã đăng ký.
  Future<YtmPage<ArtistItem>> libraryArtists() => _library({'browseId': 'FEmusic_library_corpus_artists'});

  /// Trang tiếp của một danh sách trong thư viện.
  Future<YtmPage<T>> libraryMore<T extends YtmItem>(YtmNext next) async {
    final page = await _continue('browse', next, parseLibraryPage);
    return _signedPage(page);
  }

  Future<YtmPage<T>> _library<T extends YtmItem>(Map<String, Object?> body) async =>
      _signedPage(await _call('browse', body, parseLibraryPage));

  /// YouTube trả lời như khách (phiên hết hạn) thì báo đăng nhập lại chứ không hiện thư viện trống.
  YtmPage<T> _signedPage<T extends YtmItem>(YtmLibraryData page) {
    if (page.signedIn == false) throw const YtmException(_expired);
    return YtmPage<T>(page.items.whereType<T>().toList(), page.next);
  }

  // ---- Gửi và đọc ----

  Future<R> _continue<R>(String endpoint, YtmNext next, R Function(Map<String, dynamic>) parse,
      [Map<String, Object?> body = const {}]) {
    // Mã đã được mã hoá sẵn cho đường dẫn, ghép thẳng để không bị mã hoá lần nữa.
    final t = next.token;
    return next.inQuery
        ? _call(endpoint, body, parse, '&ctoken=$t&continuation=$t&type=next')
        : _call(endpoint, {...body, 'continuation': t}, parse);
  }

  Future<R> _call<R>(String endpoint, Map<String, Object?> body,
      R Function(Map<String, dynamic>) parse,
      [String extra = '']) async {
    final full = <String, Object?>{
      'context': {
        'client': {
          'clientName': 'WEB_REMIX',
          'clientVersion': _clientVersion(),
          'hl': hl,
          'gl': gl,
          if (_visitor != null) 'visitorData': _visitor,
        },
        'user': const <String, Object?>{},
      },
      ...body,
    };
    final String text;
    try {
      text = await (_transport ?? _send)('$endpoint?prettyPrint=false$extra', full)
          .timeout(const Duration(seconds: 20));
    } on TimeoutException {
      throw const YtmException('Mạng quá chậm, thử lại nhé.');
    } on IOException {
      throw const YtmException('Không kết nối được YouTube Music.');
    }
    _visitor ??= _visitorRe.firstMatch(text)?.group(1);
    try {
      return await _parseInBackground(text, parse);
    } catch (_) {
      throw const YtmException('Không đọc được dữ liệu YouTube Music trả về.');
    }
  }

  Future<String> _send(String path, Map<String, Object?> body) async {
    final session = await cookie?.call();
    final request = await _http.postUrl(Uri.parse('$ytmOrigin/youtubei/v1/$path'));
    // Không đi theo chuyển hướng: cookie chỉ được gửi tới đúng music.youtube.com.
    request.followRedirects = false;
    request.headers
      ..contentType = ContentType.json
      ..set(HttpHeaders.userAgentHeader, _userAgent)
      ..set('Origin', ytmOrigin)
      ..set(HttpHeaders.refererHeader, '$ytmOrigin/');
    final visitor = _visitor;
    if (visitor != null) request.headers.set('X-Goog-Visitor-Id', visitor);
    final signed = session != null;
    if (signed) ytmAuthHeaders(session).forEach(request.headers.set);
    request.add(utf8.encode(jsonEncode(body)));
    final response = await request.close();
    final text = await response.transform(utf8.decoder).join();
    if (signed && (response.statusCode == 401 || response.statusCode == 403)) {
      throw const YtmException(_expired);
    }
    if (response.statusCode != 200) {
      throw YtmException('YouTube Music trả lỗi ${response.statusCode}.');
    }
    return text;
  }

  /// Bản WEB_REMIX đặt theo ngày như trang web đang dùng.
  static String _clientVersion() {
    final d = DateTime.now().toUtc();
    String two(int n) => n.toString().padLeft(2, '0');
    return '1.${d.year}${two(d.month)}${two(d.day)}.01.00';
  }
}

/// Giải mã và đọc ở luồng phụ (phản hồi vài trăm KB) để giao diện không khựng.
/// Hàm đứng riêng để luồng phụ chỉ nhận đúng chuỗi và hàm đọc.
Future<R> _parseInBackground<R>(String text, R Function(Map<String, dynamic>) parse) =>
    Isolate.run(() => parse(jsonDecode(text) as Map<String, dynamic>));
