import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show SystemUiOverlayStyle;
import 'package:phosphor_flutter/phosphor_flutter.dart';

import '../app_settings.dart';
import '../theme/app_theme.dart';
import '../theme/lux.dart';
import 'lux_widgets.dart';

/// Giao diện riêng của mục YouTube và YouTube Music: sáng / tối, nền đặc / trong suốt.
/// Trong suốt thì thấy ảnh nền của app phía sau, còn chữ và video vẫn nằm trên khung trắng / đen.
@immutable
class PaneLook {
  const PaneLook(this.value, {this.osu = false, this.cinema = false, this.glass = false});

  /// Phong cách riêng của mục YouTube. Bit 2-3 của [value]: 0 = rạp phim, 1 = kính mờ, 2 = như cũ.
  final bool cinema;
  final bool glass;

  /// Phong cách osu! (chỉ mục YouTube Music): luôn tối, viền neon. Bit 2 của [value] bật = giao diện cũ.
  final bool osu;

  /// Bit 0: tối. Bit 1: trong suốt.
  final int value;

  static PaneLook get youtube {
    final v = AppSettings.instance.ytLook;
    return PaneLook(v, cinema: v >> 2 == 0, glass: v >> 2 == 1);
  }
  static PaneLook get music {
    final v = AppSettings.instance.ytmLook;
    return PaneLook(v, osu: v & 4 == 0);
  }

  bool get dark => osu || cinema || glass || value & 1 != 0;
  bool get clear => glass || (!cinema && value & 2 != 0);

  /// Nền trang khi để đặc.
  Color get solid => cinema ? const Color(0xFF08080A) : osu ? const Color(0xFF12111A) : dark ? Colors.black : const Color(0xFFF6F5F3);

  /// Nền trang đang dùng.
  Color get page => clear ? Colors.transparent : solid;

  /// Khung chứa chữ và video khi nền trong suốt.
  Color get frame => glass ? const Color(0x8014141A) : osu ? const Color(0xD912111A) : dark ? const Color(0xE80E0E11) : const Color(0xEDFFFFFF);

  /// Tấm đặc (hộp thoại, bảng trượt).
  Color get card => cinema ? const Color(0xFF151518) : osu ? const Color(0xFF1B1A26) : dark ? const Color(0xFF17171A) : Colors.white;

  /// Ô nhập, chip, ô giữ chỗ.
  Color get field => cinema ? const Color(0xFF1C1C20) : glass ? const Color(0x33FFFFFF) : osu ? const Color(0xFF262535) : dark ? const Color(0xFF1F1F23) : const Color(0xFFEFEDEA);

  Color get text => dark ? Colors.white : Lux.ink;
  Color get dim => glass ? const Color(0xFFC9C9D1) : dark ? const Color(0xFF9B9BA3) : const Color(0xFF5B5961);
  Color get accent => osu ? const Color(0xFFFF66AB) : dark ? Lux.goldOnBlack : const Color(0xFF8C6D2F);

  /// Biểu tượng trên thanh trạng thái của máy.
  SystemUiOverlayStyle get overlay => AppTheme.bars(!dark);

  static final Map<String, ThemeData> _cache = {};

  ThemeData theme() {
    final font = osu ? 'Exo2' : AppSettings.instance.fontFamily;
    return _cache.putIfAbsent('$value|$osu|$cinema|$glass|$font', () {
      final base = dark ? AppTheme.dark(font: font) : AppTheme.light(font: font);
      return base.copyWith(
        colorScheme: base.colorScheme.copyWith(
            surface: solid,
            onSurface: text,
            onSurfaceVariant: dim,
            primary: osu ? accent : null,
            secondary: osu ? const Color(0xFF55DDEB) : null),
        scaffoldBackgroundColor: solid,
        iconTheme: IconThemeData(color: dark ? Lux.goldOnBlack : Lux.ink),
        textTheme: base.textTheme.apply(bodyColor: text, displayColor: text),
        listTileTheme: ListTileThemeData(textColor: text, iconColor: accent),
        // Nút phẳng: kiểu nổi khối của app đặt trên khung trắng / trên video trông thành đĩa xám.
        iconButtonTheme: const IconButtonThemeData(),
        textButtonTheme: const TextButtonThemeData(),
        filledButtonTheme: const FilledButtonThemeData(),
        outlinedButtonTheme: const OutlinedButtonThemeData(),
      );
    });
  }
}

/// Cho các khung bên dưới biết đang theo giao diện nào, và đã nằm trong một khung khác chưa.
class LookScope extends InheritedWidget {
  const LookScope({super.key, required this.look, this.framed = false, required super.child});

  final PaneLook look;
  final bool framed;

  static LookScope? of(BuildContext context) => context.dependOnInheritedWidgetOfExactType<LookScope>();

  @override
  bool updateShouldNotify(LookScope old) => old.look.value != look.value || old.look.osu != look.osu || old.look.glass != look.glass || old.framed != framed;
}

/// Khung trắng / đen dưới chữ và video khi mục đang để nền trong suốt. Nền đặc, hoặc đã nằm trong
/// một khung khác, thì trả lại nguyên nội dung.
class Framed extends StatelessWidget {
  const Framed({
    super.key,
    required this.child,
    this.margin = const EdgeInsets.fromLTRB(8, 0, 8, 10),
    this.padding = EdgeInsets.zero,
    this.radius = 18,
  });

  final Widget child;
  final EdgeInsetsGeometry margin;
  final EdgeInsetsGeometry padding;
  final double radius;

  @override
  Widget build(BuildContext context) {
    final scope = LookScope.of(context);
    if (scope == null || !scope.look.clear || scope.framed) return child;
    return Padding(
      padding: margin,
      child: Material(
        color: scope.look.frame,
        clipBehavior: Clip.antiAlias,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(scope.look.glass ? radius + 6 : radius),
          side: BorderSide(
              color: scope.look.glass
                  ? Colors.white24
                  : scope.look.osu
                      ? Colors.white12
                      : Lux.thread.withValues(alpha: 0.45)),
        ),
        child: Padding(
          padding: padding,
          child: LookScope(look: scope.look, framed: true, child: child),
        ),
      ),
    );
  }
}

/// Trang chữ dạng danh sách: nền trong suốt thì nằm gọn trong một khung lớn từ [top] tới [bottom],
/// nền đặc thì danh sách cuộn suốt trang như cũ. [builder] nhận khoảng chừa trên / dưới của danh sách.
class FramedPage extends StatelessWidget {
  const FramedPage({super.key, this.top = 0, required this.bottom, required this.builder});

  final double top;
  final double bottom;
  final Widget Function(double top, double bottom) builder;

  @override
  Widget build(BuildContext context) {
    final scope = LookScope.of(context);
    if (scope == null || !scope.look.clear || scope.framed) return builder(top, bottom);
    return Framed(margin: EdgeInsets.fromLTRB(8, top, 8, bottom), radius: 22, child: builder(8, 8));
  }
}

/// Bảng chọn giao diện của mục YouTube ([youtube] = true) hoặc YouTube Music.
Future<void> showLookSheet(BuildContext context, {required bool youtube}) => showModalBottomSheet<void>(
      context: context,
      useRootNavigator: true,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => ListenableBuilder(
        listenable: AppSettings.instance,
        builder: (context, _) {
          final st = AppSettings.instance;
          final look = youtube ? PaneLook.youtube : PaneLook.music;
          final classicYt = youtube && !look.cinema && !look.glass;
          void set({bool? dark, bool? clear, bool? osu, int? style}) => st.update(() {
                final old = youtube ? st.ytLook : st.ytmLook;
                final extra = youtube
                    ? (style == null ? old & 12 : style << 2)
                    : (osu == null ? old & 4 : (osu ? 0 : 4));
                final v = ((dark ?? (old & 1 != 0)) ? 1 : 0) | ((clear ?? (old & 2 != 0)) ? 2 : 0) | extra;
                if (youtube) {
                  st.ytLook = v;
                } else {
                  st.ytmLook = v;
                }
              });
          Widget label(String text) => Padding(
                padding: const EdgeInsets.only(top: 14, bottom: 8),
                child: Text(text, style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w800, color: look.dim)),
              );
          return Theme(
            data: look.theme(),
            child: SafeArea(
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: Material(
                  color: look.card,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(22),
                    side: BorderSide(color: Lux.thread.withValues(alpha: 0.6)),
                  ),
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(16, 14, 16, 18),
                    child: SizedBox(
                      width: double.infinity,
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(youtube ? 'Giao diện YouTube' : 'Giao diện YouTube Music',
                              style: TextStyle(fontSize: 16.5, fontWeight: FontWeight.w900, color: look.text)),
                          if (!youtube) ...[
                            label('Phong cách'),
                            Wrap(spacing: 9, runSpacing: 9, children: [
                              LuxButton(label: 'osu!', icon: PhosphorIconsDuotone.circlesThree, black: look.osu, onTap: () => set(osu: true)),
                              LuxButton(label: 'Như cũ', icon: PhosphorIconsDuotone.square, black: !look.osu, onTap: () => set(osu: false)),
                            ]),
                          ],
                          if (youtube) ...[
                            label('Phong cách'),
                            Wrap(spacing: 9, runSpacing: 9, children: [
                              LuxButton(label: 'Rạp phim', icon: PhosphorIconsDuotone.filmSlate, black: look.cinema, onTap: () => set(style: 0)),
                              LuxButton(label: 'Kính mờ', icon: PhosphorIconsDuotone.drop, black: look.glass, onTap: () => set(style: 1)),
                              LuxButton(label: 'Như cũ', icon: PhosphorIconsDuotone.square, black: classicYt, onTap: () => set(style: 2)),
                            ]),
                          ],
                          if (youtube ? classicYt : !look.osu) label('Màu'),
                          if (youtube ? classicYt : !look.osu) Wrap(spacing: 9, runSpacing: 9, children: [
                            LuxButton(
                                label: 'Sáng',
                                icon: PhosphorIconsDuotone.sun,
                                black: !look.dark,
                                onTap: () => set(dark: false)),
                            LuxButton(
                                label: 'Tối',
                                icon: PhosphorIconsDuotone.moon,
                                black: look.dark,
                                onTap: () => set(dark: true)),
                          ]),
                          if (!youtube || classicYt) label('Nền'),
                          if (!youtube || classicYt) Wrap(spacing: 9, runSpacing: 9, children: [
                            LuxButton(
                                label: 'Trong suốt',
                                icon: PhosphorIconsDuotone.drop,
                                black: look.clear,
                                onTap: () => set(clear: true)),
                            LuxButton(
                                label: 'Đặc',
                                icon: PhosphorIconsDuotone.square,
                                black: !look.clear,
                                onTap: () => set(clear: false)),
                          ]),
                          if (!youtube || classicYt) const SizedBox(height: 12),
                          if (!youtube || classicYt) Text(
                              'Trong suốt: thấy ảnh nền của app, chữ và video vẫn nằm trên khung trắng (Sáng) hoặc đen (Tối).',
                              style: TextStyle(fontSize: 12.5, height: 1.35, color: look.dim)),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
          );
        },
      ),
    );
