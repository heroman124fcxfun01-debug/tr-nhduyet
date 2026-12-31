import 'dart:async';

import 'package:flutter/gestures.dart' show DragStartBehavior;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:phosphor_flutter/phosphor_flutter.dart';

import '../../../core/widgets/lumia_dots.dart';
import '../../../core/app_settings.dart';
import '../../../core/theme/lux.dart';
import '../../../core/widgets/floating_nav.dart' show kDockHeight;
import '../../../core/toast.dart';
import '../../../core/widgets/cat_route.dart';
import '../../../core/widgets/glass.dart';
import '../../../core/widgets/lux_widgets.dart';
import '../../../core/widgets/pane_look.dart';
import 'yt_account.dart';
import 'yt_channel_api.dart';
import 'yt_comments.dart';
import 'yt_filter_sheet.dart';
import 'yt_library.dart';
import 'yt_library_page.dart';
import 'yt_login_page.dart';
import 'yt_native_player.dart';
import 'yt_search_filter.dart';
import 'yt_shorts.dart';
import 'yt_subs.dart';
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

/// Thẻ kính lỏng: mặt trong mờ, viền vàng mảnh, bóng nhẹ. Không làm nhòe thật để cuộn khỏi giật.
BoxDecoration _liquid(double radius) => BoxDecoration(
      gradient: LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: _look.dark
            ? const [Color(0xD92B2B33), Color(0xC7131317)]
            : const [Color(0xE0FFFFFF), Color(0xA8FFFFFF)],
      ),
      borderRadius: BorderRadius.circular(radius),
      border: Border.all(color: Lux.thread.withValues(alpha: _look.dark ? 0.55 : 0.8), width: 1.1),
      boxShadow: const [BoxShadow(color: Color(0x2E231708), blurRadius: 14, offset: Offset(0, 7))],
    );

/// Ô nhỏ trong lưới 2 cột.
class _GridTile extends StatelessWidget {
  const _GridTile({required this.v, required this.onTap, required this.onChannel});
  final YtVideo v;
  final VoidCallback onTap;
  final VoidCallback onChannel;

  @override
  Widget build(BuildContext context) => GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: Container(
          decoration: _liquid(20),
          padding: const EdgeInsets.fromLTRB(7, 7, 7, 9),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              AspectRatio(aspectRatio: 16 / 9, child: _Thumb(v: v, radius: 14)),
              const SizedBox(height: 7),
              Text(v.title,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: 12.5, height: 1.3, fontWeight: FontWeight.w700, color: _text)),
              const SizedBox(height: 3),
              GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: onChannel,
                child: Text(v.uploader,
                    maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 11.5, color: _dim)),
              ),
            ],
          ),
        ),
      );
}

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

/// Trang xem đang nằm trong ngăn xếp (null = chưa mở lần nào).
_PlayerRoute? _playerRoute;

void showYtPlayer(BuildContext context) {
  if (!context.mounted) return;
  final nav = Navigator.maybeOf(context, rootNavigator: true);
  if (nav == null) return;
  // Hỏi chính trang xem chứ không dựa vào cờ nhớ riêng: cờ mà kẹt thì bấm khung nhỏ không mở lên được nữa.
  final old = _playerRoute;
  if (old != null && old.isActive) {
    if (old.isCurrent) return;
    // Trang xem còn nằm dưới một trang khác: bỏ đi rồi mở lại trên cùng.
    old.navigator?.removeRoute(old);
  }
  NativeYt.i.overlay = Overlay.maybeOf(context, rootOverlay: true) ?? nav.overlay;
  // Đã mở trang xem thì lúc thu lại phải thấy khung nhỏ.
  NativeYt.i.miniHidden = 0;
  nav.push(_playerRoute = _PlayerRoute());
}

/// Trang xem trượt từ dưới lên. Khi kéo xuống thì ngón tay điều khiển thẳng chuyển cảnh ([dragging]),
/// trang đi đúng bằng ngón tay; còn lại theo đường cong khởi động êm.
class _PlayerRoute extends PageRouteBuilder<void> {
  _PlayerRoute()
      : super(
          opaque: false,
          transitionDuration: const Duration(milliseconds: 420),
          reverseTransitionDuration: const Duration(milliseconds: 360),
          pageBuilder: (_, __, ___) => const YtPlayerPage(),
        );

  static const Curve _curve = Curves.fastOutSlowIn;

  bool dragging = false;

  AnimationController? get drive => controller;

  /// Phần trang đang hiện trên màn (0..1).
  double get shown {
    final v = controller?.value ?? 1;
    return dragging ? v : _curve.transform(v);
  }

  @override
  Widget buildTransitions(BuildContext context, Animation<double> animation,
          Animation<double> secondaryAnimation, Widget child) =>
      AnimatedBuilder(
        animation: animation,
        child: child,
        builder: (_, child) => FractionalTranslation(
          translation: Offset(0, 1 - (dragging ? animation.value : _curve.transform(animation.value))),
          child: child,
        ),
      );
}

// ============================================================ Thanh ở dock

/// Bốn nút chính của mục YouTube đặt trên dock (khung kính do dock chung vẽ): Trang chủ, Shorts,
/// Bộ sưu tập (của máy), Tài khoản.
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
              child: SizedBox(height: kDockHeight, child: Center(child: slot)),
            ),
          ),
        );
    return ListenableBuilder(
      listenable: Listenable.merge([yt, yt.view]),
      builder: (context, _) {
        final colls = yt.view.value == 2;
        final account = !colls && (yt.view.value != 0 || (yt.query.isEmpty && yt.inLibraryFeed));
        final photo = yt.account == true ? (yt.profile?.photo ?? '') : '';
        return Row(
          children: [
            item('Trang chủ YouTube', LuxDockSlot(icon: PhosphorIconsDuotone.house, on: !account && !colls), yt.goHome),
            item('Shorts', const LuxDockSlot(icon: PhosphorIconsDuotone.lightning, on: false),
                () => openShorts(context, const [])),
            item('Bộ sưu tập', LuxDockSlot(icon: PhosphorIconsDuotone.stackSimple, on: colls), () {
              // Đang ở sẵn trang này: bấm lại thì từ trong một bộ về danh sách bộ.
              if (colls) {
                YtLibraryPage.back?.call();
                return;
              }
              YtLibraryPage.openAt = -1;
              yt.view.value = 2;
            }),
            item(
              'Tài khoản',
              LuxDockSlot(
                icon: PhosphorIconsDuotone.userCircle,
                on: account,
                child: photo.isEmpty
                    ? null
                    : CircleAvatar(radius: 12.5, backgroundColor: _card, backgroundImage: NetworkImage(photo)),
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
    if (yt.view.value == 2) {
      if (!(YtLibraryPage.back?.call() ?? false)) yt.goHome();
      return true;
    }
    // Trang con của Tài khoản thì về Tài khoản.
    if (yt.view.value == 1) {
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

  Future<void> _pickFilter() async {
    final next = await showYtFilterSheet(context, yt.filter);
    if (next == null || !mounted) return;
    // Đang gõ dở thì tìm luôn chữ trong ô.
    final typed = _q.text.trim();
    if (typed.isNotEmpty && typed != yt.query) {
      yt.filter = next;
      _search();
    } else {
      _focus.unfocus();
      yt.setFilter(next);
    }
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
              message: 'Bộ lọc tìm kiếm',
              child: LuxRoundButton(PhosphorIconsDuotone.funnel,
                  size: 33, black: yt.filter.active, onTap: _pickFilter),
            ),
            const SizedBox(width: 8),
            Tooltip(
              message: 'Giao diện YouTube',
              child: LuxRoundButton(PhosphorIconsDuotone.gearSix,
                  size: 33, onTap: () => showLookSheet(context)),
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
          fillColor: _look.dark ? const Color(0xCC1F1F26) : const Color(0xD6FFFFFF),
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
  Widget _panel(double bottom, Widget Function(double pad) page, {Color? color}) => _look.clear
      ? Framed(margin: EdgeInsets.fromLTRB(8, 0, 8, bottom), radius: 22, color: color, child: page(8))
      : page(bottom);

  Widget _body(double bottom) {
    if (yt.view.value == 1) return _history(bottom);
    // Thư viện để khung mờ cho thấy cảnh phía sau.
    if (yt.view.value == 2) {
      return _panel(bottom, (pad) => YtLibraryPage(bottomPad: pad), color: _look.frame.withValues(alpha: 0.42));
    }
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
      if (searching && yt.filter.active)
        Padding(
          padding: const EdgeInsets.fromLTRB(10, 0, 10, 10),
          child: Align(
            alignment: Alignment.centerLeft,
            child: LuxButton(
              label: yt.filter.summary,
              trailing: PhosphorIcon(PhosphorIconsDuotone.x, size: 14, color: _text),
              height: 30,
              fontSize: 12,
              onTap: () => yt.setFilter(const YtSearchFilter()),
            ),
          ),
        ),
      if (searching)
        for (final e in yt.found) _foundRow(context, e),
      if (!searching && yt.account == false) _signInCard(),
      if (!searching && yt.account != null) _feedChips(),
      if (resume.isNotEmpty) _resume(resume),
    ];
    // Một video lớn trên cùng, rồi lưới 2 cột. Dãy Shorts chen sau hàng lưới đầu tiên.
    final rows = list.isEmpty ? 0 : 1 + list.length ~/ 2;
    final shelf = searching || yt.shortShelf.isEmpty ? -1 : (rows < 2 ? rows : 2);
    void open(YtVideo v) => openYtVideo(context, v);
    void channel(YtVideo v) => openYtChannel(context, url: v.url, name: v.uploader, avatar: v.avatar);
    Widget tile(YtVideo v) => _GridTile(v: v, onTap: () => open(v), onChannel: () => channel(v));
    return ListView.builder(
      controller: _sc,
      padding: EdgeInsets.only(bottom: bottom),
      itemCount: head.length + rows + (shelf >= 0 ? 1 : 0) + 1,
      itemBuilder: (context, i) {
        if (i < head.length) return head[i];
        var k = i - head.length;
        if (shelf >= 0) {
          if (k == shelf) return _shortsShelf(yt.shortShelf);
          if (k > shelf) k--;
        }
        if (k < rows) {
          if (k == 0) {
            return _Appear(
              order: 0,
              child: _BigTile(v: list[0], onTap: () => open(list[0]), onChannel: () => channel(list[0])),
            );
          }
          final a = 2 * k - 1;
          return _Appear(
            order: k,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(10, 0, 10, 10),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(child: tile(list[a])),
                  const SizedBox(width: 10),
                  Expanded(child: a + 1 < list.length ? tile(list[a + 1]) : const SizedBox()),
                ],
              ),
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

  /// Một danh sách phát hoặc một kênh trong kết quả lọc.
  Widget _foundRow(BuildContext context, YtChEntry e) => Padding(
        padding: const EdgeInsets.fromLTRB(10, 0, 10, 10),
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: () => e.channel
              ? openYtChannel(context, id: e.id, name: e.title, avatar: e.thumb)
              : Navigator.of(context, rootNavigator: true)
                  .push(lumiaRoute<void>((_) => YtPlaylistPage(playlistId: e.id, title: e.title))),
          child: Container(
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(color: _card, borderRadius: BorderRadius.circular(16)),
            child: Row(children: [
              ClipRRect(
                borderRadius: BorderRadius.circular(e.channel ? 99 : 10),
                child: SizedBox(
                  width: e.channel ? 62 : 110,
                  height: 62,
                  child: Image.network(e.thumb,
                      fit: BoxFit.cover,
                      errorBuilder: (_, __, ___) => ColoredBox(color: _look.field)),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(e.title,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w800, color: _text)),
                  Text([e.uploader, e.count.replaceAll('bài học', 'video'), e.meta].where((s) => s.isNotEmpty).join(' · '),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(fontSize: 11.5, color: _dim)),
                ]),
              ),
            ]),
          ),
        ),
      );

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
    return _panel(bottom, (pad) => ListView(
      padding: EdgeInsets.only(bottom: pad),
      children: [
        // Cao bằng đầu trang có nút ở các trang khác để chữ không sát mép trên.
        ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 56),
          child: Align(alignment: Alignment.centerLeft, child: _pageHead('Tài khoản')),
        ),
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
        // Chỉ các mục trên tài khoản; bộ sưu tập và video tải về của máy nằm ở nút riêng trên dock.
        if (signed) ...[
          const Padding(
            padding: EdgeInsets.fromLTRB(14, 6, 14, 6),
            child: Text('Thư viện', style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800)),
          ),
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
      ],
    ));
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
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.fromLTRB(10, 0, 10, 12),
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: onTap,
          child: Container(
            decoration: _liquid(26),
            padding: const EdgeInsets.fromLTRB(9, 9, 9, 11),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                AspectRatio(aspectRatio: 16 / 9, child: _Thumb(v: v, radius: 19)),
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
                              style: TextStyle(fontSize: 15, height: 1.3, fontWeight: FontWeight.w700, color: _text)),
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
        ),
      );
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
      _x.animateTo(0, duration: const Duration(milliseconds: 300), curve: Curves.easeOutCubic);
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
      await _x.animateTo(0, duration: const Duration(milliseconds: 260), curve: Curves.easeOutCubic);
      return;
    }
    final side = (fling ? speed : x) > 0 ? 1 : -1;
    await _x.animateTo(side * (_width + 16), duration: const Duration(milliseconds: 240), curve: Curves.easeOutCubic);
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
    const r = Radius.circular(22);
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
          height: 66,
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
    final look = _look;
    final failed = yt.playError.isNotEmpty;
    return GestureDetector(
      onTap: () => showYtPlayer(context),
      onVerticalDragEnd: (d) {
        if ((d.primaryVelocity ?? 0) < -200) showYtPlayer(context);
      },
      // Khung cao cố định: cỡ chữ máy quá to thì chỉ tăng vừa phải.
      child: MediaQuery.withClampedTextScaling(
        maxScaleFactor: 1.15,
        child: Container(
          height: 66,
          clipBehavior: Clip.antiAlias,
          decoration: BoxDecoration(
            color: look.card,
            borderRadius: BorderRadius.circular(22),
            border: Border.all(color: Lux.thread.withValues(alpha: look.dark ? 0.6 : 0.85), width: 1.2),
            boxShadow: [
              BoxShadow(
                  color: Colors.black.withValues(alpha: look.dark ? 0.45 : 0.2),
                  blurRadius: 16,
                  offset: const Offset(0, 6)),
            ],
          ),
          child: Stack(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(7, 6, 6, 8),
                child: Row(
                  children: [
                    ClipRRect(
                      borderRadius: BorderRadius.circular(15),
                      child: const SizedBox(width: 88, height: 50, child: _Screen()),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(v.title,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                  fontSize: 13, height: 1.25, fontWeight: FontWeight.w800, color: look.text)),
                          const SizedBox(height: 2),
                          Text(failed ? 'Không phát được' : v.uploader,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(fontSize: 11.5, height: 1.25, color: failed ? _live : look.dim)),
                        ],
                      ),
                    ),
                    const SizedBox(width: 6),
                    Semantics(
                      button: true,
                      label: failed ? 'Thử lại' : (yt.playing ? 'Tạm dừng' : 'Phát'),
                      child: GestureDetector(
                        behavior: HitTestBehavior.opaque,
                        onTap: failed ? yt.retry : yt.toggle,
                        child: Container(
                          width: 40,
                          height: 40,
                          alignment: Alignment.center,
                          decoration: BoxDecoration(
                            color: Lux.blackMid,
                            shape: BoxShape.circle,
                            border: Border.all(color: Lux.thread, width: 1.2),
                          ),
                          child: yt.opening
                              ? const SizedBox(
                                  width: 18,
                                  height: 18,
                                  child: CircularProgressIndicator(strokeWidth: 2, color: Lux.goldOnBlack))
                              : PhosphorIcon(
                                  failed
                                      ? PhosphorIconsDuotone.arrowClockwise
                                      : (yt.playing ? PhosphorIconsDuotone.pause : PhosphorIconsDuotone.play),
                                  size: 20,
                                  color: Lux.goldOnBlack),
                        ),
                      ),
                    ),
                    Semantics(
                      button: true,
                      label: 'Đóng video',
                      child: GestureDetector(
                        behavior: HitTestBehavior.opaque,
                        onTap: yt.close,
                        child: SizedBox(
                          width: 36,
                          height: 50,
                          child: Center(child: PhosphorIcon(PhosphorIconsDuotone.x, size: 18, color: look.dim)),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              Positioned(
                left: 24,
                right: 24,
                bottom: 2,
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(2),
                  child: ValueListenableBuilder<int>(
                    valueListenable: yt.position,
                    builder: (_, p, __) => LinearProgressIndicator(
                      value: yt.duration > 0 ? (p / yt.duration).clamp(0.0, 1.0) : 0,
                      minHeight: 2.5,
                      color: _gold,
                      backgroundColor: look.text.withValues(alpha: 0.12),
                    ),
                  ),
                ),
              ),
            ],
          ),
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
  /// Quãng ngón tay đã kéo (xuống là dương) và độ nhấc trang khi vuốt lên.
  double _pull = 0;
  final ValueNotifier<double> _lift = ValueNotifier(0);
  ModalRoute<Object?>? _route;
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
    yt.enterFull(); // giữ sáng màn hình khi đang phát
    _armHide();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _route = ModalRoute.of(context);
  }

  @override
  void dispose() {
    yt.removeListener(_changed);
    yt.leaveFull();
    _lift.dispose();
    _hide?.cancel();
    _jumpT?.cancel();
    _sc.dispose();
    if (_fs) _restoreSystem();
    super.dispose();
  }

  void _changed() {
    if (!mounted) return;
    if (yt.current == null) {
      final route = _route;
      if (route == null || !route.isActive) return;
      final nav = Navigator.of(context);
      if (route.isCurrent) {
        nav.pop();
      } else {
        nav.removeRoute(route);
      }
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

  // ---------------- Kéo xuống để thu nhỏ ----------------

  void _dragStart(DragStartDetails d) {
    _pull = 0;
    final r = _route;
    if (_fs || r is! _PlayerRoute) return;
    final drive = r.drive;
    if (drive == null) return;
    // Đang trượt dở thì bắt đầu đúng từ chỗ đang đứng.
    final now = r.shown.clamp(0.001, 1.0);
    drive.stop();
    r.dragging = true;
    drive.value = now;
    _pull = (1 - now) * MediaQuery.sizeOf(context).height;
  }

  void _dragUpdate(DragUpdateDetails d) {
    _pull += d.delta.dy;
    final r = _route;
    if (_fs || r is! _PlayerRoute || !r.dragging) return;
    final h = MediaQuery.sizeOf(context).height;
    r.drive?.value = (1 - (_pull > 0 ? _pull : 0) / h).clamp(0.001, 1.0);
    // Vuốt lên chỉ nhấc nhẹ để báo sắp vào toàn màn hình.
    _lift.value = _pull < 0 ? (_pull * 0.5).clamp(-60.0, 0.0) : 0;
  }

  void _dragEnd(DragEndDetails d) {
    final v = d.primaryVelocity ?? 0;
    _lift.value = 0;
    if (_fs) {
      if (v > 300) _setFullscreen(false);
      return;
    }
    final r = _route;
    if (r is! _PlayerRoute) return;
    if (v > 700 && _pull > 10 || _pull > 140 && v > -300) {
      _dismiss(r, v);
    } else {
      _settle(r);
      if (v < -500 || _pull < -60) _setFullscreen(true);
    }
  }

  /// Thả tay để thu nhỏ: đi tiếp đúng bằng tốc độ ngón tay rồi chậm dần.
  void _dismiss(_PlayerRoute r, double speed) {
    final drive = r.drive;
    if (drive == null) return;
    final from = drive.value;
    final ms = (220 + 180 * from).round();
    final slope = (speed * ms / 1000 / (from * MediaQuery.sizeOf(context).height)).clamp(0.3, 2.4);
    Navigator.of(context).pop();
    if (drive.isAnimating) {
      drive.animateBack(0, duration: Duration(milliseconds: ms), curve: Cubic(0.25, 0.25 * slope, 0.35, 1));
    }
  }

  /// Kéo chưa đủ: trả trang về chỗ cũ.
  void _settle(_PlayerRoute r) {
    if (!r.dragging) return;
    r.drive
        ?.animateTo(1, duration: const Duration(milliseconds: 280), curve: Curves.easeOutCubic)
        .whenComplete(() => r.dragging = false);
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
                child: ValueListenableBuilder<double>(
                  valueListenable: _lift,
                  builder: (_, lift, child) => AnimatedContainer(
                    duration: lift == 0 ? const Duration(milliseconds: 180) : Duration.zero,
                    transform: Matrix4.translationValues(0, lift, 0),
                    child: child,
                  ),
                  child: Scaffold(
                    backgroundColor: _fs ? Colors.black : look.solid,
                    body: Stack(
                      fit: StackFit.expand,
                      children: [
                        // Nền trong suốt: ảnh nền của app nằm dưới, chữ và video đều trên khung đặc.
                        if (look.clear && !_fs) const GlassBackdrop(key: ValueKey('yt-bg')),
                        ListenableBuilder(
                          key: const ValueKey('yt-watch'),
                          listenable: Listenable.merge([yt, YtSubs.i]),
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

  /// Kéo dọc bọc ngoài cả khung video: đặt ngón ở đâu cũng kéo được, kể cả trên các nút.
  /// (Vuốt xuống: thu nhỏ hoặc thoát toàn màn hình. Vuốt lên: toàn màn hình.)
  Widget _videoStack() {
    return GestureDetector(
      onVerticalDragStart: _dragStart,
      onVerticalDragUpdate: _dragUpdate,
      onVerticalDragEnd: _dragEnd,
      onVerticalDragCancel: () {
        _lift.value = 0;
        final r = _route;
        if (r is _PlayerRoute) _settle(r);
      },
      child: LayoutBuilder(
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
            child: const SizedBox.expand(),
          ),
          IgnorePointer(
            child: AnimatedOpacity(
              opacity: _controls && yt.playError.isEmpty ? 1 : 0,
              duration: const Duration(milliseconds: 180),
              child: ColoredBox(color: Colors.black.withValues(alpha: 0.32)),
            ),
          ),
          // Phụ đề nằm trên video, nhích lên khi thanh tua đang hiện.
          IgnorePointer(
            child: ValueListenableBuilder<String>(
              valueListenable: YtSubs.i.line,
              builder: (_, text, __) => text.isEmpty || yt.playError.isNotEmpty
                  ? const SizedBox.shrink()
                  : AnimatedPadding(
                      duration: const Duration(milliseconds: 180),
                      padding: EdgeInsets.fromLTRB(14, 0, 14, _controls ? 46 : 10),
                      child: Align(
                        alignment: Alignment.bottomCenter,
                        child: DecoratedBox(
                          decoration: BoxDecoration(
                              color: Colors.black.withValues(alpha: 0.66), borderRadius: BorderRadius.circular(6)),
                          child: Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Text(text,
                                    textAlign: TextAlign.center,
                                    maxLines: YtSubs.i.pick?.translate == true ? 4 : 3,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                        fontSize: _fs ? 17 : 13.5,
                                        height: 1.3,
                                        color: Colors.white,
                                        fontWeight: FontWeight.w600)),
                                // Google yêu cầu ghi nguồn cạnh bản dịch.
                                if (YtSubs.i.pick?.translate == true)
                                  const Text('Google Translate',
                                      style: TextStyle(fontSize: 9, height: 1.2, color: Colors.white60)),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ),
            ),
          ),
          if (yt.playError.isEmpty && (yt.opening || yt.buffering))
            const IgnorePointer(
              child: Center(child: LumiaDots(width: 120, dot: 6)),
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
    ));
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

  /// Nút trên video (phụ đề, lồng tiếng, tốc độ...); đang bật thì màu vàng.
  Widget _tool(PhosphorDuotoneIconData icon, String tip, VoidCallback onTap, {bool on = false, String? text}) {
    final color = on ? Lux.goldOnBlack : Colors.white;
    return IconButton(
      tooltip: tip,
      onPressed: () {
        _armHide();
        onTap();
      },
      style: const ButtonStyle(
        minimumSize: WidgetStatePropertyAll(Size(38, 40)),
        padding: WidgetStatePropertyAll(EdgeInsets.zero),
        backgroundColor: WidgetStatePropertyAll(Colors.transparent),
        elevation: WidgetStatePropertyAll(0),
        shape: WidgetStatePropertyAll(CircleBorder()),
      ),
      icon: text != null
          ? Text(text,
              style: TextStyle(
                  fontSize: 12.5, fontWeight: FontWeight.w900, color: color, shadows: const [Shadow(blurRadius: 10)]))
          : PhosphorIcon(icon, size: 22, color: color, shadows: const [Shadow(blurRadius: 10)]),
    );
  }

  void _toggleAutoplay() {
    final on = !yt.autoplay;
    unawaited(yt.setAutoplay(on));
    showToast(context, on ? 'Bật tự phát video tiếp theo.' : 'Tắt tự phát video tiếp theo.');
  }

  Future<void> _toggleDub() async {
    final subs = YtSubs.i;
    if (subs.dubbing) {
      await subs.setDub(false);
      if (mounted) showToast(context, 'Đã tắt lồng tiếng.');
      return;
    }
    showToast(context, 'Đang lấy phụ đề để lồng tiếng…');
    final err = await subs.setDub(true, say: _sayIfOpen);
    if (mounted) {
      final from = subs.dubTranslated ? ' (Google Translate dịch)' : '';
      showToast(context, err ?? 'Đã bật lồng tiếng: giọng máy đọc phụ đề tiếng Việt$from, tiếng gốc nhỏ lại.');
    }
  }

  void _sayIfOpen(String message) {
    if (mounted) showToast(context, message);
  }

  void _subSheet() {
    _hide?.cancel();
    final subs = YtSubs.i;
    final future = subs.list();
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: _look.card,
      isScrollControlled: true,
      builder: (ctx) {
        Widget row(String label, bool on, SubPick? pick) => ListTile(
              dense: true,
              title: Text(label, style: TextStyle(fontSize: 15, color: _text)),
              trailing: on ? PhosphorIcon(PhosphorIconsDuotone.check, color: _gold) : null,
              onTap: () async {
                Navigator.pop(ctx);
                final err = await subs.show(pick, say: _sayIfOpen);
                if (err != null && mounted) showToast(context, err);
              },
            );
        Widget note(String text) => Padding(
            padding: const EdgeInsets.all(22), child: Text(text, style: TextStyle(fontSize: 14, color: _text)));
        return Theme(
          data: _theme(),
          child: SafeArea(
            child: ConstrainedBox(
              constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(ctx).height * 0.6),
              child: FutureBuilder<List<SubTrack>>(
                future: future,
                builder: (_, snap) {
                  if (snap.connectionState != ConnectionState.done) {
                    return const Padding(
                        padding: EdgeInsets.all(28), child: Center(heightFactor: 1, child: CircularProgressIndicator()));
                  }
                  if (snap.hasError) return note('Không lấy được phụ đề. Kiểm tra mạng rồi thử lại.');
                  final tracks = snap.data ?? const <SubTrack>[];
                  if (tracks.isEmpty) return note('Video này không có phụ đề.');
                  final vi = subs.vietnamese(tracks);
                  final picks = [
                    if (vi != null) vi,
                    for (final t in tracks)
                      if (vi == null || vi.translate || t.url != vi.track.url) SubPick(t),
                  ];
                  return ListView(
                    shrinkWrap: true,
                    children: [
                      row('Tắt phụ đề', subs.pick == null, null),
                      for (final p in picks) row(p.label, p.same(subs.pick), p),
                    ],
                  );
                },
              ),
            ),
          ),
        );
      },
    ).whenComplete(() {
      if (mounted) _armHide();
    });
  }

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
                  _tool(PhosphorIconsDuotone.playlist, 'Tự phát tiếp', _toggleAutoplay, on: yt.autoplay),
                  _tool(PhosphorIconsDuotone.closedCaptioning, 'Phụ đề', _subSheet, on: YtSubs.i.pick != null),
                  _tool(PhosphorIconsDuotone.userSound, 'Lồng tiếng', () => unawaited(_toggleDub()),
                      on: YtSubs.i.dubbing),
                  _tool(PhosphorIconsDuotone.gauge, 'Tốc độ', _speedSheet,
                      on: yt.speed != 1, text: yt.speed != 1 ? '${yt.speed}x' : null),
                  _tool(PhosphorIconsDuotone.pictureInpicture, 'Khung nhỏ', () => unawaited(yt.enterPip())),
                  _tool(PhosphorIconsDuotone.slidersHorizontal, 'Chất lượng', _qualitySheet),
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
                  for (final h in heights) row('${h}p', yt.quality == h, () => unawaited(yt.setQuality(h))),
                  if (heights.isEmpty)
                    Padding(
                        padding: const EdgeInsets.all(22),
                        child: Text('Video này chỉ có chất lượng tự động.', style: TextStyle(color: _text))),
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

  /// Bảng bình luận che phần dưới video để vẫn xem được.
  void _openComments() {
    final v = yt.current;
    if (v == null) return;
    final media = MediaQuery.of(context);
    final height = media.size.height - media.padding.top - media.size.width * 9 / 16;
    unawaited(showYtComments(context,
        url: v.url, theme: _theme(), color: _look.card, height: height.clamp(240.0, media.size.height * 0.85)));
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
                    _chip(PhosphorIconsDuotone.chatCircleText, 'Bình luận', _openComments),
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
