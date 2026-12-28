/// Trang "Thư viện" của mục YouTube: bộ sưu tập riêng (bìa, cách xem, sắp xếp), video đã tải, đồng bộ
/// với danh sách phát của tài khoản và Karaoke.
library;

import 'dart:async';
import 'dart:io' show File, FileSystemEntity, Directory;

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:open_filex/open_filex.dart';
import 'package:path_provider/path_provider.dart';
import 'package:phosphor_flutter/phosphor_flutter.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../../core/text_utils.dart';
import '../../../core/theme/lux.dart';
import '../../../core/toast.dart';
import '../../../core/widgets/batch_cover.dart';
import '../../../core/widgets/cat_route.dart';
import '../../../core/widgets/cover_art.dart';
import '../../../core/widgets/lux_widgets.dart' show luxRaised;
import '../../../core/widgets/neo_controls.dart';
import '../../../core/widgets/pane_look.dart';
import '../../../core/widgets/rise_in.dart';
import '../../web/web_tools.dart' show DownloadCenter, DlState;
import '../youtube_kara/kara_screen.dart';
import 'yt_bg.dart';
import 'yt_library.dart';
import 'yt_native.dart';
import 'yt_native_player.dart';
import 'yt_tools.dart';

class YtLibraryPage extends StatefulWidget {
  const YtLibraryPage({super.key, required this.bottomPad});
  final double bottomPad;

  /// Nút Back của máy: đang mở một bộ thì về danh sách bộ.
  static bool Function()? back;

  /// Nút trên dock muốn mở thẳng một bộ (hoặc -1: danh sách bộ) ở lần dựng trang này.
  static int? openAt;

  @override
  State<YtLibraryPage> createState() => _YtLibraryPageState();
}

class _YtLibraryPageState extends State<YtLibraryPage> {
  /// Vài ô đầu (sát đáy) đi lên lần lượt; ô sau hiện thẳng.
  static Widget _rise(int i, Widget child) => i < 7 ? RiseIn(index: i, child: child) : child;

  final lib = YtLibrary.instance;
  static int _collIdx = 0;
  static bool _inColl = false;
  static int _libTab = 0;
  // Cách xem (0 danh sách, 1 bìa vuốt ngang, 2 lưới), số cột, sắp xếp (0 mới thêm, 1 tên).
  // [_mode] cho danh sách các bộ, [_imode] cho video bên trong một bộ: chỉnh riêng.
  int _mode = 0;
  int _cols = 2;
  int _imode = 0;
  int _icols = 2;
  int _csort = 0;
  final PageController _cpage = PageController(viewportFraction: 0.74);
  final PageController _vpage = PageController(viewportFraction: 0.74); // vuốt video trong bộ
  bool _syncing = false;

  @override
  void initState() {
    super.initState();
    final at = YtLibraryPage.openAt;
    YtLibraryPage.openAt = null;
    if (at != null) {
      _inColl = at >= 0;
      if (at >= 0) _collIdx = at;
    }
    lib.load();
    lib.addListener(_changed);
    YtBg.load();
    _loadPrefs();
    YtLibraryPage.back = () {
      if (!_inColl) return false;
      setState(() => _inColl = false);
      return true;
    };
  }

  @override
  void dispose() {
    lib.removeListener(_changed);
    YtLibraryPage.back = null;
    _cpage.dispose();
    _vpage.dispose();
    super.dispose();
  }

  void _changed() {
    if (mounted) setState(() {});
  }

  Future<void> _loadPrefs() async {
    final p = await SharedPreferences.getInstance();
    if (!mounted) return;
    setState(() {
      _mode = (p.getInt('yt_vmode') ?? 0).clamp(0, 2);
      _cols = (p.getInt('yt_cols') ?? 2).clamp(2, 5);
      // Lần đầu sau khi tách: trong bộ giữ kiểu đang dùng.
      _imode = (p.getInt('yt_imode') ?? _mode).clamp(0, 2);
      _icols = (p.getInt('yt_icols') ?? _cols).clamp(2, 5);
      _csort = (p.getInt('yt_csort') ?? 0).clamp(0, 1);
    });
  }

  Future<void> _savePrefs() async {
    final p = await SharedPreferences.getInstance();
    await p.setInt('yt_vmode', _mode);
    await p.setInt('yt_cols', _cols);
    await p.setInt('yt_imode', _imode);
    await p.setInt('yt_icols', _icols);
    await p.setInt('yt_csort', _csort);
  }

  Future<void> _sync() async {
    setState(() => _syncing = true);
    showToast(context, 'Đang đồng bộ với tài khoản…');
    final msg = await YtBg.runOnce();
    if (!mounted) return;
    setState(() => _syncing = false);
    showToast(context, msg);
  }

  Widget _headIcon(PhosphorDuotoneIconData icon, String tip, VoidCallback? onTap) => Tooltip(
        message: tip,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(8, 10, 8, 10),
            child: PhosphorIcon(icon, size: 21, color: onTap == null ? _subc : PaneLook.youtube.accent),
          ),
        ),
      );

  /// Phát video trong bộ: hết thì sang video kế trong bộ.
  void _open(YtItem it) {
    if (_collIdx >= lib.colls.length) return;
    final list = [
      for (final x in _collItems(lib.colls[_collIdx]))
        YtVideo(url: x.url, title: x.title.isEmpty ? x.id : x.title, thumb: x.thumb)
    ];
    final at = list.indexWhere((v) => v.url == it.url);
    openYtList(context, list, at < 0 ? 0 : at);
  }

  @override
  Widget build(BuildContext context) {
    if (lib.colls.isEmpty) return const SizedBox.shrink();
    if (_collIdx >= lib.colls.length) {
      _collIdx = 0;
      _inColl = false;
    }
    return _inColl ? _collView() : _collList();
  }

  // Màu theo giao diện đang chọn của mục YouTube.
  bool get _ytDark => PaneLook.youtube.dark;
  Color get _bg => PaneLook.youtube.card;
  Color get _fg => PaneLook.youtube.text;
  Color get _subc => PaneLook.youtube.dim;
  Color get _chip => _ytDark ? const Color(0x26FFFFFF) : const Color(0x12000000);

  /// Ảnh của một video: bìa riêng nếu đã đổi, không thì ảnh YouTube.
  Widget _img(YtItem it, {bool hi = false}) {
    if (CoverTemplate.isTemplate(it.cover)) {
      return CoverTemplate(it.cover, original: _thumbImg(it, hi: hi));
    }
    if (it.cover.startsWith('f:')) {
      return Image.file(File(it.cover.substring(2)),
          fit: BoxFit.cover, cacheWidth: 720, errorBuilder: (_, __, ___) => _thumbImg(it, hi: hi));
    }
    return _thumbImg(it, hi: hi);
  }

  /// Ảnh bìa 16:9: ưu tiên bản lớn, không có thì dùng bản thường.
  Widget _thumbImg(YtItem it, {bool hi = false}) {
    Widget ph() => ColoredBox(
        color: _chip, child: PhosphorIcon(PhosphorIconsDuotone.playCircle, color: _subc));
    Widget norm() => Image.network(it.thumb,
        fit: BoxFit.cover, cacheWidth: 720, errorBuilder: (_, __, ___) => ph());
    if (!hi) return norm();
    return Image.network('https://i.ytimg.com/vi/${it.id}/maxresdefault.jpg',
        fit: BoxFit.cover, cacheWidth: 1280, errorBuilder: (_, __, ___) => norm());
  }

  /// Chỉ số các bộ sưu tập theo thứ tự đã chọn (Mới thêm hoặc Tên A-Z).
  List<int> _collOrder() {
    final idx = List<int>.generate(lib.colls.length, (i) => i);
    if (_csort == 1) {
      idx.sort((a, b) => foldVietnamese(lib.colls[a].name)
          .compareTo(foldVietnamese(lib.colls[b].name)));
    }
    return idx;
  }

  Future<void> _newColl() async {
    final name = await _askName('Bộ sưu tập mới');
    if (name != null && name.isNotEmpty) {
      lib.add(name);
      setState(() => _collIdx = lib.colls.length - 1);
    }
  }

  void _openColl(int i) => setState(() {
        _collIdx = i;
        _inColl = true;
      });

  /// Hình bìa của bộ: ảnh riêng (từ máy hoặc của một video) nếu đã chọn, không thì video đầu tiên.
  Widget _collPic(YtColl c, bool hi) {
    Widget empty() => ColoredBox(
        color: _chip, child: PhosphorIcon(PhosphorIconsDuotone.filmReel, color: _subc));
    if (CoverTemplate.isTemplate(c.cover)) {
      return CoverTemplate(c.cover,
          original: c.items.isEmpty ? null : _img(c.items.first, hi: hi),
          images: c.cover.startsWith('c:') ? _collImages(c, hi) : const []);
    }
    if (c.cover.startsWith('f:')) {
      final f = File(c.cover.substring(2));
      if (f.existsSync()) {
        return Image.file(f, fit: BoxFit.cover, cacheWidth: 720, errorBuilder: (_, __, ___) => empty());
      }
    } else if (c.cover.startsWith('v:')) {
      return _img(YtItem(c.cover.substring(2), ''), hi: hi);
    }
    return c.items.isEmpty ? empty() : _img(c.items.first, hi: hi);
  }

  /// Ảnh của tối đa sáu video đầu bộ, để ghép bìa.
  List<Widget> _collImages(YtColl c, [bool hi = false]) =>
      [for (final it in c.items.take(6)) _img(it, hi: hi)];

  /// Ảnh bìa của một bộ: video đầu tiên, có nhãn số video.
  Widget _collCover(YtColl c, {bool hi = false}) {
    return Stack(
      fit: StackFit.expand,
      children: [
        _collPic(c, hi),
        Positioned(
          right: 4,
          bottom: 4,
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
            decoration: BoxDecoration(
                color: Colors.black54, borderRadius: BorderRadius.circular(8)),
            child: Row(mainAxisSize: MainAxisSize.min, children: [
              const PhosphorIcon(PhosphorIconsDuotone.playlist, size: 14, color: Colors.white),
              const SizedBox(width: 2),
              Text('${c.items.length}',
                  style: const TextStyle(
                      color: Colors.white, fontSize: 11, fontWeight: FontWeight.w600)),
            ]),
          ),
        ),
      ],
    );
  }

  Widget _collRow(int i) {
    final c = lib.colls[i];
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () => _openColl(i),
        onLongPress: () => _collMenu(c),
        child: Container(
          padding: const EdgeInsets.fromLTRB(6, 6, 2, 6),
          decoration:
              BoxDecoration(color: _chip, borderRadius: BorderRadius.circular(14)),
          child: Row(
            children: [
              ClipRRect(
                borderRadius: BorderRadius.circular(9),
                child: SizedBox(width: 92, height: 52, child: _collCover(c)),
              ),
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(10, 0, 0, 0),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(c.name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                              fontSize: 13.5, fontWeight: FontWeight.w700, color: _fg)),
                      Text('${c.items.length} video',
                          style: TextStyle(fontSize: 11.5, color: _subc)),
                    ],
                  ),
                ),
              ),
              GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: () => _collMenu(c),
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 8),
                  child: PhosphorIcon(PhosphorIconsDuotone.dotsThreeVertical, size: 20, color: _fg),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  /// Thẻ nổi khối bọc bìa và tên (xem cột, vuốt ngang).
  Widget _raised(Widget child, {double pad = 5, double radius = 10}) => Container(
        padding: EdgeInsets.all(pad),
        decoration: luxRaised(_ytDark, radius: radius),
        child: child,
      );

  Widget _collTile(int i, {bool dense = false}) {
    final c = lib.colls[i];
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: () => _openColl(i),
      onLongPress: () => _collMenu(c),
      child: _raised(Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          ClipRRect(
            borderRadius: BorderRadius.circular(6),
            child: AspectRatio(aspectRatio: 2 / 3, child: _collCover(c)),
          ),
          const SizedBox(height: 6),
          Expanded(
            child: Text(c.name,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                    fontSize: dense ? 10.5 : 12,
                    height: 1.25,
                    fontWeight: FontWeight.w700,
                    color: _fg)),
          ),
        ],
      ), pad: dense ? 4 : 5),
    );
  }

  /// Kích thước bìa dọc (2:3, như bìa sách) cho kiểu vuốt: vừa bề ngang trang, không tràn chiều cao.
  Size _portraitSize(BoxConstraints bc) {
    final pageW = bc.maxWidth * 0.74 - 28;
    final availH = bc.maxHeight - (widget.bottomPad - 6) - 8 - 96;
    var h = pageW * 1.5;
    if (h > availH) h = availH;
    if (h < 120) h = 120;
    return Size(h / 1.5, h);
  }

  Widget _collCarousel(List<int> order) {
    return LayoutBuilder(builder: (ctx, bc) {
    final sz = _portraitSize(bc);
    return Padding(
      padding: EdgeInsets.only(bottom: widget.bottomPad - 6, top: 8),
      child: PageView.builder(
        key: ValueKey('ccar${order.length}'),
        controller: _cpage,
        itemCount: order.length,
        itemBuilder: (_, k) {
          final i = order[k];
          final c = lib.colls[i];
          return AnimatedBuilder(
            animation: _cpage,
            builder: (_, child) {
              var d = k.toDouble();
              if (_cpage.positions.length == 1 && _cpage.position.haveDimensions) {
                d = ((_cpage.page ?? 0) - k).abs();
              }
              final t = (1 - d * 0.18).clamp(0.74, 1.0).toDouble();
              return Center(
                child: Transform.scale(
                  scale: t,
                  child: Opacity(
                      opacity: (1 - d * 0.4).clamp(0.45, 1.0).toDouble(), child: child),
                ),
              );
            },
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: () => _openColl(i),
              onLongPress: () => _collMenu(c),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 6),
                child: Center(
                  child: _raised(Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      ClipRRect(
                        borderRadius: BorderRadius.circular(9),
                        child: SizedBox(width: sz.width, height: sz.height, child: _collCover(c, hi: true)),
                      ),
                      const SizedBox(height: 8),
                      SizedBox(
                        width: sz.width,
                        child: Text(c.name,
                            maxLines: 2,
                            textAlign: TextAlign.center,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                                fontSize: 13, height: 1.25, fontWeight: FontWeight.w700, color: _fg)),
                      ),
                    ],
                  ), pad: 8, radius: 14),
                ),
              ),
            ),
          );
        },
      ),
    );
    });
  }

  Widget _libTabBtn(String t, int i) {
    final on = _libTab == i;
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: () => setState(() => _libTab = i),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(10, 10, 4, 10),
        child: Text(t,
            style: TextStyle(
                fontSize: on ? 15.5 : 14,
                fontWeight: on ? FontWeight.w800 : FontWeight.w500,
                color: on ? _fg : _subc)),
      ),
    );
  }

  /// Video YouTube đã tải về: tệp trong thư mục YouTube, kèm các lượt tải đang chạy.
  Future<List<FileSystemEntity>> _dlFiles() async {
    try {
      final d = await DownloadCenter.instance.dirSub('YouTube');
      final l = d.listSync().whereType<File>().toList()
        ..sort((a, b) => b.statSync().modified.compareTo(a.statSync().modified));
      return l;
    } catch (_) {
      return [];
    }
  }

  String _mbOf(int b) => '${(b / 1048576).toStringAsFixed(1)} MB';

  Widget _dlView() {
    return ListenableBuilder(
      listenable: DownloadCenter.instance,
      builder: (context, _) {
        final live = [
          for (final d in DownloadCenter.instance.items)
            if (d.sub == 'YouTube' && d.state != DlState.done) d
        ];
        final liveNames = {for (final d in live) d.name};
        return FutureBuilder<List<FileSystemEntity>>(
          key: ValueKey('dl${DownloadCenter.instance.items.length}${live.length}'),
          future: _dlFiles(),
          builder: (context, snap) {
            final files = [
              for (final f in snap.data ?? <FileSystemEntity>[])
                if (!liveNames.contains(f.uri.pathSegments.last)) f
            ];
            if (live.isEmpty && files.isEmpty) {
              return Center(
                child: Padding(
                  padding: const EdgeInsets.all(28),
                  child: Text(
                      snap.connectionState == ConnectionState.done
                          ? 'Chưa có video tải về.\nMở một video rồi bấm nút Tải xuống.'
                          : '',
                      textAlign: TextAlign.center,
                      style: TextStyle(color: _subc)),
                ),
              );
            }
            return ListView(
              padding: EdgeInsets.fromLTRB(12, 4, 12, widget.bottomPad),
              children: [
                for (final d in live)
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    leading: PhosphorIcon(
                        d.state == DlState.failed
                            ? PhosphorIconsDuotone.warningCircle
                            : PhosphorIconsDuotone.arrowCircleDown,
                        color: _fg),
                    title: Text(d.name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(color: _fg, fontSize: 14)),
                    subtitle: d.state == DlState.failed
                        ? Text('Lỗi: ${d.error}',
                            maxLines: 3,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(color: Colors.redAccent, fontSize: 12))
                        : Padding(
                            padding: const EdgeInsets.only(top: 4),
                            child: LinearProgressIndicator(value: d.fraction),
                          ),
                    trailing: d.state == DlState.failed
                        ? GestureDetector(
                            onTap: () => DownloadCenter.instance.remove(d),
                            child: PhosphorIcon(PhosphorIconsDuotone.x, color: _fg))
                        : null,
                  ),
                for (final f in files)
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    leading: PhosphorIcon(
                        RegExp(r'\.(m4a|mp3|opus|weba)$', caseSensitive: false)
                                .hasMatch(f.path)
                            ? PhosphorIconsDuotone.musicNote
                            : PhosphorIconsDuotone.filmStrip,
                        color: _fg),
                    title: Text(f.uri.pathSegments.last,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(color: _fg, fontSize: 14)),
                    subtitle: Text(_mbOf((f as File).lengthSync()),
                        style: TextStyle(color: _subc, fontSize: 12)),
                    trailing: GestureDetector(
                      onTap: () => _dlMenu(f),
                      child: Padding(
                          padding: const EdgeInsets.all(6),
                          child: PhosphorIcon(PhosphorIconsDuotone.dotsThreeVertical, color: _fg)),
                    ),
                    onTap: () => _dlOpen(f),
                  ),
              ],
            );
          },
        );
      },
    );
  }

  Future<void> _dlOpen(FileSystemEntity f) async {
    final r = await OpenFilex.open(f.path);
    if (r.type != ResultType.done && mounted) {
      showToast(context, 'Không mở được tệp: ${r.message}');
    }
  }

  void _dlMenu(FileSystemEntity f) {
    showNeoMenu(context, [
      NeoMenuItem('Mở', PhosphorIconsDuotone.play, () => _dlOpen(f)),
      NeoMenuItem('Xóa tệp', PhosphorIconsDuotone.trash, () {
        try {
          f.deleteSync();
        } catch (_) {}
        if (mounted) setState(() {});
      }, color: Colors.redAccent),
    ]);
  }

  /// Danh sách các bộ sưu tập, cùng cách xem và sắp xếp như trong từng bộ.
  Widget _collList() {
    final order = _collOrder();
    return Column(
      children: [
        Row(children: [
          const SizedBox(width: 8),
          // Máy hẹp hoặc chữ to thì hai tên mục tự thu nhỏ, không tràn ra ngoài.
          Expanded(
            child: Align(
              alignment: Alignment.centerLeft,
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Row(children: [_libTabBtn('Thư viện', 0), _libTabBtn('Tải xuống', 1)]),
              ),
            ),
          ),
          _headIcon(PhosphorIconsDuotone.microphoneStage, 'Karaoke',
              () => Navigator.of(context, rootNavigator: true)
                  .push(lumiaRoute<void>((_) => const KaraScreen()))),
          ValueListenableBuilder<int>(
            valueListenable: YtBg.tick,
            builder: (_, __, ___) => _headIcon(
                PhosphorIconsDuotone.arrowsClockwise, 'Đồng bộ với tài khoản', _syncing ? null : _sync),
          ),
          if (_libTab == 0) ...[
            // Đang xem kiểu thẻ (vuốt ngang hoặc lưới): đổi bìa nhiều bộ một lượt.
            if (_mode != 0 && lib.colls.length > 1)
              _headIcon(PhosphorIconsDuotone.images, 'Đổi ảnh bìa hàng loạt', _batchColls),
            GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: _newColl,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(7, 10, 7, 10),
                child: PhosphorIcon(PhosphorIconsDuotone.plus, size: 21, color: _fg),
              ),
            ),
            GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: _collSheet,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(7, 10, 12, 10),
                child: PhosphorIcon(PhosphorIconsDuotone.sortAscending, size: 21, color: _fg),
              ),
            ),
          ],
        ]),
        Expanded(
          child: _libTab == 1
              ? _dlView()
              : _mode == 1
              ? _rise(0, _collCarousel(order))
              : _mode == 2
                  ? GridView.builder(
                      key: ValueKey('cgrid$_cols'),
                      reverse: true,
                      padding: EdgeInsets.fromLTRB(12, 6, 12, widget.bottomPad),
                      gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                        crossAxisCount: _cols,
                        mainAxisSpacing: 10,
                        crossAxisSpacing: 10,
                        childAspectRatio: const [0.55, 0.51, 0.47, 0.44][_cols - 2],
                      ),
                      itemCount: order.length,
                      itemBuilder: (_, k) => _rise(k, _collTile(order[k], dense: _cols >= 4)),
                    )
                  : ListView.builder(
                      reverse: true,
                      padding: EdgeInsets.fromLTRB(12, 6, 12, widget.bottomPad),
                      itemCount: order.length,
                      itemBuilder: (_, k) => _rise(k, _collRow(order[k])),
                    ),
        ),
      ],
    );
  }

  /// Video trong một bộ sưu tập, theo cách xem và thứ tự đã chọn.
  List<YtItem> _collItems(YtColl c) {
    final l = List<YtItem>.of(c.items);
    if (_csort == 1) {
      l.sort((a, b) =>
          foldVietnamese(a.title).compareTo(foldVietnamese(b.title)));
    }
    return l;
  }

  /// Bảng cách xem và sắp xếp của Thư viện (giống nút sắp xếp bên Tủ phim).
  Future<void> _collSheet() async {
    final inside = _inColl;
    int mode() => inside ? _imode : _mode;
    int cols() => inside ? _icols : _cols;
    Widget chip(StateSetter set, String label, bool on, VoidCallback f) =>
        GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: () {
            set(f);
            setState(() {});
            _savePrefs();
          },
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 200),
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
            decoration: on
                ? LuxDecoration(black: true, dark: _ytDark, depth: 2, shadow: false)
                : BoxDecoration(
                    borderRadius: BorderRadius.circular(99),
                    color: _chip,
                    border: Border.all(color: _subc.withValues(alpha: 0.45)),
                  ),
            child: Text(label,
                style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w800,
                    color: on ? Lux.goldOnBlack : _fg)),
          ),
        );
    Widget group(String title, List<Widget> chips) => Padding(
          padding: const EdgeInsets.only(bottom: 12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(title,
                  style: TextStyle(
                      fontSize: 12, fontWeight: FontWeight.w800, color: _subc)),
              const SizedBox(height: 6),
              Wrap(spacing: 8, runSpacing: 8, children: chips),
            ],
          ),
        );
    await showModalBottomSheet<void>(
      context: context,
      backgroundColor: Colors.transparent,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, set) => SafeArea(
          child: Container(
            margin: const EdgeInsets.all(12),
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 4),
            decoration: BoxDecoration(
              color: _ytDark ? const Color(0xFF212121) : Colors.white,
              borderRadius: BorderRadius.circular(22),
              boxShadow: const [BoxShadow(color: Colors.black38, blurRadius: 18)],
            ),
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  group(inside ? 'Cách xem trong bộ sưu tập' : 'Cách xem danh sách bộ sưu tập', [
                    for (final m in const [0, 1, 2])
                      chip(
                          set,
                          const ['Danh sách', 'Bìa vuốt ngang', 'Lưới bìa'][m],
                          mode() == m,
                          () => inside ? _imode = m : _mode = m),
                  ]),
                  if (mode() == 2)
                    group('Số cột', [
                      for (final c in const [2, 3, 4, 5])
                        chip(set, '$c cột', cols() == c, () => inside ? _icols = c : _cols = c),
                    ]),
                  group('Sắp xếp', [
                    chip(set, 'Mới thêm', _csort == 0, () => _csort = 0),
                    chip(set, 'Tên A-Z', _csort == 1, () => _csort = 1),
                  ]),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  /// Bìa vuốt ngang: mỗi video một ảnh lớn, ảnh ở giữa to nhất.
  Widget _carousel(YtColl cur, List<YtItem> items) {
    return LayoutBuilder(builder: (ctx, bc) {
    final sz = _portraitSize(bc);
    return Padding(
      padding: EdgeInsets.only(bottom: widget.bottomPad - 6, top: 8),
      child: PageView.builder(
        key: ValueKey('ycar$_collIdx${items.length}'),
        controller: _vpage,
        itemCount: items.length,
        itemBuilder: (_, i) {
          final it = items[i];
          return AnimatedBuilder(
            animation: _vpage,
            builder: (_, child) {
              var d = i.toDouble();
              if (_vpage.positions.length == 1 && _vpage.position.haveDimensions) {
                d = ((_vpage.page ?? 0) - i).abs();
              }
              final t = (1 - d * 0.18).clamp(0.74, 1.0).toDouble();
              return Center(
                child: Transform.scale(
                  scale: t,
                  child: Opacity(
                      opacity: (1 - d * 0.4).clamp(0.45, 1.0).toDouble(),
                      child: child),
                ),
              );
            },
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: () => _open(it),
              onLongPress: () => _itemMenu(cur, it),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 6),
                child: Center(
                  child: _raised(Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      ClipRRect(
                        borderRadius: BorderRadius.circular(9),
                        child: SizedBox(width: sz.width, height: sz.height, child: _img(it, hi: true)),
                      ),
                      const SizedBox(height: 8),
                      SizedBox(
                        width: sz.width,
                        child: Text(it.title.isEmpty ? it.id : it.title,
                            maxLines: 2,
                            textAlign: TextAlign.center,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                                fontSize: 13, height: 1.25, fontWeight: FontWeight.w700, color: _fg)),
                      ),
                    ],
                  ), pad: 8, radius: 14),
                ),
              ),
            ),
          );
        },
      ),
    );
    });
  }

  /// Video trong một bộ sưu tập.
  Widget _collView() {
    final cur = lib.colls[_collIdx];
    final items = _collItems(cur);
    return Column(
      children: [
        // Đầu bộ sưu tập: quay lại danh sách, tên, nút cách xem và sắp xếp.
        Row(children: [
          GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: () => setState(() => _inColl = false),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(14, 10, 10, 10),
              child: PhosphorIcon(PhosphorIconsDuotone.arrowLeft, size: 21, color: _fg),
            ),
          ),
          Expanded(
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onLongPress: () => _collMenu(cur),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(cur.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                          fontSize: 16, fontWeight: FontWeight.w700, color: _fg)),
                  Text('${cur.items.length} video',
                      style: TextStyle(fontSize: 12, color: _subc)),
                ],
              ),
            ),
          ),
          if (_imode != 0 && cur.items.isNotEmpty)
            _headIcon(PhosphorIconsDuotone.images, 'Đổi ảnh bìa hàng loạt', () => _batchItems(cur)),
          GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: _collSheet,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(8, 10, 14, 10),
              child: PhosphorIcon(PhosphorIconsDuotone.sortAscending, size: 21, color: _fg),
            ),
          ),
        ]),
        Expanded(
          child: cur.items.isEmpty
              ? Center(
                  child: Padding(
                    padding: EdgeInsets.only(bottom: widget.bottomPad),
                    child: Text('Chưa có video. Mở một video rồi bấm Lưu.',
                        textAlign: TextAlign.center, style: TextStyle(color: _subc)),
                  ),
                )
              : _imode == 1
                  ? _rise(0, _carousel(cur, items))
                  : _imode == 2
                      ? GridView.builder(
                          key: ValueKey('ygrid$_icols'),
                          // Mục đầu nằm sát đáy, mọc dần lên trên: dễ dùng một tay.
                          reverse: true,
                          padding: EdgeInsets.fromLTRB(12, 6, 12, widget.bottomPad),
                          gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                            crossAxisCount: _icols,
                            mainAxisSpacing: 10,
                            crossAxisSpacing: 10,
                            childAspectRatio: const [0.55, 0.51, 0.47, 0.44][_icols - 2],
                          ),
                          itemCount: items.length,
                          itemBuilder: (_, i) =>
                              _rise(i, _card(cur, items[i], small: true, dense: _icols >= 4)),
                        )
                      : ListView.builder(
                          reverse: true,
                          padding: EdgeInsets.fromLTRB(12, 6, 12, widget.bottomPad),
                          itemCount: items.length,
                          itemBuilder: (_, i) => _rise(i, _row(cur, items[i])),
                        ),
        ),
      ],
    );
  }

  /// Danh sách gọn như dạng bìa sách bên Tủ phim: khung nhỏ, ảnh 16:9 thấp, tên hai dòng.
  Widget _row(YtColl coll, YtItem it) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () => _open(it),
        onLongPress: () => _itemMenu(coll, it),
        child: Container(
          padding: const EdgeInsets.fromLTRB(6, 6, 2, 6),
          decoration: BoxDecoration(
            color: _chip,
            borderRadius: BorderRadius.circular(14),
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              ClipRRect(
                borderRadius: BorderRadius.circular(9),
                child: SizedBox(width: 92, height: 52, child: _img(it)),
              ),
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(10, 0, 0, 0),
                  child: Text(it.title.isEmpty ? it.id : it.title,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                          fontSize: 13,
                          height: 1.25,
                          fontWeight: FontWeight.w600,
                          color: _fg)),
                ),
              ),
              GestureDetector(
                onTap: () => _itemMenu(coll, it),
                behavior: HitTestBehavior.opaque,
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 8),
                  child: PhosphorIcon(PhosphorIconsDuotone.dotsThreeVertical, size: 20, color: _fg),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  /// Thẻ video: lớn (tràn ngang như trang chủ YouTube điện thoại) hoặc nhỏ trong lưới.
  Widget _card(YtColl coll, YtItem it, {bool small = false, bool dense = false}) {
    final title = Text(it.title.isEmpty ? it.id : it.title,
        maxLines: 2,
        overflow: TextOverflow.ellipsis,
        style: TextStyle(
            fontSize: dense ? 10.5 : (small ? 12 : 14),
            height: 1.25,
            fontWeight: FontWeight.w500,
            color: _fg));
    final more = GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: () => _itemMenu(coll, it),
      child: Padding(
        padding: EdgeInsets.fromLTRB(dense ? 2 : 6, 0, 0, 0),
        child: PhosphorIcon(PhosphorIconsDuotone.dotsThreeVertical, size: dense ? 14 : (small ? 16 : 20), color: _fg),
      ),
    );
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: () => _open(it),
      onLongPress: () => _itemMenu(coll, it),
      child: small
          ? _raised(Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                ClipRRect(
                  borderRadius: BorderRadius.circular(6),
                  child: AspectRatio(aspectRatio: 2 / 3, child: _img(it, hi: true)),
                ),
                const SizedBox(height: 6),
                Expanded(
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [Expanded(child: title), more],
                  ),
                ),
              ],
            ), pad: dense ? 4 : 5)
          : Padding(
              padding: const EdgeInsets.only(bottom: 16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  AspectRatio(aspectRatio: 16 / 9, child: _img(it, hi: true)),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(12, 10, 8, 0),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [Expanded(child: title), more],
                    ),
                  ),
                ],
              ),
            ),
    );
  }

  void _itemMenu(YtColl coll, YtItem it) {
    showNeoMenu(context, [
      NeoMenuItem('Xem', PhosphorIconsDuotone.play, () => _open(it)),
      NeoMenuItem('Tải xuống', PhosphorIconsDuotone.downloadSimple,
          () => YtTools.download(context, it.id, it.title)),
      NeoMenuItem('Đến kênh', PhosphorIconsDuotone.userCircle,
          () => openYtChannel(context, url: it.url)),
      NeoMenuItem('Xóa khỏi bộ sưu tập', PhosphorIconsDuotone.trash, () {
        coll.items.remove(it);
        dropCoverImage(it.cover);
        lib.changed();
      }, color: Colors.redAccent),
    ]);
  }

  /// Xóa file ảnh bìa riêng cũ (nếu là ảnh từ máy) khi đổi sang bìa khác.
  void _dropCoverFile(YtColl c) {
    if (!c.cover.startsWith('f:')) return;
    try {
      final f = File(c.cover.substring(2));
      if (f.existsSync()) f.deleteSync();
    } catch (_) {}
  }

  Future<void> _coverFromDevice(YtColl c) async {
    final res = await FilePicker.platform.pickFiles(type: FileType.image, compressionQuality: 0);
    final src = res?.files.single.path;
    if (src == null) return;
    try {
      final docs = await getApplicationDocumentsDirectory();
      final dir = Directory('${docs.path}/yt_cov');
      if (!dir.existsSync()) dir.createSync(recursive: true);
      final dot = src.lastIndexOf('.');
      final ext = dot > src.lastIndexOf('/') ? src.substring(dot) : '.jpg';
      final dest = '${dir.path}/${DateTime.now().millisecondsSinceEpoch}$ext';
      await File(src).copy(dest);
      _dropCoverFile(c);
      c.cover = 'f:$dest';
      lib.changed();
      if (mounted) setState(() {});
    } catch (_) {
      if (mounted) showToast(context, 'Không đặt được ảnh bìa này.');
    }
  }

  Future<void> _coverFromVideo(YtColl c) async {
    final id = await showModalBottomSheet<String>(
      context: context,
      backgroundColor: _bg,
      isScrollControlled: true,
      builder: (ctx) => SafeArea(
        child: ConstrainedBox(
          constraints: BoxConstraints(maxHeight: MediaQuery.of(ctx).size.height * 0.7),
          child: GridView.builder(
            padding: const EdgeInsets.all(12),
            gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                crossAxisCount: 2,
                mainAxisSpacing: 10,
                crossAxisSpacing: 10,
                childAspectRatio: 16 / 9),
            itemCount: c.items.length,
            itemBuilder: (_, i) => GestureDetector(
              onTap: () => Navigator.pop(ctx, c.items[i].id),
              child: ClipRRect(
                  borderRadius: BorderRadius.circular(10), child: _img(c.items[i])),
            ),
          ),
        ),
      ),
    );
    if (id == null) return;
    _dropCoverFile(c);
    c.cover = 'v:$id';
    lib.changed();
    if (mounted) setState(() {});
  }

  Future<void> _coverTemplates(YtColl c) async {
    final r = await showCoverPicker(context,
        original: c.items.isEmpty ? null : _img(c.items.first),
        images: _collImages(c),
        aspect: 2 / 3,
        current: c.cover);
    if (r == null || !mounted) return;
    if (r == 'import') {
      await _coverFromDevice(c);
      return;
    }
    _dropCoverFile(c);
    c.cover = r;
    lib.changed();
    if (mounted) setState(() {});
  }

  /// Đổi bìa nhiều bộ sưu tập một lượt (bộ "Xem sau" đầu tiên không đổi bìa).
  Future<void> _batchColls() => showBatchCover(context, folder: 'yt_cov', targets: [
        for (final i in _collOrder())
          if (i != 0)
            CoverTarget(
              name: lib.colls[i].name,
              preview: () => _collPic(lib.colls[i], false),
              original: lib.colls[i].items.isEmpty ? null : () => _img(lib.colls[i].items.first),
              images: () => _collImages(lib.colls[i]),
              apply: _coverSetter(lib.colls[i]),
            ),
      ]);

  Future<void> Function(String) _coverSetter(YtColl c) => (cover) async {
        _dropCoverFile(c);
        c.cover = cover;
        lib.changed();
      };

  /// Đổi bìa nhiều video trong một bộ một lượt.
  Future<void> _batchItems(YtColl c) => showBatchCover(context, folder: 'yt_cov', targets: [
        for (final it in _collItems(c))
          CoverTarget(
            name: it.title.isEmpty ? it.id : it.title,
            preview: () => _img(it),
            original: () => _thumbImg(it),
            apply: (cover) async {
              dropCoverImage(it.cover);
              it.cover = cover;
              lib.changed();
            },
          ),
      ]);

  void _coverMenu(YtColl c) {
    showNeoMenu(context, [
      NeoMenuItem('Mẫu ảnh bìa', PhosphorIconsDuotone.sparkle, () => _coverTemplates(c)),
      NeoMenuItem('Ảnh từ máy', PhosphorIconsDuotone.images, () => _coverFromDevice(c)),
      if (c.items.isNotEmpty)
        NeoMenuItem('Ảnh của một video trong bộ', PhosphorIconsDuotone.filmReel,
            () => _coverFromVideo(c)),
      if (c.cover.isNotEmpty)
        NeoMenuItem('Về bìa mặc định', PhosphorIconsDuotone.arrowCounterClockwise, () {
          _dropCoverFile(c);
          c.cover = '';
          lib.changed();
          if (mounted) setState(() {});
        }),
    ]);
  }

  void _collMenu(YtColl c) {
    showNeoMenu(context, [
      // Bộ "Xem sau" (bộ đầu tiên) không đổi ảnh bìa.
      if (!identical(c, lib.colls.first))
        NeoMenuItem('Đổi ảnh bìa', PhosphorIconsDuotone.image, () => _coverMenu(c)),
      NeoMenuItem('Đổi tên', PhosphorIconsDuotone.pencilSimple, () async {
        final n = await _askName('Đổi tên', c.name);
        if (n != null && n.isNotEmpty) {
          c.name = n;
          lib.changed();
        }
      }),
      if (lib.colls.length > 1)
        NeoMenuItem('Xóa bộ sưu tập', PhosphorIconsDuotone.trash, () {
          lib.colls.remove(c);
          _collIdx = 0;
          _inColl = false;
          lib.changed();
        }, color: Colors.redAccent),
    ]);
  }

  Future<String?> _askName(String title, [String initial = '']) {
    final ctl = TextEditingController(text: initial);
    return showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(title),
        content: TextField(
          controller: ctl,
          autofocus: true,
          decoration: const InputDecoration(hintText: 'Tên bộ sưu tập'),
          onSubmitted: (v) => Navigator.pop(ctx, v.trim()),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Hủy')),
          TextButton(
              onPressed: () => Navigator.pop(ctx, ctl.text.trim()),
              child: const Text('Lưu')),
        ],
      ),
    );
  }
}
