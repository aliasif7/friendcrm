import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

/// Midnight and Glow palette. Dark is the default; light is secondary.
class EmberColors {
  static const midnight = Color(0xFF1B1F3B);
  static const surfaceDark = Color(0xFF242949);
  static const surfaceRaised = Color(0xFF2E3458);
  static const borderDark = Color(0x14FFFFFF);
  static const textPrimaryDark = Color(0xFFF8F5EF);
  static const textSecondaryDark = Color(0xFFA3A9C2);
  static const accent = Color(0xFFF2C14E);
  static const accentSoft = Color(0x26F2C14E);

  static const backgroundLight = Color(0xFFF8F5EF);
  static const surfaceLight = Color(0xFFFFFFFF);
  static const textPrimaryLight = Color(0xFF1B1F3B);
  static const textSecondaryLight = Color(0xFF6B7280);
  static const accentLight = Color(0xFFD9A53A);
  static const mutedSlate = Color(0xFF6B7280);
  static const borderLight = Color(0x141B1F3B);
}

class EmberTheme {
  static const headingFamily = 'Fraunces';
  static const bodyFamily = 'Inter';
  static const motion = Duration(milliseconds: 320);
  static const motionCurve = Curves.easeOut;

  static ThemeData dark() => _build(Brightness.dark);
  static ThemeData light() => _build(Brightness.light);

  static ThemeData _build(Brightness brightness) {
    final dark = brightness == Brightness.dark;
    final bg = dark ? EmberColors.midnight : EmberColors.backgroundLight;
    final surface = dark ? EmberColors.surfaceDark : EmberColors.surfaceLight;
    final raised = dark ? EmberColors.surfaceRaised : EmberColors.surfaceLight;
    final primaryText = dark ? EmberColors.textPrimaryDark : EmberColors.textPrimaryLight;
    final secondaryText = dark ? EmberColors.textSecondaryDark : EmberColors.textSecondaryLight;
    final accent = dark ? EmberColors.accent : EmberColors.accentLight;
    final border = dark ? EmberColors.borderDark : EmberColors.borderLight;
    final error = dark ? EmberColors.textSecondaryDark : EmberColors.mutedSlate;

    final scheme = ColorScheme(
      brightness: brightness,
      primary: accent,
      onPrimary: EmberColors.midnight,
      primaryContainer: dark ? EmberColors.accentSoft : const Color(0x26D9A53A),
      onPrimaryContainer: primaryText,
      secondary: accent,
      onSecondary: EmberColors.midnight,
      secondaryContainer: raised,
      onSecondaryContainer: primaryText,
      tertiary: secondaryText,
      onTertiary: bg,
      error: error,
      onError: dark ? EmberColors.midnight : EmberColors.surfaceLight,
      surface: surface,
      onSurface: primaryText,
      onSurfaceVariant: secondaryText,
      outline: border,
      outlineVariant: border,
      shadow: const Color(0x33000000),
      scrim: const Color(0x99000000),
      inverseSurface: primaryText,
      onInverseSurface: bg,
      inversePrimary: accent,
      surfaceTint: Colors.transparent,
      surfaceContainerHighest: raised,
      surfaceContainerHigh: raised,
      surfaceContainer: surface,
      surfaceContainerLow: surface,
      surfaceContainerLowest: bg,
    );

    final baseText = TextTheme(
      displaySmall: TextStyle(
        fontFamily: headingFamily,
        fontWeight: FontWeight.w600,
        fontSize: 36,
        height: 1.25,
        color: primaryText,
      ),
      headlineSmall: TextStyle(
        fontFamily: headingFamily,
        fontWeight: FontWeight.w600,
        fontSize: 26,
        height: 1.3,
        color: primaryText,
      ),
      headlineMedium: TextStyle(
        fontFamily: headingFamily,
        fontWeight: FontWeight.w600,
        fontSize: 28,
        height: 1.3,
        color: primaryText,
      ),
      titleLarge: TextStyle(
        fontFamily: headingFamily,
        fontWeight: FontWeight.w600,
        fontSize: 22,
        height: 1.3,
        color: primaryText,
      ),
      titleMedium: TextStyle(
        fontFamily: headingFamily,
        fontWeight: FontWeight.w600,
        fontSize: 18,
        height: 1.35,
        color: primaryText,
      ),
      titleSmall: TextStyle(
        fontFamily: bodyFamily,
        fontWeight: FontWeight.w600,
        fontSize: 14,
        height: 1.4,
        color: primaryText,
      ),
      bodyLarge: TextStyle(
        fontFamily: bodyFamily,
        fontSize: 16,
        height: 1.55,
        color: primaryText,
      ),
      bodyMedium: TextStyle(
        fontFamily: bodyFamily,
        fontSize: 14,
        height: 1.55,
        color: primaryText,
      ),
      bodySmall: TextStyle(
        fontFamily: bodyFamily,
        fontSize: 12,
        height: 1.45,
        color: secondaryText,
      ),
      labelLarge: TextStyle(
        fontFamily: bodyFamily,
        fontWeight: FontWeight.w600,
        fontSize: 14,
        height: 1.3,
        color: primaryText,
      ),
      labelMedium: TextStyle(
        fontFamily: bodyFamily,
        fontSize: 12,
        height: 1.35,
        color: secondaryText,
      ),
      labelSmall: TextStyle(
        fontFamily: bodyFamily,
        fontSize: 11,
        height: 1.35,
        color: secondaryText,
      ),
    );

    final pill = RoundedRectangleBorder(borderRadius: BorderRadius.circular(999));
    final cardShape = RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(16),
      side: BorderSide(color: border),
    );

    return ThemeData(
      useMaterial3: true,
      brightness: brightness,
      colorScheme: scheme,
      scaffoldBackgroundColor: bg,
      canvasColor: bg,
      fontFamily: bodyFamily,
      textTheme: baseText,
      primaryTextTheme: baseText,
      splashFactory: InkRipple.splashFactory,
      appBarTheme: AppBarTheme(
        backgroundColor: bg,
        foregroundColor: primaryText,
        elevation: 0,
        scrolledUnderElevation: 0,
        centerTitle: false,
        systemOverlayStyle: dark ? SystemUiOverlayStyle.light : SystemUiOverlayStyle.dark,
        titleTextStyle: baseText.titleLarge,
        iconTheme: IconThemeData(color: primaryText, size: 22),
      ),
      cardTheme: CardThemeData(
        color: surface,
        elevation: dark ? 0 : 1.5,
        shadowColor: dark ? Colors.transparent : const Color(0x1A1B1F3B),
        margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
        shape: cardShape,
        clipBehavior: Clip.antiAlias,
      ),
      dividerTheme: DividerThemeData(color: border, thickness: 1, space: 24),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          backgroundColor: accent,
          foregroundColor: EmberColors.midnight,
          disabledBackgroundColor: accent.withValues(alpha: 0.4),
          disabledForegroundColor: EmberColors.midnight.withValues(alpha: 0.6),
          minimumSize: const Size(48, 48),
          padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 14),
          shape: pill,
          textStyle: const TextStyle(
            fontFamily: bodyFamily,
            fontWeight: FontWeight.w600,
            fontSize: 15,
          ),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          foregroundColor: primaryText,
          minimumSize: const Size(48, 48),
          padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 14),
          side: BorderSide(color: accent.withValues(alpha: dark ? 0.85 : 0.9)),
          shape: pill,
          textStyle: const TextStyle(
            fontFamily: bodyFamily,
            fontWeight: FontWeight.w600,
            fontSize: 15,
          ),
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          foregroundColor: accent,
          shape: pill,
          textStyle: const TextStyle(
            fontFamily: bodyFamily,
            fontWeight: FontWeight.w600,
            fontSize: 14,
          ),
        ),
      ),
      floatingActionButtonTheme: FloatingActionButtonThemeData(
        backgroundColor: accent,
        foregroundColor: EmberColors.midnight,
        elevation: dark ? 0 : 2,
        shape: pill,
        extendedTextStyle: const TextStyle(
          fontFamily: bodyFamily,
          fontWeight: FontWeight.w600,
          fontSize: 14,
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: raised,
        contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
        labelStyle: TextStyle(fontFamily: bodyFamily, color: secondaryText),
        hintStyle: TextStyle(fontFamily: bodyFamily, color: secondaryText),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(16),
          borderSide: BorderSide(color: border),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(16),
          borderSide: BorderSide(color: border),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(16),
          borderSide: BorderSide(color: accent, width: 1.2),
        ),
      ),
      chipTheme: ChipThemeData(
        backgroundColor: dark ? EmberColors.accentSoft : const Color(0x26D9A53A),
        labelStyle: TextStyle(fontFamily: bodyFamily, color: primaryText, fontSize: 12),
        side: BorderSide.none,
        shape: pill,
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
      ),
      navigationBarTheme: NavigationBarThemeData(
        backgroundColor: surface,
        indicatorColor: dark ? EmberColors.accentSoft : const Color(0x26D9A53A),
        elevation: 0,
        height: 72,
        labelTextStyle: WidgetStateProperty.resolveWith((states) {
          final selected = states.contains(WidgetState.selected);
          return TextStyle(
            fontFamily: bodyFamily,
            fontSize: 12,
            fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
            color: selected ? accent : secondaryText,
          );
        }),
        iconTheme: WidgetStateProperty.resolveWith((states) {
          final selected = states.contains(WidgetState.selected);
          return IconThemeData(color: selected ? accent : secondaryText, size: 22);
        }),
      ),
      snackBarTheme: SnackBarThemeData(
        backgroundColor: raised,
        contentTextStyle: TextStyle(fontFamily: bodyFamily, color: primaryText),
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: raised,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        titleTextStyle: baseText.titleLarge,
        contentTextStyle: baseText.bodyMedium,
      ),
      bottomSheetTheme: BottomSheetThemeData(
        backgroundColor: raised,
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(16)),
        ),
      ),
      progressIndicatorTheme: ProgressIndicatorThemeData(color: accent),
      switchTheme: SwitchThemeData(
        thumbColor: WidgetStateProperty.resolveWith((states) {
          return states.contains(WidgetState.selected) ? EmberColors.midnight : secondaryText;
        }),
        trackColor: WidgetStateProperty.resolveWith((states) {
          return states.contains(WidgetState.selected) ? accent : raised;
        }),
      ),
      listTileTheme: ListTileThemeData(
        iconColor: secondaryText,
        textColor: primaryText,
        contentPadding: const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
      ),
      pageTransitionsTheme: const PageTransitionsTheme(
        builders: {
          TargetPlatform.android: FadeUpwardsPageTransitionsBuilder(),
          TargetPlatform.iOS: CupertinoPageTransitionsBuilder(),
          TargetPlatform.linux: FadeUpwardsPageTransitionsBuilder(),
        },
      ),
    );
  }
}
