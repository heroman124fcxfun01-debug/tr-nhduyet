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
  const PaneLook(this.value, {this.osu = false});

  /// Phong cách osu! (chỉ mục YouTube Music): luôn tối, viền neon. Bit 2 của [value] bật = giao diện cũ.
  final bool osu;

  /// Bit 0: tối. Bit 1: trong suốt.
  final int value;

  /// YouTube: kính lỏng, luôn để lộ ảnh nền; chỉ còn chọn sáng / tối.
  static PaneLook get youtube => PaneLook(AppSettings.instance.ytLook & 1 | 2);
  static PaneLook get music {
    final v = AppSettings.instance.ytmLook;
    // Kiểu mới (bit 2 tắt): kính viền vàng, luôn lộ ảnh nền, chỉ chọn sáng / tối.
    return v & 4 == 0 ? PaneLook(v & 1 | 2, osu: true) : PaneLook(v);
  }

  bool get dark => value & 1 != 0;
  bool get clear => value & 2 != 0;

  /// Nền trang khi để đặc.
  Color get solid => osu ? (dark ? const Color(0xFF12111A) : const Color(0xFFF5F1EA)) : dark ? Colors.black : const Color(0xFFF6F5F3);

  /// Nền trang đang dùng.
  Color get page => clear ? Colors.transparent : solid;

  /// Khung chứa chữ và video khi nền trong suốt.
  Color get frame => dark ? const Color(0xE80E0E11) : const Color(0xEDFFFFFF);

  /// Tấm đặc (hộp thoại, bảng trượt).
  Color get card => dark ? const Color(0xFF17171A) : Colors.white;

  /// Ô nhập, chip, ô giữ chỗ.
  Color get field => dark ? const Color(0xFF1F1F23) : const Color(0xFFEFEDEA);

  Color get text => dark ? Colors.white : Lux.ink;
  Color get dim => dark ? const Color(0xFF9B9BA3) : const Color(0xFF5B5961);
  Color get accent => osu ? (dark ? const Color(0xFFFF66AB) : const Color(0xFFC9357A)) : dark ? Lux.goldOnBlack : const Color(0xFF8C6D2F);

  /// Biểu tượng trên thanh trạng thái của máy.
  SystemUiOverlayStyle get overlay => AppTheme.bars(!dark);

  static final Map<String, ThemeData> _cache = {};

  ThemeData theme() {
    final font = osu ? 'Exo2' : AppSettings.instance.fontFamily;
    return _cache.putIfAbsent('$value|$osu|$font', () {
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
  bool updateShouldNotify(LookScope old) => old.look.value != look.value || old.look.osu != look.osu || old.framed != framed;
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
    this.color,
  });

  /// Màu khung; để trống thì theo giao diện.
  final Color? color;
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
        color: color ?? scope.look.frame,
        clipBehavior: Clip.antiAlias,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(radius),
          side: BorderSide(color: scope.look.osu ? Colors.white12 : Lux.thread.withValues(alpha: 0.45)),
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
          void set({bool? dark, bool? clear, bool? osu}) => st.update(() {
                final old = youtube ? st.ytLook : st.ytmLook;
                final classic = osu == null ? old & 4 : (osu ? 0 : 4);
                final v = ((dark ?? (old & 1 != 0)) ? 1 : 0) | ((clear ?? look.clear) ? 2 : 0) | (youtube ? 0 : classic);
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
                              LuxButton(label: 'Mới', icon: PhosphorIconsDuotone.circlesThree, black: look.osu, onTap: () => set(osu: true)),
                              LuxButton(label: 'Như cũ', icon: PhosphorIconsDuotone.square, black: !look.osu, onTap: () => set(osu: false)),
                            ]),
                          ],
                          label('Màu'),
                          Wrap(spacing: 9, runSpacing: 9, children: [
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
                          if (!youtube && !look.osu) label('Nền'),
                          if (!youtube && !look.osu) Wrap(spacing: 9, runSpacing: 9, children: [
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
                          if (!youtube && !look.osu) const SizedBox(height: 12),
                          if (!youtube && !look.osu) Text(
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
