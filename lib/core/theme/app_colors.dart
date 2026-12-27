import 'package:flutter/material.dart';

/// The app's neutral roles plus one accent, forest green. Registered as a [ThemeExtension] so widgets
/// read the active variant with `context.appColors` instead of branching on
/// brightness at every call site.
class AppColors extends ThemeExtension<AppColors> {
  const AppColors({
    required this.bg,
    required this.surface,
    required this.surfaceAlt,
    required this.border,
    required this.divider,
    required this.text,
    required this.textMuted,
    required this.textDisabled,
    required this.accent,
    required this.accentFill,
    required this.onAccent,
    required this.shadow,
  });

  final Color bg;
  final Color surface;
  final Color surfaceAlt;
  final Color border;
  final Color divider;
  final Color text;
  final Color textMuted;
  final Color textDisabled;
  /// Ground under white cards, so they stand out. Dark cards already read above
  /// [bg].
  Color get ground => bg.computeLuminance() > 0.5 ? Color.alphaBlend(mutedFill(0.6), bg) : bg;

  /// Forest green for text, icons and marks: readable on [bg] and [surface].
  final Color accent;

  /// Forest green as a flat fill (buttons, selected chips), under [onAccent].
  final Color accentFill;

  /// Foreground color for content sitting on [accentFill].
  final Color onAccent;

  /// Card shadow color — pre-baked opacity (12% black light / 40% black dark).
  final Color shadow;

  /// Hairline divider — [border] at 50% of its current alpha (the mock's
  /// default `border/50`). Use for card outlines, row separators, inputs.
  Color get borderSoft => border.withValues(alpha: border.a * 0.5);

  /// Translucent muted fill: fields by default, a fainter track or a stronger
  /// selection with their own [opacity].
  Color mutedFill([double opacity = 0.6]) => surfaceAlt.withValues(alpha: opacity);

  // Quiet neutrals, faintly green in dark. Borders stay translucent in light so
  // the 50% "hairline" (divider / borderSoft) reads correctly over any surface.
  static const light = AppColors(
    bg: Color(0xFFFFFFFF),
    surface: Color(0xFFFFFFFF),
    surfaceAlt: Color(0xFFECEEED),
    border: Color(0x1A000000), // rgba(0,0,0,0.10)
    divider: Color(0x0D000000), // border at 50% → rgba(0,0,0,0.05)
    text: Color(0xFF14171A),
    textMuted: Color(0xFF666C73),
    textDisabled: Color(0xFFADB3B0),
    accent: Color(0xFF1F5C40),
    accentFill: Color(0xFF1F5C40),
    onAccent: Color(0xFFFFFFFF),
    shadow: Color(0x1F000000), // 12% black
  );

  static const dark = AppColors(
    bg: Color(0xFF0F1311),
    surface: Color(0xFF161B18), // raised surface reads above bg
    surfaceAlt: Color(0xFF252C28),
    border: Color(0xFF2D3530),
    divider: Color(0x802D3530), // border at 50%
    text: Color(0xFFF4F5F6),
    textMuted: Color(0xFFA3AAA6),
    textDisabled: Color(0xFF747C78),
    accent: Color(0xFF6FC497), // lighter than the fill, to be read as text
    accentFill: Color(0xFF2C7450),
    onAccent: Color(0xFFFFFFFF),
    shadow: Color(0x99000000), // 60% black — deeper on darker bg
  );

  /// Roles for content sitting on the forest green hero (`ForestSurface`), in
  /// both themes.
  static const onForest = AppColors(
    bg: Color(0xFF1B5239),
    surface: Color(0xFF1B5239),
    surfaceAlt: Color(0x26FFFFFF),
    border: Color(0x33FFFFFF),
    divider: Color(0x1AFFFFFF),
    text: Color(0xFFFFFFFF),
    textMuted: Color(0xFFD5E6DB),
    textDisabled: Color(0x80FFFFFF),
    accent: Color(0xFFFFFFFF),
    accentFill: Color(0xFFFFFFFF),
    onAccent: Color(0xFF1F5C40),
    shadow: Color(0x00000000),
  );

  /// Roles for content on the honey header of Budgets, one per theme. `surface`
  /// is the chosen tab.
  static const onHoneyLight = AppColors(
    bg: Color(0xFFF6D48C),
    surface: Color(0xFFFFF7E6),
    surfaceAlt: Color(0x173A2806),
    border: Color(0x333A2806),
    divider: Color(0x1A3A2806),
    text: Color(0xFF3A2806),
    textMuted: Color(0xFF654A12),
    textDisabled: Color(0x803A2806),
    accent: Color(0xFF1F5C40),
    accentFill: Color(0xFF1F5C40),
    onAccent: Color(0xFFFFFFFF),
    shadow: Color(0x00000000),
  );

  static const onHoneyDark = AppColors(
    bg: Color(0xFF4D3910),
    surface: Color(0x38FFFFFF),
    surfaceAlt: Color(0x1AFFFFFF),
    border: Color(0x33FFFFFF),
    divider: Color(0x1AFFFFFF),
    text: Color(0xFFFFF0CF),
    textMuted: Color(0xFFE3CD9A),
    textDisabled: Color(0x80FFF0CF),
    accent: Color(0xFF6FC497),
    accentFill: Color(0xFF2C7450),
    onAccent: Color(0xFFFFFFFF),
    shadow: Color(0x00000000),
  );

  /// Roles for content on the sky header of Analytics, one per theme. `accent`
  /// is the month being looked at and `textDisabled` the other ones.
  static const onSkyLight = AppColors(
    bg: Color(0xFFC3DAF3),
    surface: Color(0xFFEFF6FD),
    surfaceAlt: Color(0x170E2A47),
    border: Color(0x330E2A47),
    divider: Color(0x1A0E2A47),
    text: Color(0xFF0E2A47),
    textMuted: Color(0xFF33506E),
    textDisabled: Color(0xFFF1F7FD),
    accent: Color(0xFF2F6FBA),
    accentFill: Color(0xFF1F5C40),
    onAccent: Color(0xFFFFFFFF),
    shadow: Color(0x00000000),
  );

  static const onSkyDark = AppColors(
    bg: Color(0xFF1A3350),
    surface: Color(0x38FFFFFF),
    surfaceAlt: Color(0x1AFFFFFF),
    border: Color(0x33FFFFFF),
    divider: Color(0x1AFFFFFF),
    text: Color(0xFFE6F0FB),
    textMuted: Color(0xFFB0C6DD),
    textDisabled: Color(0xFF4F6F92),
    accent: Color(0xFF8FC1F7),
    accentFill: Color(0xFF2C7450),
    onAccent: Color(0xFFFFFFFF),
    shadow: Color(0x00000000),
  );

  @override
  AppColors copyWith({
    Color? bg,
    Color? surface,
    Color? surfaceAlt,
    Color? border,
    Color? divider,
    Color? text,
    Color? textMuted,
    Color? textDisabled,
    Color? accent,
    Color? accentFill,
    Color? onAccent,
    Color? shadow,
  }) {
    return AppColors(
      bg: bg ?? this.bg,
      surface: surface ?? this.surface,
      surfaceAlt: surfaceAlt ?? this.surfaceAlt,
      border: border ?? this.border,
      divider: divider ?? this.divider,
      text: text ?? this.text,
      textMuted: textMuted ?? this.textMuted,
      textDisabled: textDisabled ?? this.textDisabled,
      accent: accent ?? this.accent,
      accentFill: accentFill ?? this.accentFill,
      onAccent: onAccent ?? this.onAccent,
      shadow: shadow ?? this.shadow,
    );
  }

  @override
  AppColors lerp(AppColors? other, double t) {
    if (other == null) return this;
    return AppColors(
      bg: Color.lerp(bg, other.bg, t)!,
      surface: Color.lerp(surface, other.surface, t)!,
      surfaceAlt: Color.lerp(surfaceAlt, other.surfaceAlt, t)!,
      border: Color.lerp(border, other.border, t)!,
      divider: Color.lerp(divider, other.divider, t)!,
      text: Color.lerp(text, other.text, t)!,
      textMuted: Color.lerp(textMuted, other.textMuted, t)!,
      textDisabled: Color.lerp(textDisabled, other.textDisabled, t)!,
      accent: Color.lerp(accent, other.accent, t)!,
      accentFill: Color.lerp(accentFill, other.accentFill, t)!,
      onAccent: Color.lerp(onAccent, other.onAccent, t)!,
      shadow: Color.lerp(shadow, other.shadow, t)!,
    );
  }
}

/// Semantic colors tied to financial meaning (income/expense/refund/over),
/// not generic UI states. Each theme has its own readable shade; used only on the
/// specific amount/element they describe, never as large fills.
class AppSemanticColors extends ThemeExtension<AppSemanticColors> {
  const AppSemanticColors({
    required this.income,
    required this.expense,
    required this.refund,
    required this.savings,
    required this.over,
  });

  final Color income;
  final Color expense;
  final Color refund;
  final Color savings;
  final Color over;

  // Spent money is plain ink in the app (see amountColorForType): `expense` is
  // for destructive and missing-field cues, `refund` a fallback.
  static const light = AppSemanticColors(
    income: Color(0xFF1F6B47),
    expense: Color(0xFFC93A2E),
    refund: Color(0xFF9A6700),
    savings: Color(0xFF4A6B7C), // money set aside, not spent
    over: Color(0xFFC93A2E),
  );

  static const dark = AppSemanticColors(
    income: Color(0xFF6FC497),
    expense: Color(0xFFFF7A6B),
    refund: Color(0xFFE5B45C),
    savings: Color(0xFF93B5C6),
    over: Color(0xFFFF7A6B),
  );

  @override
  AppSemanticColors copyWith({Color? income, Color? expense, Color? refund, Color? savings, Color? over}) {
    return AppSemanticColors(
      income: income ?? this.income,
      expense: expense ?? this.expense,
      refund: refund ?? this.refund,
      savings: savings ?? this.savings,
      over: over ?? this.over,
    );
  }

  @override
  AppSemanticColors lerp(AppSemanticColors? other, double t) {
    if (other == null) return this;
    return AppSemanticColors(
      income: Color.lerp(income, other.income, t)!,
      expense: Color.lerp(expense, other.expense, t)!,
      refund: Color.lerp(refund, other.refund, t)!,
      savings: Color.lerp(savings, other.savings, t)!,
      over: Color.lerp(over, other.over, t)!,
    );
  }
}

/// Stretches of the month strip, on the forest green hero. What is left is a
/// gradient of its own (see `MonthStrip`).
abstract final class AppStripColors {
  static const spent = Color(0x4DFFFFFF);
  static const savings = Color(0x94FFFFFF);
  static const left = Color(0xFFD5F0E0);
  static const over = Color(0xFFFFB4A8);
  static const empty = Color(0x1FFFFFFF);
}

/// Gold: what buying the previewed wishes would do. Only for that, and always
/// beside the real figure. One set per ground it is read on.
class AppWishColors {
  const AppWishColors._({required this.text, required this.fill});

  final Color text;

  /// Stretch of a bar, switch and button, under [onFill].
  final Color fill;

  static const onFill = Color(0xFF2B1D00);

  static const light = AppWishColors._(text: Color(0xFF805B00), fill: Color(0xFFDBA520));
  static const dark = AppWishColors._(text: Color(0xFFF0C75E), fill: Color(0xFFE3B341));
  static const onForest = AppWishColors._(text: Color(0xFFF7D272), fill: Color(0xFFF0C04A));
  static const onSkyLight = AppWishColors._(text: Color(0xFF6B4700), fill: Color(0xFFDBA520));
  static const onSkyDark = AppWishColors._(text: Color(0xFFF4CF70), fill: Color(0xFFE3B341));
}

/// Pill/chip treatment: semantic color at 15% opacity as background with the
/// full color as foreground.
Color pillBackground(Color semantic) => semantic.withValues(alpha: 0.15);

/// Chart palette: up to seven series, told apart in this order around a ring
/// (colour-blind readers included), its own steps per theme. Never cycled: what
/// comes after the last one shares [rest]. Never a UI surface fill.
class AppDataColors {
  const AppDataColors._(this.series, this.rest);

  final List<Color> series;
  final Color rest;

  static const light = AppDataColors._([
    Color(0xFF1F7D4F), // green
    Color(0xFFCC8010), // ochre
    Color(0xFF3E74B8), // blue
    Color(0xFFC4553B), // brick
    Color(0xFF8FA32B), // olive
    Color(0xFF8A5AA8), // violet
    Color(0xFFD4749A), // pink
  ], Color(0xFFADB3B0));

  static const dark = AppDataColors._([
    Color(0xFF35A06B),
    Color(0xFFC9822B),
    Color(0xFF4F8AD8),
    Color(0xFFC24E38),
    Color(0xFF96A62C),
    Color(0xFF8B5FBE),
    Color(0xFFD67EA2),
  ], Color(0xFF747C78));

  Color at(int index) => index < series.length ? series[index] : rest;
}

extension AppThemeContext on BuildContext {
  /// Falls back on brightness when the extension is missing (e.g. widgets
  /// pumped under a vanilla [ThemeData] in tests).
  AppColors get appColors =>
      Theme.of(this).extension<AppColors>() ??
      (Theme.of(this).brightness == Brightness.dark ? AppColors.dark : AppColors.light);

  AppDataColors get dataColors =>
      Theme.of(this).brightness == Brightness.dark ? AppDataColors.dark : AppDataColors.light;

  AppWishColors get wishColors =>
      Theme.of(this).brightness == Brightness.dark ? AppWishColors.dark : AppWishColors.light;

  AppSemanticColors get semanticColors =>
      Theme.of(this).extension<AppSemanticColors>() ?? AppSemanticColors.light;

  /// Amount color by transaction type. Green is money coming in; spending and
  /// refunds are plain ink; savings are slate (money set aside, not spent).
  Color amountColorForType(String type) => switch (type) {
        'income' => semanticColors.income,
        'ahorro' => semanticColors.savings,
        _ => appColors.text,
      };
}
