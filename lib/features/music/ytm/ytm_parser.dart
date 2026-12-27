/// Đọc phản hồi InnerTube (WEB_REMIX) của YouTube Music thành các mục trong `ytm_models.dart`.
///
/// Bỏ qua những gì không phải nhạc: video thường, podcast, sách nói. Không dựa vào chữ hiển thị
/// (đổi theo ngôn ngữ) mà dựa vào loại trang và loại video YouTube Music khai kèm.
library;

import 'ytm_models.dart';

typedef _Json = Map<String, dynamic>;

/// Một đoạn chữ, kèm loại trang và mã trang nếu bấm được.
typedef _Run = ({String text, String? pageType, String? id});

const _artistPages = {
  'MUSIC_PAGE_TYPE_ARTIST',
  'MUSIC_PAGE_TYPE_USER_CHANNEL',
  'MUSIC_PAGE_TYPE_LIBRARY_ARTIST'
};
const _albumPage = 'MUSIC_PAGE_TYPE_ALBUM';
const _playlistPage = 'MUSIC_PAGE_TYPE_PLAYLIST';
const _songType = 'MUSIC_VIDEO_TYPE_ATV'; // bản âm thanh chính thức

// ---- Đi trong cây JSON ----

_Json _map(Object? o) => o is _Json ? o : const {};
List<dynamic> _list(Object? o) => o is List ? o : const [];
String? _str(Object? o) => o is String ? o : null;

Object? _at(Object? o, List<Object> path) {
  for (final key in path) {
    if (key is int) {
      final l = _list(o);
      if (key >= l.length) return null;
      o = l[key];
    } else {
      o = _map(o)[key];
    }
  }
  return o;
}

({String id, String? pageType})? _browse(Object? endpoint) {
  final b = _map(_map(endpoint)['browseEndpoint']);
  final id = _str(b['browseId']);
  if (id == null) return null;
  final type = _str(_at(b, [
    'browseEndpointContextSupportedConfigs',
    'browseEndpointContextMusicConfig',
    'pageType'
  ]));
  return (id: id, pageType: type);
}

List<_Run> _runs(Object? text) => [
      for (final r in _list(_map(text)['runs']))
        (
          text: _str(_map(r)['text']) ?? '',
          pageType: _browse(_map(r)['navigationEndpoint'])?.pageType,
          id: _browse(_map(r)['navigationEndpoint'])?.id,
        )
    ];

String _join(List<_Run> runs) => runs.map((r) => r.text).join().trim();

/// Ảnh lớn nhất; ảnh vuông của Google thì xin bản 544 điểm.
String _thumb(Object? renderer) {
  final list = _list(_at(renderer, ['thumbnail', 'thumbnails']));
  if (list.isEmpty) return '';
  final url = _str(_map(list.last)['url']) ?? '';
  if (!url.contains('googleusercontent.com') && !url.contains('ggpht.com')) return url;
  return url
      .replaceFirst(RegExp(r'=w\d+-h\d+'), '=w544-h544')
      .replaceFirst(RegExp(r'=s\d+'), '=s544');
}

bool _explicit(Object? badges) => _list(badges).any((b) =>
    _at(b, ['musicInlineBadgeRenderer', 'icon', 'iconType']) == 'MUSIC_EXPLICIT_BADGE');

/// Nút phát trên ảnh.
_Json _playEndpoint(Object? overlay) => _map(_at(overlay, [
      'musicItemThumbnailOverlayRenderer',
      'content',
      'musicPlayButtonRenderer',
      'playNavigationEndpoint'
    ]));

String? _videoType(_Json watch) => _str(_at(watch, [
      'watchEndpointMusicSupportedConfigs',
      'watchEndpointMusicConfig',
      'musicVideoType'
    ]));

/// Nút phát mở hộp mời mua Premium thay vì phát.
bool _premiumOnly(_Json play) =>
    _str(_at(play, ['showDialogCommand', 'panelLoadingStrategy', 'requestTemplate', 'panelId'])) ==
    'PApremium_upsell';

String? _playlistOf(_Json play) => _str(_at(play, ['watchPlaylistEndpoint', 'playlistId']) ??
    _at(play, ['watchEndpoint', 'playlistId']));

/// Album đôi khi về không kèm nút phát; mã vẫn nằm ở lệnh "Trộn bài" trong menu của mục đó.
/// Mã album bắt đầu bằng "OLAK" (khác "RDAMPL..." là đài phát ngẫu nhiên).
String? _albumListInMenu(Object? menu) {
  for (final item in _list(_at(menu, ['menuRenderer', 'items']))) {
    final id = _str(_at(item,
        ['menuNavigationItemRenderer', 'navigationEndpoint', 'watchPlaylistEndpoint', 'playlistId']));
    if (id != null && id.startsWith('OLAK')) return id;
  }
  return null;
}

// ---- Dòng phụ: "Nghệ sĩ • Album • 3:45" ----

class _Info {
  final artists = <YtmRef>[];
  YtmRef? album;
  Duration? duration;
  int? year;

  /// Những nhóm chữ còn lại (loại đĩa, lượt nghe...).
  final rest = <List<_Run>>[];
}

final _durationRe = RegExp(r'^\d{1,2}(:\d{2}){1,2}$');

/// "3:45" hoặc "1:01:49"; chữ khác thì null.
Duration? _duration(String text) => _durationRe.hasMatch(text)
    ? Duration(seconds: text.split(':').map(int.parse).fold(0, (sum, p) => sum * 60 + p))
    : null;
final _yearRe = RegExp(r'^(19|20)\d\d$');
final _countRe = RegExp(
    r'lượt|người|khán thính giả|bài hát|views|plays|subscribers|listeners|audience|songs|tracks',
    caseSensitive: false);
const _joiners = {',', '&', 'và', 'and', 'x', '+', '·'};
const _songLabels = {'Bài hát', 'Song'}; // tên loại, không phải nghệ sĩ

Iterable<YtmRef> _names(List<_Run> group) => group
    .where((r) => r.id != null || !_joiners.contains(r.text.trim().toLowerCase()))
    .where((r) => r.text.trim().isNotEmpty)
    .map((r) => YtmRef(r.text.trim(), _artistPages.contains(r.pageType) ? r.id : null));

/// [labelFirst]: dòng phụ mở đầu bằng tên loại ("Đĩa đơn", "Nghệ sĩ"), không phải tên người.
_Info _info(List<_Run> runs, {bool labelFirst = false}) {
  final groups = <List<_Run>>[[]];
  for (final r in runs) {
    if (r.text.trim() == '•') {
      groups.add([]);
    } else {
      groups.last.add(r);
    }
  }
  final out = _Info();
  for (final g in groups) {
    final text = _join(g);
    if (text.isEmpty) continue;
    final album = g.where((r) => r.pageType == _albumPage).firstOrNull;
    if (album != null) {
      out.album = YtmRef(album.text, album.id);
    } else if (g.any((r) => _artistPages.contains(r.pageType))) {
      out.artists.addAll(_names(g));
    } else if (_duration(text) case final d?) {
      out.duration = d;
    } else if (_yearRe.hasMatch(text)) {
      out.year = int.parse(text);
    } else {
      out.rest.add(g);
    }
  }
  // Nghệ sĩ không có trang riêng: là nhóm chữ đầu tiên không phải tên loại hay số đếm.
  if (out.artists.isEmpty) {
    final candidates = out.rest.skip(labelFirst ? 1 : 0);
    final g = candidates
        .where((g) => !_countRe.hasMatch(_join(g)) && !_songLabels.contains(_join(g)))
        .firstOrNull;
    if (g != null) out.artists.addAll(_names(g));
  }
  return out;
}

// ---- Từng mục ----

/// Mục dẫn tới một trang (album, nghệ sĩ, playlist). Loại khác thì bỏ.
YtmItem? _pageItem(
  ({String id, String? pageType}) page, {
  required String title,
  required String thumbnail,
  required List<_Run> subtitle,
  required bool explicit,
  required _Json play,
  required Object? menu,
}) {
  if (page.pageType == _albumPage) {
    final i = _info(subtitle, labelFirst: true);
    final premium = _premiumOnly(play);
    return AlbumItem(
      browseId: page.id,
      title: title,
      thumbnail: thumbnail,
      playlistId: premium ? null : _playlistOf(play) ?? _albumListInMenu(menu),
      premiumOnly: premium,
      artists: i.artists,
      type: i.rest.isEmpty ? null : _join(i.rest.first),
      year: i.year,
      explicit: explicit,
    );
  }
  if (_artistPages.contains(page.pageType)) {
    final parts = _join(subtitle).split(' • ');
    final last = parts.last.trim();
    return ArtistItem(
      // Nghệ sĩ trong thư viện có mã "MPLA" + mã kênh.
      browseId: page.id.startsWith('MPLAUC') ? page.id.substring(4) : page.id,
      title: title,
      thumbnail: thumbnail,
      // Chỉ lấy phần số liệu, bỏ chữ "Nghệ sĩ" đứng một mình.
      subtitle: _countRe.hasMatch(last) ? last : null,
    );
  }
  if (page.pageType == _playlistPage) {
    final text = _join(subtitle);
    return PlaylistItem(
      playlistId: page.id.startsWith('VL') ? page.id.substring(2) : page.id,
      title: title,
      thumbnail: thumbnail,
      subtitle: text.isEmpty ? null : text,
    );
  }
  return null;
}

/// `musicResponsiveListItemRenderer`: một dòng trong kết quả tìm kiếm hoặc "Tuyển tập bài hát".
/// [songsOnly]: bỏ video, chỉ giữ bản âm thanh chính thức (thư viện cá nhân thì giữ hết).
YtmItem? _listItem(_Json r, {bool songsOnly = true}) {
  final columns = [
    for (final c in _list(r['flexColumns']))
      _runs(_at(c, ['musicResponsiveListItemFlexColumnRenderer', 'text']))
  ];
  if (columns.isEmpty || _join(columns.first).isEmpty) return null;
  final title = _join(columns.first);
  final thumbnail = _thumb(_at(r, ['thumbnail', 'musicThumbnailRenderer']));
  final explicit = _explicit(r['badges']);
  final subtitle = <_Run>[
    for (final c in columns.skip(1))
      if (c.isNotEmpty) ...[(text: ' • ', pageType: null, id: null), ...c]
  ];
  final play = _playEndpoint(r['overlay']);

  final page = _browse(r['navigationEndpoint']);
  if (page != null) {
    return _pageItem(page,
        title: title,
        thumbnail: thumbnail,
        subtitle: subtitle.skip(1).toList(),
        explicit: explicit,
        play: play,
        menu: r['menu']);
  }

  final watch = _map(play['watchEndpoint']);
  final videoId = _str(_at(r, ['playlistItemData', 'videoId']) ?? watch['videoId']);
  if (videoId == null) return null;
  final type = _videoType(watch);
  if (songsOnly && type != null && type != _songType) return null; // video, không phải bài hát
  final i = _info(subtitle);
  final fixed = _join(_runs(
      _at(r, ['fixedColumns', 0, 'musicResponsiveListItemFixedColumnRenderer', 'text'])));
  return SongItem(
    videoId: videoId,
    title: title,
    thumbnail: thumbnail,
    artists: i.artists,
    album: i.album,
    duration: i.duration ?? _duration(fixed),
    explicit: explicit,
    premiumOnly: _premiumOnly(play),
  );
}

/// `musicTwoRowItemRenderer`: một ô vuông trên trang chủ.
YtmItem? _cardItem(_Json r, {bool songsOnly = true}) {
  final title = _join(_runs(r['title']));
  if (title.isEmpty) return null;
  final thumbnail = _thumb(_at(r, ['thumbnailRenderer', 'musicThumbnailRenderer']));
  final subtitle = _runs(r['subtitle']);
  final explicit = _explicit(r['subtitleBadges']);
  final endpoint = _map(r['navigationEndpoint']);

  final page = _browse(endpoint);
  if (page != null) {
    return _pageItem(page,
        title: title,
        thumbnail: thumbnail,
        subtitle: subtitle,
        explicit: explicit,
        play: _playEndpoint(r['thumbnailOverlay']),
        menu: r['menu']);
  }
  final watch = _map(endpoint['watchEndpoint']);
  final videoId = _str(watch['videoId']);
  if (videoId != null) {
    final type = _videoType(watch);
    if (songsOnly && type != null && type != _songType) return null;
    final i = _info(subtitle);
    return SongItem(
        videoId: videoId,
        title: title,
        thumbnail: thumbnail,
        artists: i.artists,
        album: i.album,
        explicit: explicit);
  }
  final list = _str(_at(endpoint, ['watchPlaylistEndpoint', 'playlistId']));
  if (list == null) return null;
  final text = _join(subtitle);
  return PlaylistItem(
      playlistId: list, title: title, thumbnail: thumbnail, subtitle: text.isEmpty ? null : text);
}

List<YtmItem> _items(Object? contents, {bool songsOnly = true}) {
  final seen = <String>{};
  final out = <YtmItem>[];
  for (final c in _list(contents)) {
    final row = _map(c)['musicResponsiveListItemRenderer'];
    final card = _map(c)['musicTwoRowItemRenderer'];
    final item = row != null
        ? _listItem(_map(row), songsOnly: songsOnly)
        : (card != null ? _cardItem(_map(card), songsOnly: songsOnly) : null);
    if (item != null && seen.add(item.id)) out.add(item);
  }
  return out;
}

/// Chỗ lấy tiếp của một danh sách (hai kiểu YouTube Music đang dùng).
YtmNext? _next(_Json list) {
  final old = _str(_at(list, ['continuations', 0, 'nextContinuationData', 'continuation']));
  if (old != null) return YtmNext(old);
  final contents = _list(list['contents'] ?? list['continuationItems']);
  if (contents.isEmpty) return null;
  final token = _str(_at(contents.last,
      ['continuationItemRenderer', 'continuationEndpoint', 'continuationCommand', 'token']));
  return token == null ? null : YtmNext(token, inQuery: false);
}

_Json _appended(_Json j) =>
    _map(_at(j, ['onResponseReceivedActions', 0, 'appendContinuationItemsAction']));

// ---- Cả trang ----

/// Trang kết quả tìm kiếm đã lọc theo một loại, hoặc trang tiếp theo của nó.
({List<YtmItem> items, YtmNext? next}) parseSearchPage(_Json j) {
  final more = _map(_at(j, ['continuationContents', 'musicShelfContinuation']));
  if (more.isNotEmpty) return (items: _items(more['contents']), next: _next(more));
  final appended = _appended(j);
  if (appended.isNotEmpty) {
    return (items: _items(appended['continuationItems']), next: _next(appended));
  }

  final sections = _list(_at(j, [
    'contents',
    'tabbedSearchResultsRenderer',
    'tabs',
    0,
    'tabRenderer',
    'content',
    'sectionListRenderer',
    'contents'
  ]));
  final items = <YtmItem>[];
  YtmNext? next;
  for (final s in sections) {
    final shelf = _map(_map(s)['musicShelfRenderer']);
    if (shelf.isEmpty) continue;
    items.addAll(_items(shelf['contents']));
    next ??= _next(shelf);
  }
  return (items: items, next: next);
}

/// Một trang của thư viện cá nhân. [signedIn] = false nghĩa là YouTube trả lời như khách.
typedef YtmLibraryData = ({List<YtmItem> items, YtmNext? next, bool? signedIn});

bool? _loggedIn(_Json j) {
  for (final s in _list(_at(j, ['responseContext', 'serviceTrackingParams']))) {
    for (final p in _list(_map(s)['params'])) {
      if (_map(p)['key'] == 'logged_in') return _map(p)['value'] == '1';
    }
  }
  return null;
}

/// Danh sách nằm trong một mục của trang thư viện: lưới, kệ bài hát hoặc kệ playlist.
_Json _libraryShelf(Object? section) {
  final s = _map(section);
  for (final key in const ['gridRenderer', 'musicShelfRenderer', 'musicPlaylistShelfRenderer']) {
    if (s[key] != null) return _map(s[key]);
  }
  for (final inner in _list(_at(s, ['itemSectionRenderer', 'contents']))) {
    final found = _libraryShelf(inner);
    if (found.isNotEmpty) return found;
  }
  return const {};
}

/// Trang đầu hoặc trang tiếp của: playlist đã lưu (lưới), bài hát trong thư viện (kệ),
/// "Bài hát đã thích" (playlist hai cột).
YtmLibraryData parseLibraryPage(_Json j) {
  final signedIn = _loggedIn(j);
  YtmLibraryData page(_Json shelf) {
    final items = _items(shelf['items'] ?? shelf['contents'] ?? shelf['continuationItems'], songsOnly: false)
        // "Tập phát sau" là podcast, không phải nhạc.
        .where((e) => !(e is PlaylistItem && e.playlistId == 'SE'))
        .toList();
    return (items: items, next: _next(shelf), signedIn: signedIn);
  }

  for (final key in const [
    'gridContinuation',
    'musicShelfContinuation',
    'musicPlaylistShelfContinuation'
  ]) {
    final more = _map(_at(j, ['continuationContents', key]));
    if (more.isNotEmpty) return page(more);
  }
  final appended = _appended(j);
  if (appended.isNotEmpty) return page(appended);

  final two = _list(_at(j, [
    'contents',
    'twoColumnBrowseResultsRenderer',
    'secondaryContents',
    'sectionListRenderer',
    'contents'
  ]));
  final tabs = _list(_at(j, ['contents', 'singleColumnBrowseResultsRenderer', 'tabs']));
  final sections = [
    ...two,
    for (final t in tabs) ..._list(_at(t, ['tabRenderer', 'content', 'sectionListRenderer', 'contents'])),
  ];
  for (final s in sections) {
    final shelf = _libraryShelf(s);
    if (shelf.isNotEmpty) return page(shelf);
  }
  return (items: const [], next: null, signedIn: signedIn);
}

/// Trang chủ (`FEmusic_home`), hoặc trang tiếp theo của nó.
YtmHome parseHomePage(_Json j) {
  var list = _map(_at(j, ['continuationContents', 'sectionListContinuation']));
  if (list.isEmpty) list = _appended(j);
  if (list.isEmpty) {
    list = _map(_at(j, [
      'contents',
      'singleColumnBrowseResultsRenderer',
      'tabs',
      0,
      'tabRenderer',
      'content',
      'sectionListRenderer'
    ]));
  }
  final sections = <YtmSection>[];
  for (final s in _list(list['contents'] ?? list['continuationItems'])) {
    final section = _section(s);
    if (section != null) sections.add(section);
  }
  return YtmHome(sections, _next(list));
}

// ---- Trang album / playlist / nghệ sĩ / hàng đợi ----

YtmMore? _more(Object? endpoint) {
  final b = _map(_map(endpoint)['browseEndpoint']);
  final id = _str(b['browseId']);
  return id == null ? null : YtmMore(id, _str(b['params']));
}

/// Một hàng (băng chuyền, kệ bài hát hoặc lưới) kèm đường "Xem thêm"; hàng rỗng thì null.
YtmSection? _section(Object? s, {bool songsOnly = true}) {
  final shelf = _map(_map(s)['musicCarouselShelfRenderer'] ??
      _map(s)['musicImmersiveCarouselShelfRenderer'] ??
      _map(s)['musicShelfRenderer'] ??
      _map(s)['gridRenderer']);
  if (shelf.isEmpty) return null;
  final items = _items(shelf['contents'] ?? shelf['items'], songsOnly: songsOnly);
  if (items.isEmpty) return null; // hàng toàn podcast, video...
  final head = _at(shelf, ['header', 'musicCarouselShelfBasicHeaderRenderer']);
  final title = _join(_runs(_at(head, ['title']) ??
      _at(shelf, ['header', 'gridHeaderRenderer', 'title']) ??
      shelf['title']));
  return YtmSection(
      title,
      items,
      _more(_at(head, ['moreContentButton', 'buttonRenderer', 'navigationEndpoint']) ??
          shelf['bottomEndpoint']));
}

YtmCollection parseCollectionPage(_Json j) {
  final two = _map(_at(j, ['contents', 'twoColumnBrowseResultsRenderer']));
  var first = _map(_at(two, ['tabs', 0, 'tabRenderer', 'content', 'sectionListRenderer', 'contents', 0]));
  // Playlist của chính mình bọc phần đầu trang trong một lớp "sửa được".
  final editable = _map(first['musicEditablePlaylistDetailHeaderRenderer']);
  if (editable.isNotEmpty) first = _map(editable['header']);
  var head = _map(first['musicResponsiveHeaderRenderer']);
  if (head.isEmpty) head = _map(_at(j, ['header', 'musicDetailHeaderRenderer']));

  String? playlistId;
  bool? saved;
  for (final b in _list(head['buttons'])) {
    final play = _map(_map(b)['musicPlayButtonRenderer']);
    if (play.isNotEmpty) {
      final ep = _map(play['playNavigationEndpoint']);
      playlistId = _str(_at(ep, ['watchPlaylistEndpoint', 'playlistId']) ??
          _at(ep, ['watchEndpoint', 'playlistId']));
    }
    final toggle = _map(_map(b)['toggleButtonRenderer']);
    if (toggle.isNotEmpty && _at(toggle, ['defaultServiceEndpoint', 'likeEndpoint']) != null) {
      saved = toggle['isToggled'] == true;
    }
  }

  var sectionsList = _list(_at(two, ['secondaryContents', 'sectionListRenderer', 'contents']));
  if (sectionsList.isEmpty) {
    sectionsList = _list(_at(j, [
      'contents',
      'singleColumnBrowseResultsRenderer',
      'tabs',
      0,
      'tabRenderer',
      'content',
      'sectionListRenderer',
      'contents'
    ]));
  }
  final songs = <SongItem>[];
  YtmNext? next;
  final sections = <YtmSection>[];
  for (final s in sectionsList) {
    final shelf = _map(_map(s)['musicShelfRenderer'] ?? _map(s)['musicPlaylistShelfRenderer']);
    if (shelf.isNotEmpty) {
      songs.addAll(_items(shelf['contents'], songsOnly: false).whereType<SongItem>());
      next ??= _next(shelf);
      continue;
    }
    final section = _section(s);
    if (section != null) sections.add(section);
  }
  final thumbnail = _thumb(_at(head, ['thumbnail', 'musicThumbnailRenderer']) ??
      _at(head, ['thumbnail', 'croppedSquareThumbnailRenderer']));
  final artists = _names(_runs(head['straplineTextOne'])).toList();
  return YtmCollection(
    title: _join(_runs(head['title'])),
    thumbnail: thumbnail,
    subtitle: _join(_runs(head['subtitle'])),
    info: _join(_runs(head['secondSubtitle'])),
    description: _join(_runs(_at(head, ['description', 'musicDescriptionShelfRenderer', 'description']))),
    artists: artists,
    playlistId: playlistId,
    saved: saved,
    // Bài trong album không kèm ảnh riêng, nhiều bài không ghi nghệ sĩ: mượn của album.
    songs: [for (final song in songs) _filled(song, thumbnail, artists)],
    next: next,
    sections: sections,
  );
}

SongItem _filled(SongItem s, String thumbnail, List<YtmRef> artists) {
  if (s.thumbnail.isNotEmpty && s.artists.isNotEmpty) return s;
  return SongItem(
    videoId: s.videoId,
    title: s.title,
    thumbnail: s.thumbnail.isEmpty ? thumbnail : s.thumbnail,
    artists: s.artists.isEmpty ? artists : s.artists,
    album: s.album,
    duration: s.duration,
    explicit: s.explicit,
    premiumOnly: s.premiumOnly,
  );
}

/// Đoạn tiếp của một danh sách bài (dùng cả khi là khách).
({List<SongItem> songs, YtmNext? next}) parseListMore(_Json j) {
  var shelf = _map(_at(j, ['continuationContents', 'musicPlaylistShelfContinuation']));
  if (shelf.isEmpty) shelf = _map(_at(j, ['continuationContents', 'musicShelfContinuation']));
  if (shelf.isEmpty) shelf = _appended(j);
  return (
    songs: _items(shelf['contents'] ?? shelf['continuationItems'], songsOnly: false)
        .whereType<SongItem>()
        .toList(),
    next: _next(shelf)
  );
}

YtmArtistPage parseArtistPage(_Json j) {
  final h = _map(_at(j, ['header', 'musicImmersiveHeaderRenderer']) ??
      _at(j, ['header', 'musicVisualHeaderRenderer']) ??
      _at(j, ['header', 'musicHeaderRenderer']));
  final radio = _map(_at(h, ['startRadioButton', 'buttonRenderer', 'navigationEndpoint', 'watchEndpoint']));
  var description = _join(_runs(h['description']));
  final sections = <YtmSection>[];
  final contents = _list(_at(j, [
    'contents',
    'singleColumnBrowseResultsRenderer',
    'tabs',
    0,
    'tabRenderer',
    'content',
    'sectionListRenderer',
    'contents'
  ]));
  for (final s in contents) {
    final about = _map(_map(s)['musicDescriptionShelfRenderer']);
    if (about.isNotEmpty) {
      description = _join(_runs(about['description']));
      continue;
    }
    final section = _section(s, songsOnly: false);
    if (section != null) sections.add(section);
  }
  return YtmArtistPage(
    name: _join(_runs(h['title'])),
    thumbnail: _thumb(_at(h, ['thumbnail', 'musicThumbnailRenderer']) ??
        _at(h, ['foregroundThumbnail', 'musicThumbnailRenderer'])),
    subscribers: _join(_runs(
        _at(h, ['subscriptionButton', 'subscribeButtonRenderer', 'subscriberCountText']))),
    listeners: _join(_runs(h['monthlyListenerCount'])),
    description: description,
    radioPlaylistId: _str(radio['playlistId']),
    radioVideoId: _str(radio['videoId']),
    sections: sections,
  );
}

/// Trang "Xem thêm" dạng lưới hoặc kệ.
({List<YtmItem> items, YtmNext? next}) parseMorePage(_Json j) {
  final page = parseLibraryPage(j);
  return (items: page.items, next: page.next);
}

/// Hàng đợi phát tự động (endpoint `next`).
YtmQueue parseQueue(_Json j) {
  var panel = _map(_at(j, [
    'contents',
    'singleColumnMusicWatchNextResultsRenderer',
    'tabbedRenderer',
    'watchNextTabbedResultsRenderer',
    'tabs',
    0,
    'tabRenderer',
    'content',
    'musicQueueRenderer',
    'content',
    'playlistPanelRenderer'
  ]));
  if (panel.isEmpty) panel = _map(_at(j, ['continuationContents', 'playlistPanelContinuation']));
  final songs = <SongItem>[];
  final seen = <String>{};
  for (final c in _list(panel['contents'])) {
    var r = _map(_map(c)['playlistPanelVideoRenderer']);
    if (r.isEmpty) {
      r = _map(_at(c, ['playlistPanelVideoWrapperRenderer', 'primaryRenderer', 'playlistPanelVideoRenderer']));
    }
    final videoId = _str(r['videoId']);
    if (videoId == null || !seen.add(videoId)) continue;
    final i = _info(_runs(r['longBylineText']));
    songs.add(SongItem(
      videoId: videoId,
      title: _join(_runs(r['title'])),
      thumbnail: _thumb(r),
      artists: i.artists,
      album: i.album,
      duration: _duration(_join(_runs(r['lengthText']))),
      explicit: _explicit(r['badges']),
    ));
  }
  String? like;
  for (final a in _list(_at(j, ['playerOverlays', 'playerOverlayRenderer', 'actions']))) {
    like ??= _str(_at(a, ['likeButtonRenderer', 'likeStatus']));
  }
  return YtmQueue(songs,
      next: _str(_at(panel, ['continuations', 0, 'nextRadioContinuationData', 'continuation']) ??
          _at(panel, ['continuations', 0, 'nextContinuationData', 'continuation'])),
      likeStatus: like);
}

/// Gợi ý khi đang gõ ô tìm kiếm.
List<String> parseSuggestions(_Json j) {
  final out = <String>[];
  for (final s in _list(j['contents'])) {
    for (final c in _list(_at(s, ['searchSuggestionsSectionRenderer', 'contents']))) {
      final q = _str(_at(c, ['searchSuggestionRenderer', 'navigationEndpoint', 'searchEndpoint', 'query']));
      if (q != null && !out.contains(q)) out.add(q);
    }
  }
  return out;
}

/// Giá trị đầu tiên trong cây JSON mà [pick] nhận ra (null = không có).
T? _firstIn<T>(Object? o, T? Function(Map m) pick) {
  if (o is Map) {
    final hit = pick(o);
    if (hit != null) return hit;
    for (final v in o.values) {
      final r = _firstIn(v, pick);
      if (r != null) return r;
    }
  } else if (o is List) {
    for (final v in o) {
      final r = _firstIn(v, pick);
      if (r != null) return r;
    }
  }
  return null;
}

/// Mã trang lời bài hát nằm trong câu trả lời "next".
String? parseLyricsId(Map<String, dynamic> j) => _firstIn<String>(j, (m) {
      final id = m['browseId'];
      return id is String && id.startsWith('MPLY') ? id : null;
    });

/// Chữ của trang lời bài hát.
String? parseLyrics(Map<String, dynamic> j) => _firstIn<String>(j, (m) {
      final runs = m['musicDescriptionShelfRenderer']?['description']?['runs'];
      if (runs is! List) return null;
      final text = runs.map((r) => r is Map ? '${r['text'] ?? ''}' : '').join().trim();
      return text.isEmpty ? null : text;
    });
