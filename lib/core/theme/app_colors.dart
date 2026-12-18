import 'package:flutter/material.dart';

/// Swiss Neo-Brutalist 3D Paper & Bookbinder color tokens
/// Cùng bảng màu với Booknew để hai app trông như một bộ.
class AppColors {
  AppColors._();

  // Light Mode — Warm Archival Book Paper
  static const Color lightBackground = Color(0xFFF3EFE6);
  static const Color lightCardSurface = Color(0xFFFAF7F0);
  static const Color lightSecondarySurface = Color(0xFFE9E3D5);

  static const Color neoInkLight = Color(0xFF18181B);
  static const Color neoShadowLight = Color(0xFF18181B);
  static const Color neoPaperEdgeLight = Color(0xFFE6DFD0);

  // Accents
  static const Color cobaltBlue = Color(0xFF1D5CD6);
  static const Color cobaltBlueSoft = Color(0xFFE3ECFC);
  static const Color cobaltShadow = Color(0xFF0E2C6E);

  static const Color emeraldGreen = Color(0xFF16A34A);
  static const Color emeraldGreenSoft = Color(0xFFDCFCE7);
  static const Color emeraldShadow = Color(0xFF0B4F24);

  static const Color amberGold = Color(0xFFF5B82E);
  static const Color amberGoldSoft = Color(0xFFFEF3C7);
  static const Color amberInk = Color(0xFF18181B);
  static const Color amberShadow = Color(0xFF784B00);

  static const Color coralRed = Color(0xFFDC2626);
  static const Color coralRedText = Color(0xFFB91C1C);
  static const Color coralRedSoft = Color(0xFFFEE2E2);
  static const Color cloudAccent = Color(0xFFD97706);

  static const Color lightLabelPrimary = Color(0xFF18181B);
  static const Color lightLabelSecondary = Color(0xFF52525B);
  static const Color lightLabelTertiary = Color(0xFF71717A);
  static const Color lightSeparator = Color(0xFFD6D0C4);
  static const Color scrim = Color(0x88000000);

  // Dark Mode — Graphite & Slate Stone
  static const Color darkBackground = Color(0xFF141416);
  static const Color darkCardSurface = Color(0xFF1F1F23);
  static const Color darkSecondarySurface = Color(0xFF28282E);

  static const Color neoInkDark = Color(0xFF3F3F46);
  static const Color neoShadowDark = Color(0xFF09090B);
  static const Color neoPaperEdgeDark = Color(0xFF2A2A30);

  static const Color darkBlue = Color(0xFF3B82F6);
  static const Color darkBlueSoft = Color(0xFF172554);
  static const Color darkGreen = Color(0xFF22C55E);
  static const Color darkGreenSoft = Color(0xFF143521);
  static const Color darkRed = Color(0xFFEF4444);
  static const Color darkRedSoft = Color(0xFF3B1515);
  static const Color darkOrange = Color(0xFFF5B82E);
  static const Color darkOrangeSoft = Color(0xFF3D2E0A);
  static const Color darkLabelPrimary = Color(0xFFF4F1EA);
  static const Color darkLabelSecondary = Color(0xFFA1A1AA);
  static const Color darkSeparator = Color(0xFF3F3F46);

  // Reader Paper Themes
  static const Color readerBrownPaper = Color(0xFFEBDDC0);
  static const Color readerBrownInk = Color(0xFF1A140E);
  static const Color readerCreamPaper = Color(0xFFE5D5B5);
  static const Color readerWhitePaper = Color(0xFFE8E2D2);
  static const Color readerEinkPaper = Color(0xFFFAFAFA);
  static const Color readerDarkPaper = Color(0xFF141416);
  static const Color readerDarkInk = Color(0xFFF4F1EA);
  static const Color readerMatchaPaper = Color(0xFFE3ECE1);
  static const Color readerSakuraPaper = Color(0xFFF6E7E8);
  static const Color readerMistBluePaper = Color(0xFFE2EBF2);
  static const Color readerMidnightPaper = Color(0xFF121826);

  // Collection Color Swatches
  static const List<Color> collectionPalette = [
    Color(0xFFFAF7F0), // Default archival ivory
    Color(0xFFE3ECFC), // Cobalt tint
    Color(0xFFFEF3C7), // Amber parchment
    Color(0xFFDCFCE7), // Sage emerald
    Color(0xFFFEE2E2), // Vintage rose
    Color(0xFFEDE9FE), // Lavender ink
    Color(0xFFE0F2FE), // Sky linen
    Color(0xFFFFEDD5), // Terracotta cream
  ];
}
