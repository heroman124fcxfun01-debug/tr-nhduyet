/// Dữ liệu dùng chung của mục Nhạc: một client YouTube Music, thư viện của tài khoản và các bài đã thích.
/// Thích / lưu ở đây là ghi thẳng vào tài khoản, nên app YouTube Music thấy ngay (và ngược lại: bấm tải lại).
library;

import 'dart:async';

import 'package:flutter/foundation.dart';

import '../../macro/youtube/yt_account.dart';
import 'ytm_client.dart';
import 'ytm_models.dart';
import 'ytm_session.dart';
import 'ytm_sign.dart';

class YtmStore extends ChangeNotifier {
  YtmStore._() {
    YtmSession.i.addListener(refreshSession);
    YtAccount.i.addListener(refreshSession);
  }

  static final YtmStore i = YtmStore._();

  final client = YtmClient(cookie: YtmSession.i.cookie);

  /// null = chưa biết.
  bool? signedIn;

  /// Trang chủ đã tải, giữ lại để chuyển qua lại không phải tải nữa.
  YtmHome? home;

  /// Bài thịnh hành đã tải (rỗng = không lấy được thì trang chủ bỏ mục này).
  List<SongItem>? trending;

  YtmPage<SongItem>? likedSongs;
  List<PlaylistItem> playlists = const [];
  List<AlbumItem> albums = const [];
  List<ArtistItem> artists = const [];
  bool loadingLibrary = false;
  String libraryError = '';

  /// Mã video đã thích (đủ biết cho các bài đã tải và bài vừa bấm).
  final Set<String> liked = {};

  int _seq = 0;
  bool _checking = false;
  String? _who; // SAPISID của phiên đang dùng: đổi tài khoản là biết

  Future<void> refreshSession() async {
    if (_checking) return;
    _checking = true;
    try {
      final cookie = await YtmSession.i.cookie();
      final now = cookie != null;
      final who = cookie == null ? null : sapisidOf(cookie);
      if (now == signedIn && who == _who) return;
      signedIn = now;
      _who = who;
      home = null; // trang chủ theo tài khoản khác đi
      trending = null;
      _clearLibrary();
      notifyListeners();
    } finally {
      _checking = false;
    }
  }

  void _clearLibrary() {
    _seq++;
    likedSongs = null;
    playlists = const [];
    albums = const [];
    artists = const [];
    liked.clear();
    libraryError = '';
    loadingLibrary = false;
  }

  /// Tải (hoặc tải lại) thư viện. Nhóm nào lỗi thì để trống, chỉ báo lỗi đầu tiên.
  Future<void> loadLibrary({bool force = false}) async {
    await refreshSession();
    if (signedIn != true || loadingLibrary || (!force && likedSongs != null)) return;
    final seq = ++_seq;
    loadingLibrary = true;
    libraryError = '';
    notifyListeners();
    String? error;
    Future<T?> safe<T>(Future<T> f) async {
      try {
        return await f;
      } catch (e) {
        error ??= message(e);
        return null;
      }
    }

    final songs = safe(client.likedSongs());
    final lists = safe(client.libraryPlaylists());
    final saved = safe(client.libraryAlbums());
    final followed = safe(client.libraryArtists());
    final s = await songs;
    final l = await lists;
    final a = await saved;
    final r = await followed;
    if (seq != _seq) return;
    if (s != null) {
      likedSongs = s;
      liked.addAll([for (final x in s.items) x.videoId]);
    }
    // "Nhạc đã thích" đã có ô riêng nên bỏ khỏi danh sách playlist.
    if (l != null) playlists = [for (final p in l.items) if (p.playlistId != 'LM') p];
    if (a != null) albums = a.items;
    if (r != null) artists = r.items;
    libraryError = error ?? '';
    loadingLibrary = false;
    notifyListeners();
  }

  /// Thích / bỏ thích một bài: đổi ngay trên màn hình, ghi hỏng thì trả lại.
  Future<void> setLiked(SongItem song, bool on) async {
    if (liked.contains(song.videoId) == on) return;
    final before = likedSongs;
    void apply(bool v) {
      v ? liked.add(song.videoId) : liked.remove(song.videoId);
    }

    apply(on);
    if (before != null) {
      final rest = [for (final s in before.items) if (s.videoId != song.videoId) s];
      likedSongs = YtmPage(on ? [song, ...rest] : rest, before.next);
    }
    notifyListeners();
    try {
      await client.like(song.videoId, on);
    } catch (e) {
      apply(!on);
      likedSongs = before;
      notifyListeners();
      rethrow;
    }
  }

  /// Xoá trang chủ đã tải để tải lại.
  void refreshHome() {
    home = null;
    notifyListeners();
  }

  /// Câu báo lỗi cho người dùng.
  static String message(Object e) {
    if (e is YtmException) return e.message;
    if (e is TimeoutException) return 'Mạng chậm quá, thử lại sau.';
    return '$e';
  }
}
