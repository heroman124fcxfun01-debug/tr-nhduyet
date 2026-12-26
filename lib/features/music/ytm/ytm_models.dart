/// Dữ liệu của mục YouTube Music. Không dùng gì của Flutter để chạy thử được bằng Dart thuần.
library;

/// Tên nghệ sĩ hoặc album đi kèm một mục; [id] là mã trang (nếu YouTube Music có trang riêng).
class YtmRef {
  const YtmRef(this.name, [this.id]);
  final String name;
  final String? id;
}

sealed class YtmItem {
  const YtmItem({required this.title, required this.thumbnail});
  final String title;
  final String thumbnail;

  /// Mã riêng của mục, dùng để lọc trùng.
  String get id;
}

/// Bài hát (chỉ bản âm thanh chính thức, không lấy video thường).
class SongItem extends YtmItem {
  const SongItem({
    required this.videoId,
    required super.title,
    required super.thumbnail,
    this.artists = const [],
    this.album,
    this.duration,
    this.explicit = false,
    this.premiumOnly = false,
  });

  final String videoId;
  final List<YtmRef> artists;
  final YtmRef? album;

  /// Trang chủ không cho biết độ dài nên có thể là null.
  final Duration? duration;
  final bool explicit;

  /// Chỉ người mua YouTube Music Premium nghe được: app không phát, chỉ báo cho người dùng.
  final bool premiumOnly;

  String get artistText => artists.map((a) => a.name).join(', ');
  String get url => 'https://music.youtube.com/watch?v=$videoId';

  @override
  String get id => videoId;
}

/// Album, đĩa đơn hoặc EP.
class AlbumItem extends YtmItem {
  const AlbumItem({
    required this.browseId,
    required super.title,
    required super.thumbnail,
    this.playlistId,
    this.artists = const [],
    this.type,
    this.year,
    this.explicit = false,
    this.premiumOnly = false,
  });

  final String browseId; // MPREb_...
  final String? playlistId; // để phát cả album
  final List<YtmRef> artists;
  final String? type; // theo ngôn ngữ: "Đĩa đơn", "Đĩa nhạc", "EP"
  final int? year;
  final bool explicit;
  final bool premiumOnly; // như ở bài hát

  String get artistText => artists.map((a) => a.name).join(', ');

  @override
  String get id => browseId;
}

class ArtistItem extends YtmItem {
  const ArtistItem({
    required this.browseId,
    required super.title,
    required super.thumbnail,
    this.subtitle,
  });

  final String browseId; // UC...
  final String? subtitle; // số người nghe / đăng ký

  @override
  String get id => browseId;
}

class PlaylistItem extends YtmItem {
  const PlaylistItem({
    required this.playlistId,
    required super.title,
    required super.thumbnail,
    this.subtitle,
  });

  final String playlistId;
  final String? subtitle; // người tạo, số bài hoặc lượt xem

  /// Mã để mở danh sách bằng `browse`.
  String get browseId => 'VL$playlistId';

  @override
  String get id => playlistId;
}

/// Đường "Xem thêm" của một hàng.
class YtmMore {
  const YtmMore(this.browseId, [this.params]);
  final String browseId;
  final String? params;
}

/// Một hàng trên trang chủ hoặc trang nghệ sĩ.
class YtmSection {
  const YtmSection(this.title, this.items, [this.more]);
  final String title;
  final List<YtmItem> items;
  final YtmMore? more;
}

/// Trang album hoặc playlist.
class YtmCollection {
  const YtmCollection({
    required this.title,
    required this.thumbnail,
    this.subtitle = '',
    this.info = '',
    this.description = '',
    this.artists = const [],
    this.playlistId,
    this.saved,
    this.songs = const [],
    this.next,
    this.sections = const [],
  });

  final String title;
  final String thumbnail;
  final String subtitle; // "Album • 2019", "Danh sách phát • ..."
  final String info; // "8 bài hát • 25 phút"
  final String description;
  final List<YtmRef> artists;

  /// Mã để phát cả bộ và để lưu vào thư viện.
  final String? playlistId;

  /// Đã lưu vào thư viện chưa; null = không biết (chưa đăng nhập).
  final bool? saved;
  final List<SongItem> songs;
  final YtmNext? next;
  final List<YtmSection> sections;
}

/// Trang nghệ sĩ.
class YtmArtistPage {
  const YtmArtistPage({
    required this.name,
    required this.thumbnail,
    this.subscribers = '',
    this.listeners = '',
    this.description = '',
    this.radioPlaylistId,
    this.radioVideoId,
    this.sections = const [],
  });

  final String name;
  final String thumbnail;
  final String subscribers;
  final String listeners;
  final String description;
  final String? radioPlaylistId;
  final String? radioVideoId;
  final List<YtmSection> sections;
}

/// Hàng đợi phát tự động ("radio") quanh một bài.
class YtmQueue {
  const YtmQueue(this.songs, {this.next, this.likeStatus});
  final List<SongItem> songs;
  final String? next;

  /// "LIKE", "DISLIKE", "INDIFFERENT" của bài đang chọn; null = không biết.
  final String? likeStatus;
}

/// Chỗ lấy tiếp. YouTube Music có hai kiểu: mã đặt trên đường dẫn, hoặc đặt trong thân yêu cầu.
class YtmNext {
  const YtmNext(this.token, {this.inQuery = true});
  final String token;
  final bool inQuery;
}

/// Một trang kết quả tìm kiếm.
class YtmPage<T extends YtmItem> {
  const YtmPage(this.items, [this.next]);
  final List<T> items;
  final YtmNext? next;
}

/// Kết quả tìm kiếm đã chia nhóm.
class YtmSearch {
  const YtmSearch({
    required this.songs,
    required this.albums,
    required this.artists,
    required this.playlists,
  });

  final YtmPage<SongItem> songs;
  final YtmPage<AlbumItem> albums;
  final YtmPage<ArtistItem> artists;
  final YtmPage<PlaylistItem> playlists;

  bool get isEmpty =>
      songs.items.isEmpty &&
      albums.items.isEmpty &&
      artists.items.isEmpty &&
      playlists.items.isEmpty;
}

class YtmHome {
  const YtmHome(this.sections, [this.next]);
  final List<YtmSection> sections;
  final YtmNext? next;
}

/// Lỗi đã có sẵn câu để hiện cho người dùng.
class YtmException implements Exception {
  const YtmException(this.message);
  final String message;
  @override
  String toString() => message;
}
