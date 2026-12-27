import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'app_colors.dart';
import 'app_dimens.dart';

export 'app_colors.dart';
export 'app_dimens.dart';

/// Small label above a field or beside a figure: quiet, sentence case.
TextStyle appHeaderStyle(AppColors colors, {double fontSize = 14}) => TextStyle(
      fontFamily: 'Inter',
      fontSize: fontSize,
      fontWeight: FontWeight.w500,
      color: colors.textMuted,
    );

/// Title of a stretch of a list: a day, a section.
TextStyle appSectionStyle(AppColors colors) => TextStyle(
      fontFamily: 'Inter',
      fontSize: 17,
      fontWeight: FontWeight.w700,
      letterSpacing: -0.2,
      color: colors.text,
    );

/// Display style for money and headlines: bold, tight, with tabular figures.
/// Use for balances, amounts, budget names, modal titles.
TextStyle appDisplay(
  AppColors colors, {
  required double fontSize,
  FontWeight fontWeight = FontWeight.w700,
  Color? color,
}) =>
    TextStyle(
      fontFamily: 'Inter',
      fontSize: fontSize,
      fontWeight: fontWeight,
      letterSpacing: -0.03 * fontSize,
      height: 1.0,
      color: color ?? colors.text,
      fontFeatures: const [FontFeature.tabularFigures()],
    );

/// Calm and flat: plain background, bold figures, space instead of boxes, one
/// forest green for actions. The only light in the app is on the hero.
class AppTheme {
  // Built once: the app asks for both every time the profile changes.
  static final _light = _build(AppColors.light, AppSemanticColors.light, Brightness.light);
  static final _dark = _build(AppColors.dark, AppSemanticColors.dark, Brightness.dark);

  static ThemeData light() => _light;
  static ThemeData dark() => _dark;

  /// [theme] for content on a colored header, in the roles of [colors].
  static ThemeData onHero(ThemeData theme, AppColors colors) => theme.copyWith(
        extensions: [colors, ...theme.extensions.values.where((e) => e is! AppColors)],
        textTheme: textThemeFor(colors),
        segmentedButtonTheme: SegmentedButtonThemeData(
          style: SegmentedButton.styleFrom(
            backgroundColor: colors.surfaceAlt,
            selectedBackgroundColor: colors.surface,
            foregroundColor: colors.textMuted,
            selectedForegroundColor: colors.text,
          ).merge(theme.segmentedButtonTheme.style),
        ),
      );

  static ThemeData _build(AppColors colors, AppSemanticColors semantic, Brightness brightness) {
    final textTheme = textThemeFor(colors);

    return ThemeData(
      useMaterial3: true,
      brightness: brightness,
      scaffoldBackgroundColor: colors.bg,
      extensions: [colors, semantic],
      colorScheme: ColorScheme.fromSeed(
        seedColor: colors.accentFill,
        brightness: brightness,
        primary: colors.accent,
        surface: colors.surface,
        error: semantic.expense,
      ),
      fontFamily: 'Inter',
      textTheme: textTheme,
      splashFactory: NoSplash.splashFactory,
      highlightColor: Colors.transparent,
      dividerColor: colors.divider,
      pageTransitionsTheme: const PageTransitionsTheme(
        builders: {
          TargetPlatform.android: _SlideFadeTransitionsBuilder(),
          TargetPlatform.iOS: _SlideFadeTransitionsBuilder(),
          TargetPlatform.windows: _SlideFadeTransitionsBuilder(),
          TargetPlatform.macOS: _SlideFadeTransitionsBuilder(),
          TargetPlatform.linux: _SlideFadeTransitionsBuilder(),
        },
      ),
      cardTheme: CardThemeData(
        color: colors.surface,
        elevation: 0,
        margin: EdgeInsets.zero,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(AppDimens.radiusCard)),
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: colors.surface,
        elevation: 0,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(AppDimens.radiusCard)),
      ),
      appBarTheme: AppBarTheme(
        backgroundColor: Colors.transparent,
        foregroundColor: colors.text,
        elevation: 0,
        scrolledUnderElevation: 0,
        // Said outright: the bar guesses it from its own color, and takes a
        // transparent one for a dark one.
        systemOverlayStyle: brightness == Brightness.dark ? SystemUiOverlayStyle.light : SystemUiOverlayStyle.dark,
      ),
      bottomSheetTheme: BottomSheetThemeData(
        backgroundColor: colors.surface,
        elevation: 0,
        showDragHandle: true,
        dragHandleColor: colors.textDisabled,
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(AppDimens.radiusSheet)),
        ),
      ),
      navigationBarTheme: NavigationBarThemeData(
        backgroundColor: colors.surface,
        elevation: 0,
        indicatorColor: Colors.transparent,
        surfaceTintColor: Colors.transparent,
        labelTextStyle: WidgetStateProperty.resolveWith((states) {
          final selected = states.contains(WidgetState.selected);
          return TextStyle(
            fontFamily: 'Inter',
            fontSize: 10,
            fontWeight: FontWeight.w500,
            color: selected ? colors.accent : colors.textMuted,
          );
        }),
        iconTheme: WidgetStateProperty.resolveWith((states) {
          final selected = states.contains(WidgetState.selected);
          return IconThemeData(color: selected ? colors.accent : colors.textMuted, size: 22);
        }),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: colors.mutedFill(),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(AppDimens.radiusButton),
          borderSide: BorderSide.none,
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(AppDimens.radiusButton),
          borderSide: BorderSide.none,
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(AppDimens.radiusButton),
          borderSide: BorderSide(color: colors.accent, width: 1.5),
        ),
        hintStyle: TextStyle(color: colors.textMuted),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          backgroundColor: colors.accentFill,
          foregroundColor: colors.onAccent,
          minimumSize: const Size(64, AppDimens.buttonHeight),
          elevation: 0,
          textStyle: const TextStyle(fontFamily: 'Inter', fontSize: 17, fontWeight: FontWeight.w700),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(AppDimens.radiusButton)),
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          foregroundColor: colors.accent,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(AppDimens.radiusButton)),
        ),
      ),
      segmentedButtonTheme: SegmentedButtonThemeData(
        style: SegmentedButton.styleFrom(
          side: BorderSide.none,
          backgroundColor: colors.mutedFill(0.5), // bg-muted/50 track
          selectedBackgroundColor: pillBackground(colors.accent), // as a selected chip
          foregroundColor: colors.textMuted,
          selectedForegroundColor: colors.text,
          textStyle: const TextStyle(fontFamily: 'Inter', fontSize: 14, fontWeight: FontWeight.w500),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
        ),
      ),
      chipTheme: ChipThemeData(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(AppDimens.radiusPill)),
        side: BorderSide.none,
        backgroundColor: colors.surfaceAlt,
        selectedColor: pillBackground(colors.accent),
        checkmarkColor: colors.accent,
        deleteIconColor: colors.textMuted,
        // A bare style would replace the default one and drop the app's font.
        labelStyle: TextStyle(fontFamily: 'Inter', fontSize: 14, fontWeight: FontWeight.w500, color: colors.text),
      ),
      snackBarTheme: SnackBarThemeData(
        backgroundColor: colors.surfaceAlt,
        contentTextStyle: TextStyle(fontFamily: 'Inter', fontSize: 14, color: colors.text),
        elevation: 0,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(AppDimens.radiusButton)),
      ),
      progressIndicatorTheme: ProgressIndicatorThemeData(
        color: colors.accent,
        linearTrackColor: colors.surfaceAlt,
      ),
      floatingActionButtonTheme: FloatingActionButtonThemeData(
        backgroundColor: colors.accentFill,
        foregroundColor: colors.onAccent,
        elevation: 0,
        focusElevation: 0,
        hoverElevation: 0,
        highlightElevation: 0,
        // Flat: no shadow, no gradient. Scale-on-press comes from the wrapper.
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(AppDimens.radiusButton)),
        extendedTextStyle: const TextStyle(fontFamily: 'Inter', fontSize: 16, fontWeight: FontWeight.w700),
      ),
    );
  }

  // One family: bold and tight for money/headlines (display* + headline* +
  // titleLarge), regular to semibold for UI/body. Money-bearing display styles
  // carry tabular figures.
  static TextTheme textThemeFor(AppColors colors) {
    return TextTheme(
      displayLarge: appDisplay(colors, fontSize: 48), // balance hero, entry amount
      displayMedium: appDisplay(colors, fontSize: 40), // analytics total
      displaySmall: appDisplay(colors, fontSize: 34), // amount hero / big totals
      headlineMedium: appDisplay(colors, fontSize: 28),
      headlineSmall: appDisplay(colors, fontSize: 22),
      titleLarge: appDisplay(colors, fontSize: 20), // display section titles
      titleMedium: TextStyle(fontFamily: 'Inter', fontSize: 17, fontWeight: FontWeight.w500, letterSpacing: 0, color: colors.text, height: 1.5),
      labelLarge: TextStyle(fontFamily: 'Inter', fontSize: 16, fontWeight: FontWeight.w600, letterSpacing: 0, color: colors.text, height: 1.35),
      bodyLarge: TextStyle(fontFamily: 'Inter', fontSize: 16, fontWeight: FontWeight.w400, letterSpacing: 0, color: colors.text, height: 1.5),
      bodyMedium: TextStyle(fontFamily: 'Inter', fontSize: 16, fontWeight: FontWeight.w400, letterSpacing: 0, color: colors.text, height: 1.5),
      bodySmall: TextStyle(fontFamily: 'Inter', fontSize: 14, fontWeight: FontWeight.w400, letterSpacing: 0, color: colors.textMuted, height: 1.5),
      labelSmall: TextStyle(
        fontFamily: 'Inter',
        fontSize: 12,
        fontWeight: FontWeight.w500,
        letterSpacing: 0,
        color: colors.textMuted,
      ),
    );
  }
}

/// Horizontal slide + fade for route changes (200–300ms feel, easeOutCubic).
class _SlideFadeTransitionsBuilder extends PageTransitionsBuilder {
  const _SlideFadeTransitionsBuilder();

  @override
  Widget buildTransitions<T>(
    PageRoute<T> route,
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
    Widget child,
  ) {
    final curved = CurvedAnimation(parent: animation, curve: AppDimens.animCurve);
    return FadeTransition(
      opacity: curved,
      child: SlideTransition(
        position: Tween<Offset>(begin: const Offset(0.05, 0), end: Offset.zero).animate(curved),
        child: child,
      ),
    );
  }
}
