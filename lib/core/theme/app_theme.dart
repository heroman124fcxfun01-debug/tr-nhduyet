import '../widgets/glass.dart';
import 'package:flutter/material.dart';
import 'app_colors.dart';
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
    accentBlue: AppColors.cobaltBlue,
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
    accentBlue: AppColors.darkBlue,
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

  /// Áp kiểu nổi khối cho mọi nút, chip, ô nhập, hộp thoại và bảng.
  static ThemeData _raised(ThemeData base, NeoBrutalistTokens neo) {
    final cs = base.colorScheme;
    final ink = neo.inkBorder;
    final glass = GlassBox.fill(neo.isDark);
    final side = BorderSide(color: ink, width: 1);
    NeoRaisedBorder shape(double radius) => NeoRaisedBorder(
          shadow: neo.hardShadow,
          radius: BorderRadius.circular(radius),
          side: side,
        );
    ButtonStyle button({Color? fill, double radius = 999}) => ButtonStyle(
          shape: WidgetStatePropertyAll(shape(radius)),
          side: WidgetStatePropertyAll(side),
          elevation: const WidgetStatePropertyAll(0),
          backgroundColor:
              fill == null ? null : WidgetStatePropertyAll(fill),
        );
    NeoInputBorder field(Color color, double width) => NeoInputBorder(
          shadow: neo.hardShadow,
          borderSide: BorderSide(color: color, width: width),
        );

    return base.copyWith(
      iconTheme: base.iconTheme.copyWith(size: 20),
      listTileTheme: const ListTileThemeData(
        contentPadding: EdgeInsets.symmetric(horizontal: 14),
        horizontalTitleGap: 10,
      ),
      chipTheme: ChipThemeData(
        backgroundColor: glass,
        selectedColor: neo.isDark ? const Color(0xFF6B4E00) : cs.tertiary,
        elevation: 0,
        pressElevation: 0,
        side: side,
        shape: shape(999),
      ),
      textButtonTheme: TextButtonThemeData(style: button(fill: glass)),
      outlinedButtonTheme:
          OutlinedButtonThemeData(style: button(fill: glass)),
      filledButtonTheme: FilledButtonThemeData(style: button()),
      elevatedButtonTheme: ElevatedButtonThemeData(style: button()),
      iconButtonTheme: IconButtonThemeData(
        style: button(fill: glass).copyWith(
          minimumSize: const WidgetStatePropertyAll(Size(34, 34)),
          padding: const WidgetStatePropertyAll(EdgeInsets.zero),
          iconSize: const WidgetStatePropertyAll(18),
          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
        ),
      ),
      cardTheme: base.cardTheme.copyWith(
          color: glass, elevation: 0, shape: shape(14)),
      dialogTheme: base.dialogTheme.copyWith(
          backgroundColor: glass, elevation: 0, shape: shape(18)),
      popupMenuTheme: PopupMenuThemeData(
          color: glass, elevation: 0, shape: shape(16)),
      bottomSheetTheme: BottomSheetThemeData(
        backgroundColor: glass,
        modalBackgroundColor: glass,
        elevation: 0,
        modalElevation: 0,
        shape: RoundedRectangleBorder(
          borderRadius:
              const BorderRadius.vertical(top: Radius.circular(22)),
          side: BorderSide(color: ink, width: 1),
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: glass,
        contentPadding:
            const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        border: field(ink, 1),
        enabledBorder: field(ink, 1),
        focusedBorder: field(cs.primary, 2),
        errorBorder: field(cs.error, 1.5),
        focusedErrorBorder: field(cs.error, 2),
        disabledBorder: field(ink.withValues(alpha: 0.3), 1.2),
      ),
      checkboxTheme: CheckboxThemeData(
        shape: const CircleBorder(),
        side: side,
      ),
    );
  }

  static SwitchThemeData _neoSwitch(Color ink) => SwitchThemeData(
        thumbColor: const WidgetStatePropertyAll(Color(0xFFF4F2EE)),
        trackOutlineColor: WidgetStatePropertyAll(ink.withValues(alpha: 0.4)),
      );

  static ThemeData light({String? font}) {
    const colors = ColorScheme.light(
      primary: AppColors.cobaltBlue,
      onPrimary: Colors.white,
      primaryContainer: AppColors.cobaltBlueSoft,
      onPrimaryContainer: AppColors.cobaltBlue,
      secondary: AppColors.emeraldGreen,
      onSecondary: Colors.white,
      secondaryContainer: AppColors.emeraldGreenSoft,
      onSecondaryContainer: Color(0xFF1A7F37),
      tertiary: AppColors.amberGold,
      onTertiary: AppColors.amberInk,
      tertiaryContainer: AppColors.amberGoldSoft,
      onTertiaryContainer: Color(0xFFB25E00),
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
      switchTheme: _neoSwitch(tokens.inkBorder),
      sliderTheme: const SliderThemeData(
        trackHeight: 8,
        thumbShape: RoundSliderThumbShape(enabledThumbRadius: 12, elevation: 4),
      ),
    );
    return _raised(base, tokens);
  }

  static ThemeData dark({String? font}) {
    const colors = ColorScheme.dark(
      primary: AppColors.darkBlue,
      onPrimary: Colors.white,
      primaryContainer: AppColors.darkBlueSoft,
      onPrimaryContainer: AppColors.darkBlue,
      secondary: AppColors.darkGreen,
      onSecondary: Colors.black,
      secondaryContainer: AppColors.darkGreenSoft,
      onSecondaryContainer: AppColors.darkGreen,
      tertiary: AppColors.darkOrange,
      onTertiary: Colors.black,
      tertiaryContainer: AppColors.darkOrangeSoft,
      onTertiaryContainer: AppColors.darkOrange,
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
      switchTheme: _neoSwitch(tokens.inkBorder),
      sliderTheme: const SliderThemeData(
        trackHeight: 8,
        thumbShape: RoundSliderThumbShape(enabledThumbRadius: 12, elevation: 4),
      ),
    );
    return _raised(base, tokens);
  }
}
