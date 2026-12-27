import 'dart:async';

import 'package:flutter/gestures.dart' show DragStartBehavior;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:phosphor_flutter/phosphor_flutter.dart';

import '../../../core/app_settings.dart';
import '../../../core/theme/lux.dart';
import '../../../core/toast.dart';
import '../../../core/widgets/cat_route.dart';
import '../../../core/widgets/floating_nav.dart';
import '../../../core/widgets/glass.dart';
import '../../../core/widgets/lux_widgets.dart';
import '../../../core/widgets/pane_look.dart';
import '../../web/web_state.dart';
import 'yt_account.dart';
import 'yt_channel_api.dart';
import 'yt_library.dart';
import 'yt_library_page.dart';
import 'yt_login_page.dart';
import 'yt_native_player.dart';
import 'yt_player.dart';
import 'yt_shorts.dart';
import 'yt_tools.dart';

part 'yt_channel.dart';

const Color _live = Color(0xFFFF2D2D);
PaneLook get _look => PaneLook.youtube;
Color get _gold => _look.accent;
Color get _card => _look.field;
Color get _dim => _look.dim;
Color get _text => _look.text;

/// Mặt chip trên nền đen: đang chọn là đen bóng viền vàng, còn lại ô tối viền vàng mảnh.
Decoration _chipFace(bool on) => on
    ? const LuxDecoration(black: true, dark: true, depth: 2, shadow: false)
    : BoxDecoration(
        color: _card,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: Lux.thread.withValues(alpha: _look.dark ? 0.35 : 0.7)));

/// Giao diện của mục YouTube (sáng / tối theo lựa chọn riêng trong nút cài đặt cạnh ô tìm).
ThemeData _theme() => _look.theme();

String _time(int seconds) {
  if (seconds < 0) seconds = 0;
  final h = seconds ~/ 3600;
  final m = seconds % 3600 ~/ 60;
  final s = '${seconds % 60}'.padLeft(2, '0');
  return h > 0 ? '$h:${'$m'.padLeft(2, '0')}:$s' : '$m:$s';
}

String _count(int n) {
  if (n < 0) return '';
  String short(double v, String unit) =>
      '${v >= 100 ? v.round() : v.toStringAsFixed(1).replaceAll('.0', '')}$unit';
  if (n >= 1000000000) return '${short(n / 1e9, ' T')} lượt xem';
  if (n >= 1000000) return '${short(n / 1e6, ' Tr')} lượt xem';
  if (n >= 1000) return '${short(n / 1e3, ' N')} lượt xem';
  return '$n lượt xem';
}

/// Ngày đăng: kết quả tìm cho sẵn chữ ("2 ngày trước"), trang xem cho ngày dạng ISO.
String _when(String date) {
  final d = DateTime.tryParse(date);
  if (d == null) return _viAgo(date);
  final l = d.toLocal();
  return '${l.day}/${l.month}/${l.year}';
}

/// Thư viện lấy dữ liệu YouTube bằng tiếng Anh ("2 days ago", "1 mo ago"): đổi sang tiếng Việt.
String _viAgo(String s) {
  // "mo" phải đứng trước để "month" không bị hiểu thành phút.
  final m = RegExp(r'(\d+)\s*(mo|[smhdwy])[a-z]*\s+ago').firstMatch(s);
  if (m == null) return s;
  const unit = {
    's': 'giây',
    'm': 'phút',
    'h': 'giờ',
    'd': 'ngày',
    'w': 'tuần',
    'mo': 'tháng',
    'y': 'năm',
  };
  final head = s.startsWith('Streamed') ? 'Đã phát trực tiếp ' : '';
  return '$head${m[1]} ${unit[m[2]]} trước';
}

String _line(YtVideo v) => [v.uploader, _count(v.views), _when(v.date)].where((s) => s.isNotEmpty).join(' · ');

Widget _picture(String url, {double? width, double? height}) {
  final empty = Container(
    width: width,
    height: height,
    color: _card,
    child: PhosphorIcon(PhosphorIconsDuotone.youtubeLogo, color: _dim),
  );
  if (url.isEmpty) return empty;
  return Image.network(
    url,
    width: width,
    height: height,
    fit: BoxFit.cover,
    gaplessPlayback: true,
    cacheWidth: 640,
    errorBuilder: (_, __, ___) => empty,
    frameBuilder: (_, child, frame, sync) => sync
        ? child
        : AnimatedOpacity(
            opacity: frame == null ? 0 : 1,
            duration: const Duration(milliseconds: 220),
            child: child,
          ),
  );
}

/// Mở trang xem. Đang mở sẵn thì chỉ đổi video.
void openYtVideo(BuildContext context, YtVideo v) {
  unawaited(NativeYt.i.open(v));
  showYtPlayer(context);
}

/// Phát một bộ / danh sách phát từ mục [index]: hết video thì tự sang video kế.
void openYtList(BuildContext context, List<YtVideo> list, int index) {
  if (list.isEmpty) return;
  unawaited(NativeYt.i.openList(list, index));
  showYtPlayer(context);
}

void showYtPlayer(BuildContext context) {
  if (NativeYt.i.fullOpen) return;
  NativeYt.i.fullOpen = true;
  NativeYt.i.overlay = Overlay.of(context, rootOverlay: true);
  // Đã mở trang xem thì lúc thu lại phải thấy khung nhỏ.
  NativeYt.i.miniHidden = 0;
  Navigator.of(context, rootNavigator: true).push(PageRouteBuilder<void>(
    opaque: false,
    transitionDuration: const Duration(milliseconds: 280),
    reverseTransitionDuration: const Duration(milliseconds: 220),
    pageBuilder: (_, __, ___) => const YtPlayerPage(),
    transitionsBuilder: (_, a, __, child) => SlideTransition(
      position: Tween<Offset>(begin: const Offset(0, 1), end: Offset.zero)
          .animate(CurvedAnimation(parent: a, curve: Curves.easeOutCubic, reverseCurve: Curves.easeInCubic)),
      child: child,
    ),
  ));
}

// ============================================================ Thanh ở dock

/// Ba nút chính của mục YouTube đặt trên dock (khung kính do dock chung vẽ): Trang chủ, Shorts, Tài khoản.
class YtNativeBar extends StatelessWidget {
  const YtNativeBar({super.key});

  @override
  Widget build(BuildContext context) {
    final yt = NativeYt.i;
    Widget item(String tip, Widget slot, VoidCallback onTap) => Expanded(
          child: Semantics(
            label: tip,
            button: true,
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: onTap,
              child: SizedBox(height: 44, child: Center(child: slot)),
            ),
          ),
        );
    return ListenableBuilder(
      listenable: Listenable.merge([yt, yt.view]),
      builder: (context, _) {
        final account = yt.view.value != 0 || (yt.query.isEmpty && yt.inLibraryFeed);
        final photo = yt.account == true ? (yt.profile?.photo ?? '') : '';
        return Row(
          children: [
            item('Trang chủ YouTube', LuxDockSlot(icon: PhosphorIconsDuotone.house, on: !account), yt.goHome),
            item('Shorts', const LuxDockSlot(icon: PhosphorIconsDuotone.lightning, on: false),
                () => openShorts(context, const [])),
            item(
              'Tài khoản',
              LuxDockSlot(
                icon: PhosphorIconsDuotone.userCircle,
                on: account,
                child: photo.isEmpty
                    ? null
                    : CircleAvatar(radius: 11, backgroundColor: _card, backgroundImage: NetworkImage(photo)),
              ),
              () {
                yt.view.value = 3;
                unawaited(yt.loadProfile());
                unawaited(yt.loadPlaylists());
              },
            ),
          ],
        );
      },
    );
  }
}

// ============================================================ Màn danh sách

class NativeYtScreen extends StatefulWidget {
  const NativeYtScreen({super.key, required this.bottomPad});
  final double bottomPad;

  static bool Function()? _leaveSearch;

  /// Nút Back của máy: bỏ ô tìm trước, rồi từ lịch sử / kết quả tìm về trang chủ.
  static bool handleBack() {
    if (_leaveSearch?.call() ?? false) return true;
    final yt = NativeYt.i;
    if (yt.view.value == 2 && (YtLibraryPage.back?.call() ?? false)) return true;
    // Trang con của Tài khoản thì về Tài khoản.
    if (yt.view.value == 1 || yt.view.value == 2) {
      yt.view.value = 3;
      return true;
    }
    if (yt.view.value == 0 && yt.query.isEmpty && yt.inLibraryFeed) {
      yt.setFeed(YtAccount.home);
      yt.view.value = 3;
      return true;
    }
    if (yt.view.value != 0 || yt.query.isNotEmpty || (yt.account == true && yt.feed != YtAccount.home)) {
      yt.goHome();
      return true;
    }
    return false;
  }

  @override
  State<NativeYtScreen> createState() => _NativeYtScreenState();
}

class _NativeYtScreenState extends State<NativeYtScreen> {
  final NativeYt yt = NativeYt.i;
  late final TextEditingController _q = TextEditingController(text: yt.query);
  final FocusNode _focus = FocusNode();
  final ScrollController _sc = ScrollController();
  List<String> _suggest = [];
  Timer? _debounce;

  @override
  void initState() {
    super.initState();
    unawaited(yt.load());
    unawaited(yt.checkAccount());
    unawaited(YtLibrary.instance.load());
    NativeYtScreen._leaveSearch = () {
      if (!_focus.hasFocus) return false;
      _focus.unfocus();
      return true;
    };
    yt.askSearch.addListener(_ask);
    yt.addListener(_sync);
    _sc.addListener(() {
      if (yt.view.value == 0 && _sc.position.pixels > _sc.position.maxScrollExtent - 700) yt.more();
    });
    _focus.addListener(() {
      if (mounted) setState(() {});
    });
  }

  @override
  void didUpdateWidget(NativeYtScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    // Quay lại mục này sau khi đăng nhập / đăng xuất ở tab khác thì danh sách đổi theo.
    unawaited(yt.checkAccount());
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    yt.overlay = Overlay.of(context, rootOverlay: true);
  }

  Future<void> _signIn() async {
    _focus.unfocus();
    yt.setSignInNotice('');
    final r = await Navigator.of(context, rootNavigator: true)
        .push<YtLoginResult>(MaterialPageRoute(builder: (_) => const YtLoginPage()));
    if (r != null && r.signedIn) {
      YtAccount.i.changed();
      if (mounted) showToast(context, 'Đã đăng nhập.');
      return;
    }
    // Không thành thì nói rõ (để người dùng chụp gửi lại), không để màn hình im lặng.
    final where = r?.lastPage ?? '';
    final why = r != null && r.rejected
        ? 'Google không cho đăng nhập trong app (báo trình duyệt không an toàn). App không lách được bước này.'
        : 'Chưa đăng nhập được.${where.isEmpty ? '' : ' Trang dừng ở: $where'}';
    yt.setSignInNotice(why);
    if (mounted && yt.account == true) showToast(context, why);
  }

  Future<void> _signOut() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (d) => Theme(
        data: _theme(),
        child: AlertDialog(
          backgroundColor: _look.card,
          title: const Text('Đăng xuất Google?'),
          content: const Text('Đăng xuất trong cả app, kể cả tab web và YouTube Music.'),
          actions: [
            TextButton(onPressed: () => Navigator.of(d).pop(false), child: const Text('Hủy')),
            TextButton(onPressed: () => Navigator.of(d).pop(true), child: const Text('Đăng xuất')),
          ],
        ),
      ),
    );
    if (ok != true) return;
    await YtAccount.i.signOut();
    if (mounted) showToast(context, 'Đã đăng xuất.');
  }

  /// Ảnh tài khoản; chưa đăng nhập thì là hình người.
  Widget _avatar(double r) {
    final photo = yt.profile?.photo ?? '';
    final signed = yt.account == true;
    if (signed && photo.isNotEmpty) {
      return CircleAvatar(radius: r, backgroundColor: _card, backgroundImage: NetworkImage(photo));
    }
    return PhosphorIcon(PhosphorIconsDuotone.userCircle,
        size: r * 2, color: signed ? _gold : _dim, duotoneSecondaryOpacity: signed ? 1 : 0.2);
  }

  void _pickFeed(String id) {
    if (_sc.hasClients) _sc.jumpTo(0);
    yt.setFeed(id);
  }

  void _openShorts(List<YtVideo> list, int start) {
    _focus.unfocus();
    openShorts(context, list, start: start);
  }

  @override
  void dispose() {
    _debounce?.cancel();
    NativeYtScreen._leaveSearch = null;
    yt.askSearch.removeListener(_ask);
    yt.removeListener(_sync);
    _q.dispose();
    _focus.dispose();
    _sc.dispose();
    super.dispose();
  }

  /// Bấm "Trang chủ" trên dock thì ô tìm cũng trống lại.
  String _seen = NativeYt.i.query;
  void _sync() {
    if (yt.query == _seen) return;
    _seen = yt.query;
    _q.text = yt.query;
    _suggest = [];
    if (_sc.hasClients) _sc.jumpTo(0);
  }

  void _ask() {
    // Ô tìm chỉ có ở trang chủ: đợi trang đó dựng xong rồi mới đặt con trỏ.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _q.selection = TextSelection(baseOffset: 0, extentOffset: _q.text.length);
      _focus.requestFocus();
    });
    WidgetsBinding.instance.scheduleFrame();
  }

  void _typed(String text) {
    _debounce?.cancel();
    if (text.trim().isEmpty) {
      setState(() => _suggest = []);
      return;
    }
    _debounce = Timer(const Duration(milliseconds: 250), () async {
      final r = await yt.suggest(text.trim());
      if (mounted && _q.text == text) setState(() => _suggest = r);
    });
  }

  void _search([String? text]) {
    if (text != null) _q.text = text;
    _debounce?.cancel();
    _focus.unfocus();
    setState(() => _suggest = []);
    unawaited(yt.search(_q.text));
  }

  @override
  Widget build(BuildContext context) {
    final look = _look;
    return Theme(
      data: _theme(),
      child: LookScope(
        look: look,
        child: Material(
        color: look.page,
        child: ListenableBuilder(
          listenable: Listenable.merge([yt, yt.view, AppSettings.instance]),
          builder: (context, _) {
            final mini = yt.current != null && !yt.shorts;
            final hidden = yt.miniHidden;
            final bottom = widget.bottomPad + (mini && hidden == 0 ? 70 : 8);
            return Stack(
              children: [
                Column(
                  children: [
                    if (yt.view.value == 0) _searchBox(),
                    Expanded(
                      child: _focus.hasFocus && yt.view.value == 0
                          ? _suggestions(bottom + MediaQuery.viewInsetsOf(context).bottom)
                          : _body(bottom),
                    ),
                  ],
                ),
                if (mini && hidden == 0)
                  Positioned(left: 8, right: 8, bottom: widget.bottomPad - 8, child: const _MiniSlide()),
                if (mini && hidden != 0)
                  Positioned(
                    left: hidden < 0 ? 0 : null,
                    right: hidden > 0 ? 0 : null,
                    bottom: widget.bottomPad - 8,
                    child: _MiniTab(side: hidden),
                  ),
              ],
            );
          },
        ),
      ),
      ),
    );
  }

  Widget _searchBox() => Padding(
        padding: const EdgeInsets.fromLTRB(12, 6, 12, 8),
        child: Row(
          children: [
            Expanded(child: _searchField()),
            const SizedBox(width: 8),
            Tooltip(
              message: 'Giao diện YouTube',
              child: LuxRoundButton(PhosphorIconsDuotone.gearSix,
                  size: 33, onTap: () => showLookSheet(context, youtube: true)),
            ),
          ],
        ),
      );

  Widget _searchField() => TextField(
        controller: _q,
        focusNode: _focus,
        textInputAction: TextInputAction.search,
        onChanged: _typed,
        onSubmitted: (_) => _search(),
        style: TextStyle(fontSize: 14.5, color: _text),
        cursorColor: _gold,
        decoration: InputDecoration(
          isDense: true,
          filled: true,
          fillColor: _card,
          hintText: 'Tìm trên YouTube',
          hintStyle: TextStyle(color: _dim, fontSize: 14.5),
          prefixIconConstraints: const BoxConstraints(minWidth: 40, minHeight: 36),
          suffixIconConstraints: const BoxConstraints(minWidth: 40, minHeight: 36),
          prefixIcon: _focus.hasFocus
              ? IconButton(
                  visualDensity: VisualDensity.compact,
                  onPressed: () => _focus.unfocus(),
                  icon: const PhosphorIcon(PhosphorIconsDuotone.arrowLeft, size: 19),
                )
              : PhosphorIcon(PhosphorIconsDuotone.youtubeLogo, size: 19, color: _gold),
          suffixIcon: yt.busy
              ? const Padding(
                  padding: EdgeInsets.all(10),
                  child: SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2)),
                )
              : IconButton(
                  visualDensity: VisualDensity.compact,
                  onPressed: _search,
                  icon: const PhosphorIcon(PhosphorIconsDuotone.magnifyingGlass, size: 19)),
          contentPadding: const EdgeInsets.symmetric(vertical: 9),
          border: _fieldBorder(),
          enabledBorder: _fieldBorder(),
          focusedBorder: _fieldBorder(),
        ),
      );

  OutlineInputBorder _fieldBorder() => OutlineInputBorder(
      borderRadius: BorderRadius.circular(28),
      borderSide: BorderSide(color: Lux.thread.withValues(alpha: _look.dark ? 0.3 : 0.75)));

  Widget _suggestions(double bottom) {
    final typing = _q.text.trim().isNotEmpty && _suggest.isNotEmpty;
    final list = typing ? _suggest : yt.recent;
    return _panel(bottom, (pad) => ListView(
      padding: EdgeInsets.only(bottom: pad),
      children: [
        for (final s in list)
          ListTile(
            dense: true,
            leading: PhosphorIcon(typing ? PhosphorIconsDuotone.magnifyingGlass : PhosphorIconsDuotone.clockCounterClockwise, color: _dim),
            title: Text(s, style: TextStyle(fontSize: 15.5, color: _text)),
            onTap: () => _search(s),
          ),
        if (!typing && yt.recent.isNotEmpty)
          TextButton(onPressed: yt.clearRecent, child: const Text('Xóa lịch sử tìm')),
      ],
    ));
  }

  /// Nền trong suốt: cả trang chữ nằm trong một khung lớn, ảnh nền lộ ra quanh mép.
  Widget _panel(double bottom, Widget Function(double pad) page) => _look.clear
      ? Framed(margin: EdgeInsets.fromLTRB(8, 0, 8, bottom), radius: 22, child: page(8))
      : page(bottom);

  Widget _body(double bottom) {
    if (yt.view.value == 1) return _history(bottom);
    if (yt.view.value == 2) return _panel(bottom, (pad) => YtLibraryPage(bottomPad: pad));
    if (yt.view.value == 3) return _account(bottom);
    final searching = yt.query.isNotEmpty;
    final list = searching ? yt.results : yt.home;
    final loading = searching ? yt.busy : yt.homeBusy;
    final onHome = yt.account != true || yt.feed == YtAccount.home;
    final resume = searching || !onHome
        ? const <YtVideo>[]
        : yt.history
            .where((v) => v.position > 10 && (v.duration <= 0 || v.position < v.duration - 15))
            .take(10)
            .toList();
    final head = <Widget>[
      if (!searching && yt.account == false) _signInCard(),
      if (!searching && yt.account != null) _feedChips(),
      if (resume.isNotEmpty) _resume(resume),
    ];
    // Dãy Shorts chen sau hai video đầu, như trang chủ YouTube.
    final shelf = searching || yt.shortShelf.isEmpty ? -1 : (list.length < 2 ? list.length : 2);
    return ListView.builder(
      controller: _sc,
      padding: EdgeInsets.only(bottom: bottom),
      itemCount: head.length + list.length + (shelf >= 0 ? 1 : 0) + 1,
      itemBuilder: (context, i) {
        if (i < head.length) return head[i];
        var k = i - head.length;
        if (shelf >= 0) {
          if (k == shelf) return _shortsShelf(yt.shortShelf);
          if (k > shelf) k--;
        }
        if (k < list.length) {
          return _Appear(
            order: k,
            child: _BigTile(
              v: list[k],
              onTap: () => openYtVideo(context, list[k]),
              onChannel: () => openYtChannel(context,
                  url: list[k].url, name: list[k].uploader, avatar: list[k].avatar),
            ),
          );
        }
        if (loading || yt.loadingMore) {
          return Padding(
            padding: EdgeInsets.all(32),
            child: Center(child: CircularProgressIndicator(strokeWidth: 2.5, color: _gold)),
          );
        }
        if (yt.listError.isNotEmpty) {
          return Framed(
            child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              children: [
                Text(yt.listError, textAlign: TextAlign.center, style: TextStyle(color: _dim, fontSize: 15)),
                const SizedBox(height: 12),
                LuxButton(
                  label: 'Thử lại',
                  icon: PhosphorIconsDuotone.arrowClockwise,
                  black: true,
                  onTap: () => searching ? yt.search(yt.query) : yt.loadHome(),
                ),
                if (!searching && yt.account == true)
                  TextButton(onPressed: _signIn, child: const Text('Đăng nhập lại')),
              ],
            ),
          ));
        }
        return const SizedBox(height: 24);
      },
    );
  }

  Widget _signInCard() => Padding(
        padding: const EdgeInsets.fromLTRB(10, 2, 10, 14),
        child: Container(
          padding: const EdgeInsets.fromLTRB(14, 10, 10, 10),
          decoration: BoxDecoration(
              color: _card,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: Lux.thread.withValues(alpha: 0.55))),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  PhosphorIcon(PhosphorIconsDuotone.userCircle, size: 28, color: _gold),
                  const SizedBox(width: 10),
                  const Expanded(
                    child: Text('Đăng nhập để xem đề xuất và kênh đăng ký của bạn',
                        style: TextStyle(fontSize: 13.5, height: 1.3)),
                  ),
                  const SizedBox(width: 8),
                  LuxButton(label: 'Đăng nhập', icon: PhosphorIconsDuotone.signIn, black: true, height: 38, onTap: _signIn),
                ],
              ),
              if (yt.signInNotice.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: Text(yt.signInNotice,
                      style: TextStyle(
                          fontSize: 12.5,
                          height: 1.35,
                          color: _look.dark ? const Color(0xFFFF8A80) : const Color(0xFFC62828))),
                ),
            ],
          ),
        ),
      );

  static const _library = [
    (YtAccount.history, 'Lịch sử'),
    (YtAccount.liked, 'Đã thích'),
    (YtAccount.watchLater, 'Xem sau'),
  ];

  Widget _chip(String label, bool on, VoidCallback onTap, {PhosphorDuotoneIconData? icon}) => Padding(
        padding: const EdgeInsets.only(right: 8, bottom: 3),
        child: GestureDetector(
          onTap: onTap,
          child: Container(
            height: 30,
            padding: const EdgeInsets.symmetric(horizontal: 12),
            decoration: _chipFace(on),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (icon != null) ...[
                  PhosphorIcon(icon, size: 15, color: on ? Lux.goldOnBlack : _gold),
                  const SizedBox(width: 4)
                ],
                Text(label,
                    style: TextStyle(
                        fontSize: 12.5, fontWeight: FontWeight.w700, color: on ? Lux.goldOnBlack : _text)),
              ],
            ),
          ),
        ),
      );

  /// Đã đăng nhập: chọn Đề xuất / Đăng ký. Đang xem danh sách của tài khoản thì là đầu trang có nút về.
  Widget _feedChips() {
    if (yt.account != true) return const SizedBox(height: 2);
    if (yt.inLibraryFeed) {
      return Framed(
        child: _pageHead(_feedTitle(yt.feed), back: () {
          yt.setFeed(YtAccount.home);
          yt.view.value = 3;
        }),
      );
    }
    return Padding(
      padding: const EdgeInsets.only(top: 2, bottom: 10),
      child: Align(
        alignment: Alignment.centerLeft,
        child: SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          padding: const EdgeInsets.symmetric(horizontal: 12),
          child: Row(children: [
            _chip('Đề xuất', yt.feed == YtAccount.home, () => _pickFeed(YtAccount.home)),
            _chip('Đăng ký', yt.feed == YtAccount.subscriptions, () => _pickFeed(YtAccount.subscriptions)),
          ]),
        ),
      ),
    );
  }

  String _feedTitle(String id) {
    for (final (feed, title) in _library) {
      if (feed == id) return title;
    }
    for (final p in yt.playlists) {
      if ('VL${p.id}' == id) return p.title;
    }
    return 'Danh sách phát';
  }

  // ---------------- Trang Tài khoản ----------------

  Widget _pageHead(String title, {VoidCallback? back, List<Widget> actions = const []}) => Padding(
        padding: const EdgeInsets.fromLTRB(4, 4, 6, 4),
        child: Row(
          children: [
            if (back != null)
              IconButton(
                  tooltip: 'Quay lại',
                  onPressed: back,
                  icon: const PhosphorIcon(PhosphorIconsDuotone.arrowLeft, size: 20))
            else
              const SizedBox(width: 10),
            Expanded(
                child: Text(title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w800))),
            ...actions,
          ],
        ),
      );

  Widget _account(double bottom) {
    final signed = yt.account == true;
    if (signed && !yt.playlistsAsked) {
      WidgetsBinding.instance.addPostFrameCallback((_) => unawaited(yt.loadPlaylists()));
    }
    final seen = yt.history.take(15).toList();
    return ListenableBuilder(
      listenable: YtLibrary.instance,
      builder: (context, _) {
        final colls = YtLibrary.instance.colls;
        return _panel(bottom, (pad) => ListView(
          padding: EdgeInsets.only(bottom: pad),
          children: [
            _pageHead('Tài khoản', actions: [
              IconButton(
                  tooltip: 'Tìm trên YouTube',
                  onPressed: () {
                    yt.view.value = 0;
                    yt.askSearch.value++;
                  },
                  icon: const PhosphorIcon(PhosphorIconsDuotone.magnifyingGlass, size: 20)),
              IconButton(
                  tooltip: 'Cài đặt',
                  onPressed: () => NavController.current?.onSettings?.call(),
                  icon: const PhosphorIcon(PhosphorIconsDuotone.gearSix, size: 20)),
            ]),
            if (signed) _profileRow() else if (yt.account == false) _signInCard(),
            if (seen.isNotEmpty) ...[
              Padding(
                padding: const EdgeInsets.fromLTRB(14, 4, 6, 2),
                child: Row(children: [
                  const Expanded(
                      child: Text('Đã xem gần đây', style: TextStyle(fontSize: 15.5, fontWeight: FontWeight.w800))),
                  TextButton(onPressed: () => yt.view.value = 1, child: const Text('Xem tất cả')),
                ]),
              ),
              _seenRow(seen),
            ],
            const Padding(
              padding: EdgeInsets.fromLTRB(14, 6, 14, 6),
              child: Text('Thư viện', style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800)),
            ),
            if (signed) ...[
              _libTile('Xem sau', 'Trên tài khoản YouTube', () => _openAccountList(YtAccount.watchLater),
                  icon: PhosphorIconsDuotone.clock),
              _libTile('Video đã thích', 'Trên tài khoản YouTube', () => _openAccountList(YtAccount.liked),
                  icon: PhosphorIconsDuotone.thumbsUp),
              _libTile('Lịch sử YouTube', 'Trên tài khoản YouTube', () => _openAccountList(YtAccount.history),
                  icon: PhosphorIconsDuotone.clockCounterClockwise),
              for (final p in yt.playlists)
                _libTile(p.title, p.sub.isEmpty ? 'Danh sách phát' : 'Danh sách phát · ${p.sub}',
                    () => _openAccountList('VL${p.id}'),
                    icon: PhosphorIconsDuotone.playlist, thumb: p.thumb),
            ],
            for (var i = 0; i < colls.length; i++)
              _libTile(colls[i].name, '${colls[i].items.length} video · bộ sưu tập trong app', () => _openColls(i),
                  icon: PhosphorIconsDuotone.playlist,
                  thumb: colls[i].items.isEmpty ? '' : colls[i].items.first.thumb),
            _libTile('Video đã tải xuống', 'Trong máy', () => _openColls(-1, tab: 1),
                icon: PhosphorIconsDuotone.downloadSimple),
            _libTile('Quản lý bộ sưu tập', 'Thêm, đổi bìa, đồng bộ, Karaoke', () => _openColls(-1),
                icon: PhosphorIconsDuotone.stackSimple),
          ],
        ));
      },
    );
  }

  /// Mở trang bộ sưu tập: [coll] là số bộ (-1 = danh sách bộ), [tab] 1 = video đã tải.
  void _openColls(int coll, {int tab = 0}) {
    YtLibraryPage.openAt = coll;
    YtLibraryPage.openTab = tab;
    YtLibraryPage.onExit = () => yt.view.value = 3;
    yt.view.value = 2;
  }

  void _openAccountList(String id) {
    if (yt.query.isNotEmpty) yt.goHome();
    _pickFeed(id);
    yt.view.value = 0;
  }

  Widget _profileRow() {
    final p = yt.profile;
    final failed = p == null && yt.profileError.isNotEmpty;
    return Padding(
      padding: const EdgeInsets.fromLTRB(14, 4, 8, 10),
      child: Row(
        children: [
          _avatar(24),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(p?.name ?? (failed ? 'Chưa đọc được tài khoản' : 'Đang đọc tài khoản...'),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontSize: 15.5, fontWeight: FontWeight.w800)),
                Text(p?.handle ?? yt.profileError,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontSize: 12.5, color: _dim)),
              ],
            ),
          ),
          TextButton(
              onPressed: failed ? _signIn : _signOut, child: Text(failed ? 'Đăng nhập lại' : 'Đăng xuất')),
        ],
      ),
    );
  }

  Widget _seenRow(List<YtVideo> list) => SizedBox(
        height: 122,
        child: ListView.separated(
          scrollDirection: Axis.horizontal,
          padding: const EdgeInsets.symmetric(horizontal: 14),
          itemCount: list.length,
          separatorBuilder: (_, __) => const SizedBox(width: 10),
          itemBuilder: (context, i) {
            final v = list[i];
            return GestureDetector(
              onTap: () => openYtVideo(context, v),
              child: SizedBox(
                width: 132,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    _Thumb(v: v, width: 132, height: 74),
                    const SizedBox(height: 5),
                    Text(v.title,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontSize: 12, height: 1.3)),
                  ],
                ),
              ),
            );
          },
        ),
      );

  Widget _libTile(String title, String sub, VoidCallback onTap,
          {required PhosphorDuotoneIconData icon, String thumb = ''}) =>
      InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 5),
          child: Row(
            children: [
              ClipRRect(
                borderRadius: BorderRadius.circular(9),
                child: thumb.isEmpty
                    ? Container(
                        width: 86,
                        height: 50,
                        color: _card,
                        alignment: Alignment.center,
                        child: PhosphorIcon(icon, size: 21, color: _gold))
                    : _picture(thumb, width: 86, height: 50),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w700)),
                    const SizedBox(height: 2),
                    Text(sub,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(fontSize: 12, color: _dim)),
                  ],
                ),
              ),
            ],
          ),
        ),
      );

  Widget _shortsShelf(List<YtVideo> list) => Framed(
        padding: const EdgeInsets.only(top: 10),
        child: Padding(
        padding: const EdgeInsets.only(bottom: 16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(14, 0, 14, 10),
              child: Row(children: [
                PhosphorIcon(PhosphorIconsDuotone.lightning, color: _gold, size: 22),
                const SizedBox(width: 4),
                const Text('Shorts', style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800)),
              ]),
            ),
            SizedBox(
              height: 248,
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.symmetric(horizontal: 12),
                itemCount: list.length,
                separatorBuilder: (_, __) => const SizedBox(width: 10),
                itemBuilder: (context, i) => GestureDetector(
                  onTap: () => _openShorts(list, i),
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(12),
                    child: SizedBox(
                      width: 140,
                      child: Stack(
                        fit: StackFit.expand,
                        children: [
                          _picture(list[i].thumb),
                          const DecoratedBox(
                            decoration: BoxDecoration(
                              gradient: LinearGradient(
                                  begin: Alignment.center,
                                  end: Alignment.bottomCenter,
                                  colors: [Colors.transparent, Color(0xCC000000)]),
                            ),
                          ),
                          Positioned(
                            left: 8,
                            right: 8,
                            bottom: 8,
                            child: Text(list[i].title,
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                    fontSize: 13, height: 1.25, fontWeight: FontWeight.w700, color: Colors.white)),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ));

  Widget _resume(List<YtVideo> list) => Framed(
        padding: const EdgeInsets.only(top: 6),
        child: Padding(
        padding: const EdgeInsets.only(bottom: 14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Padding(
              padding: EdgeInsets.fromLTRB(14, 4, 14, 8),
              child: Text('Xem tiếp', style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800)),
            ),
            SizedBox(
              height: 142,
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.symmetric(horizontal: 12),
                itemCount: list.length,
                separatorBuilder: (_, __) => const SizedBox(width: 10),
                itemBuilder: (context, i) {
                  final v = list[i];
                  return GestureDetector(
                    onTap: () => openYtVideo(context, v),
                    child: SizedBox(
                      width: 160,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          _Thumb(v: v, width: 160, height: 90),
                          const SizedBox(height: 6),
                          Text(v.title,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(fontSize: 13, height: 1.3)),
                        ],
                      ),
                    ),
                  );
                },
              ),
            ),
          ],
        ),
      ));

  Widget _history(double bottom) {
    final head = _pageHead('Đã xem', back: () => yt.view.value = 3, actions: [
      if (yt.history.isNotEmpty) TextButton(onPressed: yt.clearHistory, child: const Text('Xóa hết')),
    ]);
    if (yt.history.isEmpty) {
      return _panel(
          bottom,
          (_) => Column(children: [
                head,
                Expanded(child: Center(child: Text('Chưa xem video nào.', style: TextStyle(color: _dim)))),
              ]));
    }
    return _panel(bottom, (pad) => ListView.builder(
      padding: EdgeInsets.only(bottom: pad),
      itemCount: yt.history.length + 1,
      itemBuilder: (context, i) {
        if (i == 0) return head;
        final v = yt.history[i - 1];
        return Dismissible(
          key: ValueKey(v.url),
          onDismissed: (_) => yt.removeHistory(v),
          child: _SmallTile(v: v, onTap: () => openYtVideo(context, v)),
        );
      },
    ));
  }
}

/// Hiện dần lần lượt những mục đầu danh sách, mục cuộn tới sau thì hiện luôn.
class _Appear extends StatelessWidget {
  const _Appear({required this.order, required this.child});
  final int order;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    if (order > 4) return child;
    final start = order * 0.12;
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: 1),
      duration: const Duration(milliseconds: 480),
      curve: Interval(start, 1, curve: Curves.easeOutCubic),
      child: child,
      builder: (_, t, c) => Opacity(
        opacity: t,
        child: Transform.translate(offset: Offset(0, 18 * (1 - t)), child: c),
      ),
    );
  }
}

/// Ảnh 16:9 kèm thời lượng và vạch đã xem.
class _Thumb extends StatelessWidget {
  const _Thumb({required this.v, this.width, this.height, this.radius = 10});
  final YtVideo v;
  final double? width;
  final double? height;
  final double radius;

  @override
  Widget build(BuildContext context) {
    final seen = v.position > 0 && v.duration > 0 ? (v.position / v.duration).clamp(0.0, 1.0) : 0.0;
    return ClipRRect(
      borderRadius: BorderRadius.circular(radius),
      child: SizedBox(
        width: width,
        height: height,
        child: Stack(
          fit: StackFit.expand,
          children: [
            _picture(v.thumb),
            Positioned(
              right: 6,
              bottom: 6,
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 2),
                decoration: BoxDecoration(
                  color: v.live ? _live : Colors.black.withValues(alpha: 0.8),
                  borderRadius: BorderRadius.circular(4),
                ),
                child: Text(v.live ? 'TRỰC TIẾP' : _time(v.duration),
                    style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700, color: Colors.white)),
              ),
            ),
            if (seen > 0)
              Align(
                alignment: Alignment.bottomLeft,
                child: FractionallySizedBox(widthFactor: seen, child: Container(height: 3, color: Lux.goldOnBlack)),
              ),
          ],
        ),
      ),
    );
  }
}

class _BigTile extends StatelessWidget {
  const _BigTile({required this.v, required this.onTap, this.onChannel});
  final YtVideo v;
  final VoidCallback onTap;

  /// Bấm ảnh kênh thì sang trang kênh.
  final VoidCallback? onChannel;

  @override
  Widget build(BuildContext context) => Framed(
        child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: _look.clear ? const EdgeInsets.fromLTRB(8, 8, 8, 10) : const EdgeInsets.fromLTRB(10, 0, 10, 16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              AspectRatio(aspectRatio: 16 / 9, child: _Thumb(v: v, radius: 12)),
              const SizedBox(height: 9),
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  GestureDetector(
                    onTap: onChannel,
                    child: ClipOval(child: _picture(v.avatar, width: 36, height: 36)),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(v.title,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(fontSize: 15, height: 1.3, fontWeight: FontWeight.w600)),
                        const SizedBox(height: 3),
                        Text(_line(v),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(fontSize: 12.5, color: _dim)),
                      ],
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ));
}

class _SmallTile extends StatelessWidget {
  const _SmallTile({required this.v, required this.onTap});
  final YtVideo v;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Framed(
        margin: const EdgeInsets.fromLTRB(8, 0, 8, 6),
        child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: _look.clear ? const EdgeInsets.all(8) : const EdgeInsets.fromLTRB(12, 6, 12, 6),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _Thumb(v: v, width: 150, height: 84, radius: 8),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(v.title,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontSize: 14, height: 1.3)),
                    const SizedBox(height: 4),
                    Text(_line(v),
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(fontSize: 12, color: _dim)),
                  ],
                ),
              ),
            ],
          ),
        ),
      ));
}

// ============================================================ Khung phát nhỏ

/// Hình video (hoặc ảnh bìa khi chưa có hình / đang chỉ nghe).
class _Screen extends StatelessWidget {
  const _Screen();

  @override
  Widget build(BuildContext context) {
    final yt = NativeYt.i;
    return ListenableBuilder(
      listenable: yt,
      builder: (_, __) {
        final id = yt.textureId;
        final video = id != null && !yt.audioOnly;
        return Stack(
          fit: StackFit.expand,
          children: [
            const ColoredBox(color: Colors.black),
            if (video)
              Center(child: AspectRatio(aspectRatio: yt.videoW / yt.videoH, child: Texture(textureId: id))),
            AnimatedOpacity(
              opacity: video && yt.firstFrame ? 0 : 1,
              duration: const Duration(milliseconds: 180),
              child: IgnorePointer(child: _picture(yt.current?.thumb ?? '')),
            ),
          ],
        );
      },
    );
  }
}

/// Khung phát nhỏ gạt ngang được: kéo quá một phần tư (hoặc vuốt nhanh) thì giấu sang mép đó.
class _MiniSlide extends StatefulWidget {
  const _MiniSlide();

  @override
  State<_MiniSlide> createState() => _MiniSlideState();
}

class _MiniSlideState extends State<_MiniSlide> with SingleTickerProviderStateMixin {
  late final AnimationController _x = AnimationController.unbounded(vsync: this);
  double _width = 360;

  @override
  void initState() {
    super.initState();
    final from = NativeYt.i.miniEnter;
    if (from != 0) {
      NativeYt.i.miniEnter = 0;
      _x.value = from * 420.0;
      _x.animateTo(0, duration: const Duration(milliseconds: 220), curve: Curves.easeOutCubic);
    }
  }

  @override
  void dispose() {
    _x.dispose();
    super.dispose();
  }

  Future<void> _end(DragEndDetails d) async {
    final speed = d.primaryVelocity ?? 0;
    final x = _x.value;
    // Vuốt nhanh thì tính theo hướng vuốt, dù ngón tay mới đi được một đoạn ngắn.
    final fling = speed.abs() > 500 && (x == 0 || speed.sign == x.sign);
    if (!fling && x.abs() < _width * 0.25) {
      await _x.animateTo(0, duration: const Duration(milliseconds: 180), curve: Curves.easeOutCubic);
      return;
    }
    final side = (fling ? speed : x) > 0 ? 1 : -1;
    await _x.animateTo(side * (_width + 16), duration: const Duration(milliseconds: 160), curve: Curves.easeOut);
    if (mounted) NativeYt.i.hideMini(side);
  }

  @override
  Widget build(BuildContext context) => LayoutBuilder(
        builder: (context, box) {
          _width = box.maxWidth;
          return GestureDetector(
            // Tính cả đoạn đầu của cú vuốt, không bỏ mất khoảng nhận dạng.
            dragStartBehavior: DragStartBehavior.down,
            onHorizontalDragStart: (_) => _x.stop(),
            onHorizontalDragUpdate: (d) => _x.value += d.primaryDelta ?? 0,
            onHorizontalDragEnd: _end,
            child: AnimatedBuilder(
              animation: _x,
              // Khung tự nghe trình phát: đổi bài hay tạm dừng vẫn vẽ lại đúng.
              child: ListenableBuilder(
                  listenable: Listenable.merge([NativeYt.i, AppSettings.instance]), builder: (_, __) => _Mini()),
              builder: (_, child) => Transform.translate(offset: Offset(_x.value, 0), child: child),
            ),
          );
        },
      );
}

/// Thanh mũi tên ở mép màn hình khi khung nhỏ đã được giấu: bấm hoặc kéo vào để mở lại.
class _MiniTab extends StatelessWidget {
  const _MiniTab({required this.side});

  /// -1 mép trái, 1 mép phải.
  final int side;

  @override
  Widget build(BuildContext context) {
    final right = side > 0;
    const r = Radius.circular(16);
    return Semantics(
      label: 'Hiện khung phát nhỏ',
      button: true,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: NativeYt.i.showMini,
        onHorizontalDragEnd: (d) {
          if ((d.primaryVelocity ?? 0) * side < 0) NativeYt.i.showMini();
        },
        child: Container(
          width: 32,
          height: 62,
          decoration: BoxDecoration(
            color: _card,
            borderRadius: right ? const BorderRadius.horizontal(left: r) : const BorderRadius.horizontal(right: r),
            border: Border.all(color: Lux.thread.withValues(alpha: 0.6)),
          ),
          child: PhosphorIcon(right ? PhosphorIconsDuotone.caretLeft : PhosphorIconsDuotone.caretRight,
              size: 28, color: _text),
        ),
      ),
    );
  }
}

class _Mini extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final yt = NativeYt.i;
    final v = yt.current;
    if (v == null) return const SizedBox.shrink();
    return GestureDetector(
      onTap: () => showYtPlayer(context),
      onVerticalDragEnd: (d) {
        if ((d.primaryVelocity ?? 0) < -200) showYtPlayer(context);
      },
      child: Container(
        height: 62,
        clipBehavior: Clip.antiAlias,
        decoration: BoxDecoration(
            color: _look.card,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: Lux.thread.withValues(alpha: 0.5))),
        child: Stack(
          children: [
            Row(
              children: [
                const SizedBox(width: 110, height: 62, child: _Screen()),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(v.title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w700)),
                      Text(yt.playError.isNotEmpty ? 'Không phát được' : v.uploader,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(fontSize: 12, color: _dim)),
                    ],
                  ),
                ),
                IconButton(
                  onPressed: yt.playError.isNotEmpty ? yt.retry : yt.toggle,
                  icon: yt.opening
                      ? const SizedBox(width: 22, height: 22, child: CircularProgressIndicator(strokeWidth: 2))
                      : PhosphorIcon(
                          yt.playError.isNotEmpty
                              ? PhosphorIconsDuotone.arrowClockwise
                              : (yt.playing ? PhosphorIconsDuotone.pause : PhosphorIconsDuotone.play),
                          size: 30),
                ),
                IconButton(onPressed: yt.close, icon: const PhosphorIcon(PhosphorIconsDuotone.x, size: 26)),
              ],
            ),
            Positioned(
              left: 0,
              right: 0,
              bottom: 0,
              child: ValueListenableBuilder<int>(
                valueListenable: yt.position,
                builder: (_, p, __) => LinearProgressIndicator(
                  value: yt.duration > 0 ? (p / yt.duration).clamp(0.0, 1.0) : 0,
                  minHeight: 2,
                  color: _gold,
                  backgroundColor: Colors.transparent,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ============================================================ Trang xem

class YtPlayerPage extends StatefulWidget {
  const YtPlayerPage({super.key});

  @override
  State<YtPlayerPage> createState() => _YtPlayerPageState();
}

class _YtPlayerPageState extends State<YtPlayerPage> {
  final NativeYt yt = NativeYt.i;
  final ScrollController _sc = ScrollController();
  bool _controls = true;
  bool _fs = false;
  double _drag = 0;
  bool _dragging = false;
  int? _scrub;
  String _jump = '';
  Timer? _hide;
  Timer? _jumpT;
  String _url = '';

  @override
  void initState() {
    super.initState();
    _url = yt.current?.url ?? '';
    yt.addListener(_changed);
    _armHide();
  }

  @override
  void dispose() {
    yt.removeListener(_changed);
    yt.fullOpen = false;
    _hide?.cancel();
    _jumpT?.cancel();
    _sc.dispose();
    if (_fs) _restoreSystem();
    super.dispose();
  }

  void _changed() {
    if (!mounted) return;
    if (yt.current == null) {
      Navigator.of(context).maybePop();
      return;
    }
    if (yt.current!.url != _url) {
      _url = yt.current!.url;
      if (_sc.hasClients) _sc.jumpTo(0);
    }
  }

  void _armHide() {
    _hide?.cancel();
    _hide = Timer(const Duration(seconds: 3), () {
      if (mounted && yt.playing && _scrub == null) setState(() => _controls = false);
    });
  }

  void _show() {
    setState(() => _controls = true);
    _armHide();
  }

  void _restoreSystem() {
    SystemChrome.setPreferredOrientations(DeviceOrientation.values);
    SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
  }

  void _setFullscreen(bool v) {
    setState(() => _fs = v);
    if (v) {
      SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky);
      // Video dọc (Shorts) thì giữ màn hình đứng.
      SystemChrome.setPreferredOrientations(yt.videoH > yt.videoW
          ? const [DeviceOrientation.portraitUp]
          : const [DeviceOrientation.landscapeLeft, DeviceOrientation.landscapeRight]);
    } else {
      _restoreSystem();
    }
    _show();
  }

  void _doubleTap(TapDownDetails d, double width) {
    final forward = d.localPosition.dx > width / 2;
    unawaited(yt.skip(forward ? 10 : -10));
    setState(() => _jump = forward ? '+10s' : '-10s');
    _jumpT?.cancel();
    _jumpT = Timer(const Duration(milliseconds: 600), () {
      if (mounted) setState(() => _jump = '');
    });
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: AppSettings.instance,
      builder: (context, _) {
        final look = _look;
        return Theme(
          data: _theme(),
          child: AnnotatedRegion<SystemUiOverlayStyle>(
            value: _fs ? SystemUiOverlayStyle.light : look.overlay,
            child: PopScope(
              canPop: !_fs,
              onPopInvokedWithResult: (didPop, _) {
                if (!didPop) _setFullscreen(false);
              },
              child: LookScope(
                look: look,
                child: AnimatedContainer(
                  duration: _dragging ? Duration.zero : const Duration(milliseconds: 180),
                  transform: Matrix4.translationValues(0, _drag, 0),
                  child: Scaffold(
                    backgroundColor: _fs ? Colors.black : look.solid,
                    body: Stack(
                      fit: StackFit.expand,
                      children: [
                        // Nền trong suốt: ảnh nền của app nằm dưới, chữ và video đều trên khung đặc.
                        if (look.clear && !_fs) const GlassBackdrop(key: ValueKey('yt-bg')),
                        ListenableBuilder(
                          key: const ValueKey('yt-watch'),
                          listenable: yt,
                          builder: (context, _) {
                            if (yt.current == null) return const SizedBox.shrink();
                            if (_fs) return SizedBox.expand(child: _video());
                            return SafeArea(
                              bottom: false,
                              child: Column(
                                children: [
                                  AspectRatio(aspectRatio: 16 / 9, child: _video()),
                                  if (look.clear) const SizedBox(height: 8),
                                  Expanded(child: _info()),
                                ],
                              ),
                            );
                          },
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        );
      },
    );
  }

  // ---------------- Khung video và nút ----------------

  /// Phần nằm trên video luôn nền đen chữ trắng, kể cả khi trang đang để giao diện sáng.
  Widget _video() => Theme(
        data: const PaneLook(1).theme(),
        child: DefaultTextStyle.merge(style: const TextStyle(color: Colors.white), child: _videoStack()),
      );

  Widget _videoStack() {
    return LayoutBuilder(
      builder: (context, box) => Stack(
        fit: StackFit.expand,
        children: [
          const _Screen(),
          // Lớp cử chỉ nằm dưới các nút (không bọc ngoài) để bấm nút ăn ngay, không chờ chạm đúp.
          GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: () => _controls ? setState(() => _controls = false) : _show(),
            onDoubleTapDown: (d) => _doubleTap(d, box.maxWidth),
            onDoubleTap: () {},
            // Vuốt xuống: thu nhỏ (hoặc thoát toàn màn hình). Vuốt lên: toàn màn hình.
            onVerticalDragStart: (_) => setState(() => _dragging = true),
            onVerticalDragUpdate: (d) {
              if (!_fs) setState(() => _drag = (_drag + d.delta.dy).clamp(-120.0, 600.0));
            },
            onVerticalDragEnd: (d) {
              final v = d.primaryVelocity ?? 0;
              final moved = _drag;
              setState(() {
                _dragging = false;
                _drag = _drag > 0 ? _drag : 0;
              });
              if (_fs) {
                if (v > 300) _setFullscreen(false);
              } else if (moved > 110 || v > 700) {
                Navigator.of(context).pop();
              } else {
                setState(() => _drag = 0);
                if (v < -500 || moved < -60) _setFullscreen(true);
              }
            },
            child: const SizedBox.expand(),
          ),
          IgnorePointer(
            child: AnimatedOpacity(
              opacity: _controls && yt.playError.isEmpty ? 1 : 0,
              duration: const Duration(milliseconds: 180),
              child: ColoredBox(color: Colors.black.withValues(alpha: 0.32)),
            ),
          ),
          if (yt.playError.isEmpty && (yt.opening || yt.buffering))
            const IgnorePointer(
              child: Center(child: CircularProgressIndicator(strokeWidth: 3, color: Colors.white)),
            ),
          if (_jump.isNotEmpty)
            IgnorePointer(
              child: Align(
                alignment: _jump.startsWith('+') ? const Alignment(0.6, 0) : const Alignment(-0.6, 0),
                child: Text(_jump,
                    style: const TextStyle(
                        fontSize: 22,
                        fontWeight: FontWeight.w900,
                        color: Colors.white,
                        shadows: [Shadow(blurRadius: 8)])),
              ),
            ),
          if (yt.playError.isEmpty)
            IgnorePointer(
              ignoring: !_controls,
              child: AnimatedOpacity(
                opacity: _controls ? 1 : 0,
                duration: const Duration(milliseconds: 180),
                child: _overlay(),
              ),
            ),
          if (yt.playError.isNotEmpty) _error(),
        ],
      ),
    );
  }

  Widget _error() => Container(
        color: Colors.black.withValues(alpha: 0.86),
        padding: const EdgeInsets.all(14),
        child: Center(
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(yt.playError,
                    textAlign: TextAlign.center, style: const TextStyle(fontSize: 14, color: Colors.white)),
                const SizedBox(height: 10),
                Wrap(
                  spacing: 8,
                  alignment: WrapAlignment.center,
                  children: [
                    LuxButton(label: 'Thử lại', icon: PhosphorIconsDuotone.arrowClockwise, black: true, onTap: yt.retry),
                    TextButton(
                        onPressed: () => Navigator.of(context).pop(),
                        child: const Text('Đóng', style: TextStyle(color: Colors.white))),
                  ],
                ),
              ],
            ),
          ),
        ),
      );

  Widget _round(PhosphorDuotoneIconData icon, VoidCallback onTap,
          {double size = 30, bool disc = false, Widget? face}) =>
      IconButton(
        onPressed: () {
          onTap();
          _armHide();
        },
        style: disc ? IconButton.styleFrom(backgroundColor: Colors.black.withValues(alpha: 0.42)) : null,
        padding: disc ? const EdgeInsets.all(10) : const EdgeInsets.all(8),
        icon: face ??
            PhosphorIcon(icon, size: size, color: Colors.white, shadows: disc ? null : const [Shadow(blurRadius: 10)]),
      );

  Widget _overlay() {
    final live = yt.current?.live ?? false;
    return SafeArea(
      top: _fs,
      bottom: _fs,
      child: Stack(
          children: [
            Positioned(
              left: 2,
              top: 2,
              right: 2,
              child: Row(
                children: [
                  _round(PhosphorIconsDuotone.caretDown,
                      () => _fs ? _setFullscreen(false) : Navigator.of(context).pop()),
                  Expanded(
                    child: Text(_fs ? yt.current!.title : '',
                        maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 14)),
                  ),
                  _round(PhosphorIconsDuotone.pictureInpicture, () => unawaited(yt.enterPip()), size: 22),
                  _round(PhosphorIconsDuotone.slidersHorizontal, _qualitySheet, size: 24),
                ],
              ),
            ),
            if (!yt.opening && !yt.buffering)
              Center(
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    _round(PhosphorIconsDuotone.arrowCounterClockwise, () => unawaited(yt.skip(-10)),
                        size: 28, disc: true, face: const LuxSkipIcon(forward: false, size: 28, color: Colors.white)),
                    const SizedBox(width: 30),
                    _round(yt.playing ? PhosphorIconsDuotone.pause : PhosphorIconsDuotone.play,
                        () => unawaited(yt.toggle()), size: 44, disc: true),
                    const SizedBox(width: 30),
                    _round(PhosphorIconsDuotone.arrowClockwise, () => unawaited(yt.skip(10)),
                        size: 28, disc: true, face: const LuxSkipIcon(forward: true, size: 28, color: Colors.white)),
                  ],
                ),
              ),
            Positioned(
              left: 12,
              right: 2,
              bottom: 0,
              child: ValueListenableBuilder<int>(
                valueListenable: yt.position,
                builder: (context, p, _) {
                  final total = yt.duration;
                  final at = _scrub ?? p;
                  return Row(
                    children: [
                      Text(live ? 'TRỰC TIẾP' : '${_time(at ~/ 1000)} / ${_time(total ~/ 1000)}',
                          style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600)),
                      Expanded(
                        child: live || total <= 0
                            ? const SizedBox(height: 40)
                            : SliderTheme(
                                data: SliderTheme.of(context).copyWith(
                                  trackHeight: 3,
                                  // Trên video tối: rãnh chuyển vàng đồng sang vàng nhạt cho dễ thấy, núm đen viền vàng.
                                  trackShape: const LuxSliderTrackShape(colors: [Color(0xFF8C6D2F), Lux.goldOnBlack]),
                                  inactiveTrackColor: Colors.white30,
                                  secondaryActiveTrackColor: Colors.white54,
                                  thumbShape: const LuxSliderThumbShape(radius: 7),
                                  overlayShape: const RoundSliderOverlayShape(overlayRadius: 14),
                                ),
                                child: Slider(
                                  value: at.clamp(0, total).toDouble(),
                                  secondaryTrackValue: yt.buffered.clamp(0, total).toDouble(),
                                  max: total.toDouble(),
                                  onChangeStart: (v) {
                                    _hide?.cancel();
                                    setState(() => _scrub = v.toInt());
                                  },
                                  onChanged: (v) => setState(() => _scrub = v.toInt()),
                                  onChangeEnd: (v) {
                                    unawaited(yt.seek(v.toInt()));
                                    setState(() => _scrub = null);
                                    _armHide();
                                  },
                                ),
                              ),
                      ),
                      _round(_fs ? PhosphorIconsDuotone.cornersIn : PhosphorIconsDuotone.cornersOut,
                          () => _setFullscreen(!_fs), size: 26),
                    ],
                  );
                },
              ),
            ),
          ],
        ),
    );
  }

  // ---------------- Thông tin phía dưới ----------------

  String get _qualityName => yt.audioOnly ? 'Chất lượng' : (yt.quality > 0 ? '${yt.quality}p' : 'Tự động');

  void _qualitySheet() {
    final heights = yt.qualities;
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: _look.card,
      isScrollControlled: true,
      builder: (ctx) {
        Widget row(String label, bool on, VoidCallback tap) => ListTile(
              dense: true,
              title: Text(label, style: TextStyle(fontSize: 16, color: _text)),
              trailing: on ? PhosphorIcon(PhosphorIconsDuotone.check, color: _gold) : null,
              onTap: () {
                Navigator.pop(ctx);
                tap();
              },
            );
        return Theme(
          data: _theme(),
          child: SafeArea(
            child: ConstrainedBox(
              constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(ctx).height * 0.8),
              child: ListView(
                shrinkWrap: true,
                children: [
                  for (final h in heights)
                    row('${h}p', !yt.audioOnly && yt.quality == h, () => unawaited(yt.setQuality(h))),
                  row('Chỉ nghe (đỡ tốn mạng)', yt.audioOnly, () => unawaited(yt.setAudioOnly(true))),
                  if (yt.audioOnly && heights.isEmpty)
                    row('Hiện hình lại', false, () => unawaited(yt.setAudioOnly(false))),
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  void _speedSheet() {
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: _look.card,
      builder: (ctx) => Theme(
        data: _theme(),
        child: SafeArea(
          child: Padding(
          padding: const EdgeInsets.all(16),
          child: Wrap(
            spacing: 10,
            runSpacing: 10,
            alignment: WrapAlignment.center,
            children: [
              for (final s in const [0.5, 0.75, 1.0, 1.25, 1.5, 1.75, 2.0])
                ChoiceChip(
                  label: Text('${s}x'),
                  selected: yt.speed == s,
                  onSelected: (_) {
                    Navigator.pop(ctx);
                    unawaited(yt.setSpeed(s));
                  },
                ),
            ],
          ),
          ),
        ),
      ),
    );
  }

  Widget _chip(PhosphorDuotoneIconData icon, String label, VoidCallback onTap, {bool on = false}) => Padding(
        padding: const EdgeInsets.only(right: 8),
        child: GestureDetector(
          onTap: onTap,
          child: Container(
            height: 34,
            padding: const EdgeInsets.symmetric(horizontal: 12),
            decoration: _chipFace(on),
            child: Row(
              children: [
                PhosphorIcon(icon,
                    size: 18, color: on ? Lux.goldOnBlack : _gold, duotoneSecondaryOpacity: on ? 1 : 0.2),
                const SizedBox(width: 6),
                Text(label,
                    style: TextStyle(
                        fontSize: 13, fontWeight: FontWeight.w700, color: on ? Lux.goldOnBlack : _text)),
              ],
            ),
          ),
        ),
      );

  /// Lồng tiếng cần phụ đề lấy ngay trong trang YouTube: chuyển sang khung phát web nhỏ, tự bật lồng tiếng.
  Future<void> _dub(YtVideo v) async {
    final id = videoIdOf(v.url);
    final start = yt.position.value ~/ 1000;
    Navigator.of(context, rootNavigator: true).popUntil((r) => r.isFirst);
    await yt.close();
    YtPlayer.instance.open(id, v.title, start: start, dub: true);
  }

  /// Bình luận, thả like, đăng ký: mở đúng video trên tab web (nơi đã đăng nhập Google nếu có).
  Future<void> _openOnWeb(YtVideo v) async {
    final s = yt.position.value ~/ 1000;
    final url = 'https://m.youtube.com/watch?v=${videoIdOf(v.url)}${s > 5 ? '&t=${s}s' : ''}';
    Navigator.of(context, rootNavigator: true).popUntil((r) => r.isFirst);
    await yt.pause();
    NavController.current?.goDock(DockId.web);
    final web = WebState.instance;
    final open = web.openExternal;
    if (open != null) {
      open(url);
    } else {
      web.pendingUrl = url;
    }
  }

  Widget _info() {
    final v = yt.current!;
    final related = yt.related;
    // Đang phát theo danh sách: các video còn lại trong đó đứng trước mục gợi ý.
    final at = yt.queueIndex;
    final rest = at < 0 ? const <YtVideo>[] : yt.queue.sublist(at + 1);
    return ListView.builder(
      controller: _sc,
      padding: EdgeInsets.only(bottom: MediaQuery.paddingOf(context).bottom + 12),
      itemCount: related.length + rest.length + 1 + (rest.isNotEmpty && related.isNotEmpty ? 1 : 0),
      itemBuilder: (context, i) {
        if (i > 0) {
          var k = i - 1;
          if (k < rest.length) {
            final r = rest[k];
            return _Appear(
                order: k, child: _SmallTile(v: r, onTap: () => unawaited(yt.open(r, inList: true))));
          }
          k -= rest.length;
          if (rest.isNotEmpty) {
            if (k == 0) {
              return const Framed(
                margin: EdgeInsets.fromLTRB(8, 4, 8, 6),
                child: Padding(
                  padding: EdgeInsets.fromLTRB(14, 10, 14, 6),
                  child: SizedBox(
                      width: double.infinity,
                      child: Text('Gợi ý', style: TextStyle(fontSize: 15, fontWeight: FontWeight.w800))),
                ),
              );
            }
            k--;
          }
          final r = related[k];
          return _Appear(order: k, child: _SmallTile(v: r, onTap: () => unawaited(yt.open(r))));
        }
        return Framed(
          child: Padding(
          padding: EdgeInsets.fromLTRB(_look.clear ? 10 : 14, 12, _look.clear ? 10 : 14, _look.clear ? 10 : 6),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(v.title, style: const TextStyle(fontSize: 17, height: 1.3, fontWeight: FontWeight.w800)),
              const SizedBox(height: 4),
              Text([_count(v.views), _when(v.date)].where((s) => s.isNotEmpty).join(' · '),
                  style: TextStyle(fontSize: 12.5, color: _dim)),
              const SizedBox(height: 12),
              Semantics(
                // Nút riêng (không gộp với tiêu đề video) để trợ năng đọc và bấm đúng hàng người đăng.
                container: true,
                label: 'Mở trang kênh ${v.uploader}',
                button: true,
                child: InkWell(
                  onTap: () => openYtChannel(context, url: v.url, name: v.uploader, avatar: v.avatar),
                  borderRadius: BorderRadius.circular(22),
                  child: Row(
                    children: [
                      ClipOval(child: _picture(v.avatar, width: 36, height: 36)),
                      const SizedBox(width: 10),
                      Flexible(
                        child: Text(v.uploader,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(fontSize: 14.5, fontWeight: FontWeight.w700)),
                      ),
                      PhosphorIcon(PhosphorIconsDuotone.caretRight, size: 18, color: _dim),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 12),
              SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Row(
                  children: [
                    _chip(PhosphorIconsDuotone.bookmarkSimple, 'Lưu',
                        () => unawaited(YtTools.saveSheet(context, videoIdOf(v.url), v.title))),
                    _chip(PhosphorIconsDuotone.downloadSimple, 'Tải xuống',
                        () => unawaited(YtTools.download(context, videoIdOf(v.url), v.title))),
                    _chip(PhosphorIconsDuotone.waveform, 'Lồng tiếng', () => unawaited(_dub(v))),
                    _chip(PhosphorIconsDuotone.chatCircleText, 'Bình luận', () => unawaited(_openOnWeb(v))),
                    _chip(PhosphorIconsDuotone.highDefinition, _qualityName, _qualitySheet),
                    _chip(PhosphorIconsDuotone.headphones, 'Chỉ nghe', () => unawaited(yt.setAudioOnly(!yt.audioOnly)),
                        on: yt.audioOnly),
                    _chip(PhosphorIconsDuotone.gauge, '${yt.speed}x', _speedSheet),
                    _chip(PhosphorIconsDuotone.pictureInpicture, 'Khung nhỏ', () => unawaited(yt.enterPip())),
                    _chip(PhosphorIconsDuotone.playlist, 'Tự phát tiếp',
                        () => unawaited(yt.setAutoplay(!yt.autoplay)),
                        on: yt.autoplay),
                  ],
                ),
              ),
              if (rest.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.only(top: 14),
                  child: Text('Trong danh sách · ${at + 1}/${yt.queue.length}',
                      style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w800)),
                )
              else if (related.isNotEmpty)
                const Padding(
                  padding: EdgeInsets.only(top: 14),
                  child: Text('Tiếp theo', style: TextStyle(fontSize: 15, fontWeight: FontWeight.w800)),
                ),
            ],
          ),
        ));
      },
    );
  }
}
