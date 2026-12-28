import '../widgets/glass.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show SystemUiOverlayStyle;
import 'app_colors.dart';
import 'lux.dart';
import 'neo_shapes.dart';

/// Bộ màu và độ nổi khối dùng chung (cùng kiểu với Booknew).
@immutable
class NeoBrutalistTokens extends ThemeExtension<NeoBrutalistTokens> {
  const NeoBrutalistTokens({
    required this.isDark,
    required this.inkBorder,
    required this.hardShadow,
    required this.paperSurface,
    required this.secondaryPaper,
    required this.lowerSheetEdge,
    required this.accentBlue,
    required this.subtleBorder,
    required this.dividerColor,
  });

  final bool isDark;
  final Color inkBorder;
  final Color hardShadow;
  final Color paperSurface;
  final Color secondaryPaper;
  final Color lowerSheetEdge;
  final Color accentBlue;
  final Color subtleBorder;
  final Color dividerColor;

  static const light = NeoBrutalistTokens(
    isDark: false,
    // Kính lỏng: viền trắng mờ, bóng mềm, mặt kính trong suốt.
    inkBorder: Color(0xCCFFFFFF),
    hardShadow: Color(0x2418181B),
    paperSurface: Color(0x99FFFFFF),
    secondaryPaper: AppColors.lightSecondarySurface,
    lowerSheetEdge: AppColors.neoPaperEdgeLight,
    accentBlue: Lux.ink,
    subtleBorder: Color(0xFFE5E7EB),
    dividerColor: Color(0xFFF3F4F6),
  );

  static const dark = NeoBrutalistTokens(
    isDark: true,
    inkBorder: Color(0x47FFFFFF),
    hardShadow: Color(0x73000000),
    paperSurface: Color(0x1FFFFFFF),
    secondaryPaper: AppColors.darkSecondarySurface,
    lowerSheetEdge: AppColors.neoPaperEdgeDark,
    accentBlue: Lux.goldOnBlack,
    subtleBorder: Color(0xFF2C2C2E),
    dividerColor: Color(0xFF262629),
  );

  /// Nền đặc cho hộp thoại và bảng trượt.
  Color get solidPaper =>
      isDark ? const Color(0xF21F1F23) : const Color(0xF5FAF7F0);
  Color get solidSecondary => secondaryPaper.withValues(alpha: 1);

  /// Màu bóng mềm của các khối kính.
  Color get dropInk => hardShadow;

  @override
  NeoBrutalistTokens copyWith({
    bool? isDark,
    Color? inkBorder,
    Color? hardShadow,
    Color? paperSurface,
    Color? secondaryPaper,
    Color? lowerSheetEdge,
    Color? accentBlue,
    Color? subtleBorder,
    Color? dividerColor,
  }) {
    return NeoBrutalistTokens(
      isDark: isDark ?? this.isDark,
      inkBorder: inkBorder ?? this.inkBorder,
      hardShadow: hardShadow ?? this.hardShadow,
      paperSurface: paperSurface ?? this.paperSurface,
      secondaryPaper: secondaryPaper ?? this.secondaryPaper,
      lowerSheetEdge: lowerSheetEdge ?? this.lowerSheetEdge,
      accentBlue: accentBlue ?? this.accentBlue,
      subtleBorder: subtleBorder ?? this.subtleBorder,
      dividerColor: dividerColor ?? this.dividerColor,
    );
  }

  @override
  NeoBrutalistTokens lerp(ThemeExtension<NeoBrutalistTokens>? other, double t) {
    if (other is! NeoBrutalistTokens) return this;
    return NeoBrutalistTokens(
      isDark: t < 0.5 ? isDark : other.isDark,
      inkBorder: Color.lerp(inkBorder, other.inkBorder, t)!,
      hardShadow: Color.lerp(hardShadow, other.hardShadow, t)!,
      paperSurface: Color.lerp(paperSurface, other.paperSurface, t)!,
      secondaryPaper: Color.lerp(secondaryPaper, other.secondaryPaper, t)!,
      lowerSheetEdge: Color.lerp(lowerSheetEdge, other.lowerSheetEdge, t)!,
      accentBlue: Color.lerp(accentBlue, other.accentBlue, t)!,
      subtleBorder: Color.lerp(subtleBorder, other.subtleBorder, t)!,
      dividerColor: Color.lerp(dividerColor, other.dividerColor, t)!,
    );
  }
}

extension NeoThemeContext on BuildContext {
  NeoBrutalistTokens get neo =>
      Theme.of(this).extension<NeoBrutalistTokens>() ?? NeoBrutalistTokens.light;
}

class AppTheme {
  AppTheme._();

  static const _font = 'BeVietnamPro';

  /// Áp kiểu "đen bóng, sợi vàng" cho mọi nút, chip, ô nhập, hộp thoại, bảng và thanh trượt.
  static ThemeData _raised(ThemeData base, NeoBrutalistTokens neo) {
    final cs = base.colorScheme;
    final dark = neo.isDark;
    final ink = neo.inkBorder;
    final glass = GlassBox.fill(dark);
    final side = BorderSide(color: ink, width: 1);
    final white = dark ? const Color(0xFF3B3942) : const Color(0xFFF3F2F0);
    final icon = Lux.icon(dark);
    NeoRaisedBorder shape(double radius) => NeoRaisedBorder(
          shadow: neo.hardShadow,
          radius: BorderRadius.circular(radius),
          side: side,
        );
    // Nút thường: trắng viền vàng. Nút chính: đen bóng, chữ vàng.
    ButtonStyle button({required bool black, double radius = 999}) => ButtonStyle(
          shape: WidgetStatePropertyAll(LuxShape(black: black, dark: dark, radius: radius)),
          side: const WidgetStatePropertyAll(BorderSide.none),
          minimumSize: const WidgetStatePropertyAll(Size(48, 30)),
          padding: const WidgetStatePropertyAll(EdgeInsets.symmetric(horizontal: 13)),
          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
          textStyle: WidgetStatePropertyAll(
              base.textTheme.labelLarge?.copyWith(fontSize: 12.5, fontWeight: FontWeight.w800)),
          elevation: const WidgetStatePropertyAll(2),
          shadowColor: const WidgetStatePropertyAll(Color(0x66000000)),
          surfaceTintColor: const WidgetStatePropertyAll(Colors.transparent),
          backgroundColor: WidgetStateProperty.resolveWith((states) {
            final c = black ? Lux.blackMid : white;
            return states.contains(WidgetState.disabled) ? c.withValues(alpha: 0.45) : c;
          }),
          foregroundColor: WidgetStateProperty.resolveWith((states) {
            final c = black ? Lux.goldOnBlack : cs.onSurface;
            return states.contains(WidgetState.disabled) ? c.withValues(alpha: 0.5) : c;
          }),
          iconColor: WidgetStateProperty.resolveWith((states) {
            final c = black ? Lux.goldOnBlack : icon;
            return states.contains(WidgetState.disabled) ? c.withValues(alpha: 0.5) : c;
          }),
        );
    NeoInputBorder field(Color color, double width) => NeoInputBorder(
          shadow: neo.hardShadow,
          borderSide: BorderSide(color: color, width: width),
        );
    WidgetStateProperty<Color?> on(Color selected, Color other) => WidgetStateProperty.resolveWith(
        (states) => states.contains(WidgetState.selected) ? selected : other);

    return base.copyWith(
      iconTheme: base.iconTheme.copyWith(size: 20, color: icon),
      primaryIconTheme: base.primaryIconTheme.copyWith(color: icon),
      listTileTheme: ListTileThemeData(
        contentPadding: const EdgeInsets.symmetric(horizontal: 14),
        horizontalTitleGap: 10,
        iconColor: icon,
      ),
      chipTheme: ChipThemeData(
        color: on(Lux.blackMid, white),
        backgroundColor: white,
        selectedColor: Lux.blackMid,
        labelStyle: TextStyle(
          fontSize: 12.5,
          fontWeight: FontWeight.w700,
          color: WidgetStateColor.resolveWith(
              (states) => states.contains(WidgetState.selected) ? Lux.goldOnBlack : cs.onSurface),
        ),
        checkmarkColor: Lux.goldOnBlack,
        elevation: 1,
        pressElevation: 2,
        shadowColor: const Color(0x66000000),
        side: const BorderSide(color: Lux.thread, width: 1.2),
        shape: const StadiumBorder(side: BorderSide(color: Lux.thread, width: 1.2)),
      ),
      textButtonTheme: TextButtonThemeData(style: button(black: false)),
      outlinedButtonTheme: OutlinedButtonThemeData(style: button(black: false)),
      filledButtonTheme: FilledButtonThemeData(style: button(black: true)),
      elevatedButtonTheme: ElevatedButtonThemeData(style: button(black: true)),
      floatingActionButtonTheme: const FloatingActionButtonThemeData(
        backgroundColor: Lux.blackMid,
        foregroundColor: Lux.goldOnBlack,
        shape: LuxShape(black: true, strip: false, radius: 18),
      ),
      iconButtonTheme: IconButtonThemeData(
        style: button(black: false).copyWith(
          minimumSize: const WidgetStatePropertyAll(Size(30, 30)),
          padding: const WidgetStatePropertyAll(EdgeInsets.zero),
          iconSize: const WidgetStatePropertyAll(16),
          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
        ),
      ),
      cardTheme: base.cardTheme.copyWith(color: GlassBox.panel(dark), elevation: 0, shape: shape(14)),
      dialogTheme: base.dialogTheme.copyWith(backgroundColor: glass, elevation: 0, shape: shape(18)),
      popupMenuTheme: PopupMenuThemeData(color: glass, elevation: 0, shape: shape(16)),
      bottomSheetTheme: BottomSheetThemeData(
        backgroundColor: glass,
        modalBackgroundColor: glass,
        elevation: 0,
        modalElevation: 0,
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
          side: BorderSide(color: Lux.thread, width: 1),
        ),
      ),
      snackBarTheme: SnackBarThemeData(
        backgroundColor: Lux.blackMid,
        contentTextStyle: TextStyle(
            fontFamily: base.textTheme.bodyMedium?.fontFamily,
            fontSize: 13,
            color: const Color(0xFFF3EEE2)),
        actionTextColor: Lux.goldOnBlack,
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.all(Radius.circular(14)),
          side: BorderSide(color: Lux.rim, width: 1),
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: glass,
        contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        border: field(ink, 1),
        enabledBorder: field(ink, 1),
        focusedBorder: field(Lux.thread, 2),
        errorBorder: field(cs.error, 1.5),
        focusedErrorBorder: field(cs.error, 2),
        disabledBorder: field(ink.withValues(alpha: 0.3), 1.2),
      ),
      checkboxTheme: CheckboxThemeData(
        shape: const CircleBorder(),
        side: const BorderSide(color: Lux.thread, width: 1.4),
        fillColor: on(Lux.blackMid, Colors.transparent),
        checkColor: const WidgetStatePropertyAll(Lux.goldOnBlack),
      ),
      switchTheme: SwitchThemeData(
        thumbColor: on(Lux.goldOnBlack, dark ? const Color(0xFFD8D5CF) : Colors.white),
        trackColor: on(Lux.blackMid, dark ? const Color(0xFF45424C) : const Color(0xFFD7D4CF)),
        trackOutlineColor: on(Lux.rim, Lux.thread.withValues(alpha: 0.7)),
      ),
      radioTheme: RadioThemeData(fillColor: on(dark ? Lux.goldOnBlack : Lux.blackMid, Lux.thread)),
      sliderTheme: base.sliderTheme.copyWith(
        trackHeight: 6,
        trackShape: const LuxSliderTrackShape(),
        thumbShape: const LuxSliderThumbShape(),
        inactiveTrackColor: dark ? const Color(0x33FFFFFF) : const Color(0x26000000),
        activeTickMarkColor: const Color(0x80F6DC9A),
        inactiveTickMarkColor: dark ? const Color(0x55FFFFFF) : const Color(0x55000000),
        overlayColor: Lux.thread.withValues(alpha: 0.18),
        valueIndicatorColor: Lux.blackMid,
        valueIndicatorTextStyle: TextStyle(
            fontFamily: base.textTheme.bodyMedium?.fontFamily,
            fontSize: 12,
            fontWeight: FontWeight.w800,
            color: Lux.goldOnBlack),
      ),
      progressIndicatorTheme: ProgressIndicatorThemeData(
        color: Lux.thread,
        linearTrackColor: dark ? const Color(0x33FFFFFF) : const Color(0x1F000000),
      ),
    );
  }

  /// Thanh trạng thái và thanh điều hướng trong suốt (tràn viền); biểu tượng tối trên nền sáng.
  static SystemUiOverlayStyle bars(bool lightBackground) {
    final icons = lightBackground ? Brightness.dark : Brightness.light;
    return SystemUiOverlayStyle(
      statusBarColor: const Color(0x00000000),
      statusBarIconBrightness: icons,
      statusBarBrightness: lightBackground ? Brightness.light : Brightness.dark,
      systemStatusBarContrastEnforced: false,
      systemNavigationBarColor: const Color(0x00000000),
      systemNavigationBarDividerColor: const Color(0x00000000),
      systemNavigationBarIconBrightness: icons,
      systemNavigationBarContrastEnforced: false,
    );
  }

  static ThemeData light({String? font}) {
    const colors = ColorScheme.light(
      primary: Lux.ink,
      onPrimary: Lux.goldOnBlack,
      primaryContainer: Color(0xFFEFE6D0),
      onPrimaryContainer: Color(0xFF5C4A1E),
      secondary: Color(0xFF8C6D2F),
      onSecondary: Colors.white,
      secondaryContainer: Color(0xFFEFE6D0),
      onSecondaryContainer: Color(0xFF5C4A1E),
      tertiary: Lux.thread,
      onTertiary: Lux.ink,
      tertiaryContainer: Color(0xFFF3E7C6),
      onTertiaryContainer: Color(0xFF6B5117),
      error: AppColors.coralRed,
      onError: Colors.white,
      errorContainer: AppColors.coralRedSoft,
      onErrorContainer: AppColors.coralRed,
      surface: AppColors.lightCardSurface,
      onSurface: AppColors.lightLabelPrimary,
      surfaceContainerHighest: AppColors.lightSecondarySurface,
      onSurfaceVariant: AppColors.lightLabelSecondary,
      outline: AppColors.lightSeparator,
      outlineVariant: AppColors.lightSeparator,
    );
    const tokens = NeoBrutalistTokens.light;
    final base = ThemeData(
      useMaterial3: true,
      fontFamily: font ?? _font,
      brightness: Brightness.light,
      colorScheme: colors,
      scaffoldBackgroundColor: AppColors.lightBackground,
      extensions: const [tokens],
      splashFactory: InkSparkle.splashFactory,
    );
    return _raised(base, tokens);
  }

  static ThemeData dark({String? font}) {
    const colors = ColorScheme.dark(
      primary: Lux.goldOnBlack,
      onPrimary: Lux.ink,
      primaryContainer: Color(0xFF3A3122),
      onPrimaryContainer: Lux.goldOnBlack,
      secondary: Lux.rim,
      onSecondary: Lux.ink,
      secondaryContainer: Color(0xFF3A3122),
      onSecondaryContainer: Lux.goldOnBlack,
      tertiary: Lux.rim,
      onTertiary: Lux.ink,
      tertiaryContainer: Color(0xFF3A3122),
      onTertiaryContainer: Lux.goldOnBlack,
      error: AppColors.darkRed,
      onError: Colors.white,
      errorContainer: AppColors.darkRedSoft,
      onErrorContainer: AppColors.darkRed,
      surface: AppColors.darkCardSurface,
      onSurface: AppColors.darkLabelPrimary,
      surfaceContainerHighest: AppColors.darkSecondarySurface,
      onSurfaceVariant: AppColors.darkLabelSecondary,
      outline: AppColors.darkSeparator,
      outlineVariant: AppColors.darkSeparator,
    );
    const tokens = NeoBrutalistTokens.dark;
    final base = ThemeData(
      useMaterial3: true,
      fontFamily: font ?? _font,
      brightness: Brightness.dark,
      colorScheme: colors,
      scaffoldBackgroundColor: AppColors.darkBackground,
      extensions: const [tokens],
      splashFactory: InkSparkle.splashFactory,
    );
    return _raised(base, tokens);
  }
}
