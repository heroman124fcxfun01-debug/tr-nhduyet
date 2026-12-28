import 'package:flutter/material.dart';
import 'package:phosphor_flutter/phosphor_flutter.dart';

import '../../../core/toast.dart';
import '../../../core/widgets/glass.dart';
import '../../../core/widgets/lux_widgets.dart';
import '../../macro/youtube/yt_account.dart';
import '../../macro/youtube/yt_login_page.dart';
import 'ytm_client.dart';
import 'ytm_models.dart';
import 'ytm_session.dart';

/// Cài đặt → YouTube Music: đăng nhập Google và đồng bộ thư viện cá nhân.
class YtmAccountCard extends StatefulWidget {
  const YtmAccountCard({super.key});

  @override
  State<YtmAccountCard> createState() => _YtmAccountCardState();
}

/// Kết quả một lần đồng bộ.
class _Library {
  const _Library(this.liked, this.songs, this.playlists);
  final YtmPage<SongItem> liked;
  final YtmPage<SongItem> songs;
  final YtmPage<PlaylistItem> playlists;
}

class _YtmAccountCardState extends State<YtmAccountCard> {
  bool? _signedIn;
  bool _busy = false;
  _Library? _library;
  String? _error;

  @override
  void initState() {
    super.initState();
    YtmSession.i.addListener(_check);
    _check();
  }

  @override
  void dispose() {
    YtmSession.i.removeListener(_check);
    super.dispose();
  }

  Future<void> _check() async {
    final signed = await YtmSession.i.signedIn();
    if (!mounted) return;
    setState(() {
      _signedIn = signed;
      if (!signed) _library = null;
    });
  }

  Future<void> _signIn() async {
    // Đã đăng nhập Google ở tab web hay mục YouTube thì dùng luôn phiên đó.
    if (await YtmSession.i.signedIn()) {
      await _check();
      await _sync();
      return;
    }
    if (!mounted) return;
    final r = await Navigator.of(context, rootNavigator: true)
        .push<YtLoginResult>(MaterialPageRoute(builder: (_) => const YtLoginPage()));
    if (!mounted) return;
    if (r != null && r.signedIn) {
      YtAccount.i.changed();
      await _check();
      if (mounted && _signedIn == true) await _sync();
      return;
    }
    setState(() => _error = r != null && r.rejected
        ? 'Google không cho đăng nhập trong app (báo trình duyệt không an toàn). App không lách bước này.'
        : 'Chưa đăng nhập được.${(r?.lastPage ?? '').isEmpty ? '' : ' Trang dừng ở: ${r!.lastPage}'}');
  }

  Future<void> _sync() async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    final client = YtmClient(cookie: YtmSession.i.cookie);
    try {
      final liked = client.likedSongs();
      final songs = client.librarySongs();
      final playlists = client.libraryPlaylists();
      final results = await Future.wait<Object>([liked, songs, playlists]);
      final library = _Library(results[0] as YtmPage<SongItem>, results[1] as YtmPage<SongItem>,
          results[2] as YtmPage<PlaylistItem>);
      if (!mounted) return;
      setState(() => _library = library);
      showToast(context, 'Đã đồng bộ thư viện YouTube Music.');
    } on YtmException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } catch (e) {
      if (mounted) setState(() => _error = 'Không đồng bộ được: $e');
    } finally {
      client.close();
      if (mounted) setState(() => _busy = false);
    }
  }

  static String _count(YtmPage<YtmItem> page, int count) => '$count${page.next == null ? '' : '+'}';

  static String _names(Iterable<YtmItem> items) => items.take(3).map((e) => e.title).join(' · ');

  Widget _line(PhosphorDuotoneIconData icon, String title, String names) {
    final soft = Theme.of(context).colorScheme.onSurfaceVariant;
    return Padding(
      padding: const EdgeInsets.only(top: 10),
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        PhosphorIcon(icon, size: 20),
        const SizedBox(width: 9),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(title, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w800)),
            if (names.isNotEmpty)
              Text(names,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: 11.5, color: soft)),
          ]),
        ),
      ]),
    );
  }

  @override
  Widget build(BuildContext context) {
    final soft = Theme.of(context).colorScheme.onSurfaceVariant;
    final library = _library;
    final playlists = library?.playlists.items.where((p) => p.playlistId != 'LM').toList();
    return Container(
      decoration: luxPanel(context),
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          const LuxCardHeader(PhosphorIconsDuotone.musicNotes, 'YouTube Music'),
          const SizedBox(height: 10),
          Text(
              _signedIn == true
                  ? 'Đã đăng nhập Google. Cookie được cất mã hoá trên máy, chỉ gửi tới YouTube.'
                  : 'Đăng nhập Google để lấy bài hát đã thích và playlist của bạn. Cookie được cất mã hoá trên máy, chỉ gửi tới YouTube.',
              style: TextStyle(fontSize: 11.5, color: soft)),
          if (library != null) ...[
            _line(PhosphorIconsDuotone.heart, 'Bài hát đã thích: ${_count(library.liked, library.liked.items.length)}',
                _names(library.liked.items)),
            _line(PhosphorIconsDuotone.musicNote, 'Trong thư viện: ${_count(library.songs, library.songs.items.length)} bài',
                _names(library.songs.items)),
            _line(PhosphorIconsDuotone.playlist, 'Playlist: ${_count(library.playlists, playlists!.length)}',
                _names(playlists)),
          ],
          if (_error != null)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Text(_error!,
                  style: TextStyle(fontSize: 12, color: Theme.of(context).colorScheme.error)),
            ),
          const SizedBox(height: 12),
          if (_signedIn != null)
            Align(
              alignment: Alignment.centerLeft,
              child: _busy
                  ? const SizedBox(width: 22, height: 22, child: CircularProgressIndicator(strokeWidth: 2.5))
                  : LuxButton(
                      label: _signedIn! ? 'Đồng bộ thư viện' : 'Đăng nhập',
                      icon: _signedIn!
                          ? PhosphorIconsDuotone.arrowsClockwise
                          : PhosphorIconsDuotone.signIn,
                      black: true,
                      onTap: _signedIn! ? _sync : _signIn,
                    ),
            ),
        ],
      ),
    );
  }
}
