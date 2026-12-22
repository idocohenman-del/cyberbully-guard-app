import 'package:flutter/material.dart';

import 'transitions.dart';

/// CyberBully Guard design system.
///
/// One place for colours, spacing, radii, motion and type so every screen
/// looks like the same app. Screens read these through `Theme.of(context)`
/// and `context.severity` / `context.brand` (see the extensions at the bottom)
/// instead of hard-coding `Colors.indigo` / `Colors.red` everywhere.
///
/// Palette: deep indigo (trust, the guardian side), calm teal (the child
/// side, "all good"), warm amber/coral accent (attention without panic).

// ── Spacing & shape ──────────────────────────────────────────────────────────

abstract final class Space {
  static const double xxs = 2;
  static const double xs = 4;
  static const double sm = 8;
  static const double md = 12;
  static const double lg = 16;
  static const double xl = 24;
  static const double xxl = 32;
  static const double xxxl = 48;
}

abstract final class Radii {
  /// Chart bars and other tiny shapes.
  static const double xs = 4;
  static const double sm = 10;
  static const double md = 16;
  static const double lg = 20;
  static const double xl = 28;
  static const double pill = 999;

  static BorderRadius get card => BorderRadius.circular(lg);
  static BorderRadius get field => BorderRadius.circular(md);
  static BorderRadius get button => BorderRadius.circular(md);
  static BorderRadius get hero => BorderRadius.circular(xl);
  static BorderRadius get chip => BorderRadius.circular(pill);
  static BorderRadius get small => BorderRadius.circular(sm);
  static BorderRadius get bar => BorderRadius.circular(xs);
}

/// Motion tokens. Keep UI animations short and decelerating.
abstract final class Motion {
  static const Duration fast = Duration(milliseconds: 150);
  static const Duration medium = Duration(milliseconds: 250);
  static const Duration slow = Duration(milliseconds: 400);
  static const Curve curve = Curves.easeOutCubic;
  static const Curve emphasized = Curves.easeInOutCubicEmphasized;

  /// [d], or zero when the user asked the OS to remove animations.
  static Duration of(BuildContext context, Duration d) =>
      // 1 ms, not zero: AnimatedSize throws "mutated in its own performLayout"
      // with Duration.zero (seen with Android's "Remove animations" setting).
      MediaQuery.maybeDisableAnimationsOf(context) == true ? const Duration(milliseconds: 1) : d;
}

// ── Severity ─────────────────────────────────────────────────────────────────

/// Server severity scale (api/predictor.py): 1 = low, 2 = medium, 3 = high.
/// A colour never carries the meaning alone: every use pairs it with
/// [icon] and [label] (colour-blind users, greyscale screenshots).
enum Severity {
  low(1, 'Low', Icons.info_outline),
  medium(2, 'Medium', Icons.warning_amber_rounded),
  high(3, 'High', Icons.priority_high_rounded);

  const Severity(this.level, this.label, this.icon);
  final int level;
  final String label;
  final IconData icon;

  static Severity fromLevel(int? level) {
    if (level == null) return Severity.medium;
    if (level >= 3) return Severity.high;
    if (level <= 1) return Severity.low;
    return Severity.medium;
  }

  /// Plain-language explanation shown on the alert detail screen.
  String get explanation => switch (this) {
        Severity.high =>
          'Threats, sexual messages or pressure to self-harm, or the same '
              'sender being hurtful again and again. Worth a conversation soon.',
        Severity.medium =>
          'Insults, exclusion or hateful language. Keep an eye on it and '
              'check in with your child if it continues.',
        Severity.low =>
          'Mildly unkind wording. Usually no action needed on its own.',
      };
}

/// Status colours (fixed, not themed). Low/medium use dark text on the fill;
/// high uses white text. Taken from a colour-blind-checked status palette.
@immutable
class SeverityColors extends ThemeExtension<SeverityColors> {
  const SeverityColors({
    required this.low,
    required this.medium,
    required this.high,
    required this.safe,
  });

  final Color low;
  final Color medium;
  final Color high;
  final Color safe;

  static const SeverityColors standard = SeverityColors(
    low: Color(0xFFFBB315),
    medium: Color(0xFFF18A59),
    high: Color(0xFFDC3C3D),
    safe: Color(0xFF0AAC23),
  );

  Color of(Severity s) => switch (s) {
        Severity.low => low,
        Severity.medium => medium,
        Severity.high => high,
      };

  /// Text/icon colour to use ON a filled severity background.
  Color onFill(Severity s) =>
      s == Severity.high ? Colors.white : const Color(0xFF0B0B0B);

  /// Soft tinted background for a severity (banners, icon badges).
  Color soft(Severity s, {double alpha = 0.14}) => of(s).withValues(alpha: alpha);

  @override
  SeverityColors copyWith({Color? low, Color? medium, Color? high, Color? safe}) =>
      SeverityColors(
        low: low ?? this.low,
        medium: medium ?? this.medium,
        high: high ?? this.high,
        safe: safe ?? this.safe,
      );

  @override
  SeverityColors lerp(ThemeExtension<SeverityColors>? other, double t) {
    if (other is! SeverityColors) return this;
    return SeverityColors(
      low: Color.lerp(low, other.low, t)!,
      medium: Color.lerp(medium, other.medium, t)!,
      high: Color.lerp(high, other.high, t)!,
      safe: Color.lerp(safe, other.safe, t)!,
    );
  }
}

/// Brand accents: indigo for the guardian side, a calm teal for the child side.
@immutable
class BrandColors extends ThemeExtension<BrandColors> {
  const BrandColors({
    required this.guardian,
    required this.child,
    required this.childContainer,
    required this.success,
    required this.hairline,
    required this.accent,
    required this.accentContainer,
    required this.heroStart,
    required this.heroEnd,
    required this.calmStart,
    required this.calmEnd,
  });

  final Color guardian;
  final Color child;
  final Color childContainer;
  final Color success; // text-safe green ("all good", positive deltas)
  final Color hairline;

  /// Warm accent (amber/coral) for gentle highlights, never for errors.
  final Color accent;
  final Color accentContainer;

  /// Gradient for guardian hero headers (white text on top).
  final Color heroStart;
  final Color heroEnd;

  /// Gradient for calm / child hero headers (white text on top).
  final Color calmStart;
  final Color calmEnd;

  LinearGradient get heroGradient => LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: [heroStart, heroEnd],
      );

  LinearGradient get calmGradient => LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: [calmStart, calmEnd],
      );

  static const light = BrandColors(
    guardian: Color(0xFF4338CA),
    child: Color(0xFF0F766E),
    childContainer: Color(0xFFD5F3EE),
    success: Color(0xFF0B7A2A),
    hairline: Color(0xFFE3E5EE),
    accent: Color(0xFFB45309),
    accentContainer: Color(0xFFFDEBD3),
    heroStart: Color(0xFF3730A3),
    heroEnd: Color(0xFF6D4AE0),
    calmStart: Color(0xFF0F766E),
    calmEnd: Color(0xFF0E7490),
  );

  static const dark = BrandColors(
    guardian: Color(0xFFA5B4FC),
    child: Color(0xFF5EEAD4),
    childContainer: Color(0xFF113A36),
    success: Color(0xFF5BD37A),
    hairline: Color(0xFF2A2E3B),
    accent: Color(0xFFFBBF77),
    accentContainer: Color(0xFF4A2F12),
    heroStart: Color(0xFF312E81),
    heroEnd: Color(0xFF5B3FC4),
    calmStart: Color(0xFF115E59),
    calmEnd: Color(0xFF155E75),
  );

  @override
  BrandColors copyWith({
    Color? guardian,
    Color? child,
    Color? childContainer,
    Color? success,
    Color? hairline,
    Color? accent,
    Color? accentContainer,
    Color? heroStart,
    Color? heroEnd,
    Color? calmStart,
    Color? calmEnd,
  }) =>
      BrandColors(
        guardian: guardian ?? this.guardian,
        child: child ?? this.child,
        childContainer: childContainer ?? this.childContainer,
        success: success ?? this.success,
        hairline: hairline ?? this.hairline,
        accent: accent ?? this.accent,
        accentContainer: accentContainer ?? this.accentContainer,
        heroStart: heroStart ?? this.heroStart,
        heroEnd: heroEnd ?? this.heroEnd,
        calmStart: calmStart ?? this.calmStart,
        calmEnd: calmEnd ?? this.calmEnd,
      );

  @override
  BrandColors lerp(ThemeExtension<BrandColors>? other, double t) {
    if (other is! BrandColors) return this;
    return BrandColors(
      guardian: Color.lerp(guardian, other.guardian, t)!,
      child: Color.lerp(child, other.child, t)!,
      childContainer: Color.lerp(childContainer, other.childContainer, t)!,
      success: Color.lerp(success, other.success, t)!,
      hairline: Color.lerp(hairline, other.hairline, t)!,
      accent: Color.lerp(accent, other.accent, t)!,
      accentContainer: Color.lerp(accentContainer, other.accentContainer, t)!,
      heroStart: Color.lerp(heroStart, other.heroStart, t)!,
      heroEnd: Color.lerp(heroEnd, other.heroEnd, t)!,
      calmStart: Color.lerp(calmStart, other.calmStart, t)!,
      calmEnd: Color.lerp(calmEnd, other.calmEnd, t)!,
    );
  }
}

// ── Categories ───────────────────────────────────────────────────────────────

/// Hue + icon per model category. Chips use a soft tint of the hue as the
/// background and a darker (light mode) / lighter (dark mode) shade as text,
/// and always show the category name, so colour is never the only signal.
abstract final class CategoryStyle {
  static const Map<String, Color> _hues = {
    'insult': Color(0xFFE0672E),
    'exclusion': Color(0xFF2563EB),
    'threat': Color(0xFFDC2626),
    'sexual': Color(0xFFDB2777),
    'self_harm': Color(0xFF7C3AED),
    'identity_hate': Color(0xFFB7791F),
    'bullying': Color(0xFF64748B),
  };

  static const Map<String, IconData> _icons = {
    'insult': Icons.sentiment_very_dissatisfied_outlined,
    'exclusion': Icons.person_remove_outlined,
    'threat': Icons.gpp_maybe_outlined,
    'sexual': Icons.report_outlined,
    'self_harm': Icons.healing_outlined,
    'identity_hate': Icons.do_not_disturb_on_outlined,
    'bullying': Icons.flag_outlined,
  };

  static Color hue(String key) => _hues[key] ?? const Color(0xFF64748B);
  static IconData icon(String key) => _icons[key] ?? Icons.flag_outlined;

  /// Readable text/icon colour for the category on [background]-ish surfaces.
  static Color foreground(String key, Brightness b) => b == Brightness.dark
      ? Color.lerp(hue(key), Colors.white, 0.40)!
      : Color.lerp(hue(key), Colors.black, 0.30)!;

  static Color background(String key, Brightness b) =>
      hue(key).withValues(alpha: b == Brightness.dark ? 0.24 : 0.12);
}

// ── Theme ────────────────────────────────────────────────────────────────────

abstract final class AppTheme {
  static const Color seed = Color(0xFF4338CA);

  static ThemeData light() => _build(Brightness.light);
  static ThemeData dark() => _build(Brightness.dark);

  static ColorScheme _scheme(Brightness brightness) {
    final base = ColorScheme.fromSeed(seedColor: seed, brightness: brightness);
    if (brightness == Brightness.dark) {
      return base.copyWith(
        primary: const Color(0xFFB4BCFF),
        onPrimary: const Color(0xFF1B1773),
        primaryContainer: const Color(0xFF332E92),
        onPrimaryContainer: const Color(0xFFE1E3FF),
        secondary: const Color(0xFF7FDCCD),
        onSecondary: const Color(0xFF003731),
        secondaryContainer: const Color(0xFF1C4A45),
        onSecondaryContainer: const Color(0xFFC4F1E9),
        tertiary: const Color(0xFFFFB877),
        onTertiary: const Color(0xFF4A2800),
        tertiaryContainer: const Color(0xFF5A3510),
        onTertiaryContainer: const Color(0xFFFFDCC0),
        surface: const Color(0xFF12141B),
        onSurface: const Color(0xFFE4E5EE),
        onSurfaceVariant: const Color(0xFFB3B6C6),
        surfaceContainerLowest: const Color(0xFF0D0F14),
        surfaceContainerLow: const Color(0xFF1A1D26),
        surfaceContainer: const Color(0xFF1E212B),
        surfaceContainerHigh: const Color(0xFF252935),
        surfaceContainerHighest: const Color(0xFF2E3240),
        outline: const Color(0xFF8C90A2),
        outlineVariant: const Color(0xFF3A3E4D),
      );
    }
    return base.copyWith(
      primary: const Color(0xFF4338CA),
      onPrimary: Colors.white,
      primaryContainer: const Color(0xFFE2E3FF),
      onPrimaryContainer: const Color(0xFF1E1A78),
      secondary: const Color(0xFF0F766E),
      onSecondary: Colors.white,
      secondaryContainer: const Color(0xFFD3F1EC),
      onSecondaryContainer: const Color(0xFF00332E),
      tertiary: const Color(0xFFB45309),
      onTertiary: Colors.white,
      tertiaryContainer: const Color(0xFFFDE6CC),
      onTertiaryContainer: const Color(0xFF3D1F00),
      surface: const Color(0xFFF7F8FC),
      onSurface: const Color(0xFF181A23),
      onSurfaceVariant: const Color(0xFF4F5366),
      surfaceContainerLowest: Colors.white,
      surfaceContainerLow: Colors.white,
      surfaceContainer: const Color(0xFFF0F1F8),
      surfaceContainerHigh: const Color(0xFFEAEBF4),
      surfaceContainerHighest: const Color(0xFFE2E4EF),
      outline: const Color(0xFF7A7E91),
      outlineVariant: const Color(0xFFD9DCE8),
    );
  }

  static TextTheme _text(TextTheme t) => t.copyWith(
        displaySmall: t.displaySmall?.copyWith(fontWeight: FontWeight.w800, letterSpacing: -1.0),
        headlineLarge: t.headlineLarge?.copyWith(fontWeight: FontWeight.w800, letterSpacing: -0.8),
        headlineMedium: t.headlineMedium?.copyWith(fontWeight: FontWeight.w800, letterSpacing: -0.6),
        headlineSmall: t.headlineSmall?.copyWith(fontWeight: FontWeight.w700, letterSpacing: -0.4),
        titleLarge: t.titleLarge?.copyWith(fontWeight: FontWeight.w700, letterSpacing: -0.2),
        titleMedium: t.titleMedium?.copyWith(fontWeight: FontWeight.w600, letterSpacing: 0),
        titleSmall: t.titleSmall?.copyWith(fontWeight: FontWeight.w600, letterSpacing: 0.1),
        bodyLarge: t.bodyLarge?.copyWith(height: 1.45, letterSpacing: 0.1),
        bodyMedium: t.bodyMedium?.copyWith(height: 1.4, letterSpacing: 0.1),
        bodySmall: t.bodySmall?.copyWith(height: 1.35),
        labelLarge: t.labelLarge?.copyWith(fontWeight: FontWeight.w600, letterSpacing: 0.1),
        labelMedium: t.labelMedium?.copyWith(fontWeight: FontWeight.w600),
        labelSmall: t.labelSmall?.copyWith(fontWeight: FontWeight.w600, letterSpacing: 0.3),
      );

  static ThemeData _build(Brightness brightness) {
    final isDark = brightness == Brightness.dark;
    final scheme = _scheme(brightness);
    final base = ThemeData(colorScheme: scheme, useMaterial3: true, brightness: brightness);
    final text = _text(base.textTheme);
    final brand = isDark ? BrandColors.dark : BrandColors.light;

    final buttonShape = RoundedRectangleBorder(borderRadius: Radii.button);
    final buttonText = text.labelLarge?.copyWith(fontSize: 15, fontWeight: FontWeight.w700);

    return base.copyWith(
      textTheme: text,
      scaffoldBackgroundColor: scheme.surface,
      visualDensity: VisualDensity.standard,
      extensions: [SeverityColors.standard, brand],
      pageTransitionsTheme: const PageTransitionsTheme(
        builders: <TargetPlatform, PageTransitionsBuilder>{
          TargetPlatform.android: SharedAxisPageTransitionsBuilder(),
          TargetPlatform.iOS: CupertinoPageTransitionsBuilder(),
          TargetPlatform.macOS: CupertinoPageTransitionsBuilder(),
          TargetPlatform.linux: SharedAxisPageTransitionsBuilder(),
          TargetPlatform.windows: SharedAxisPageTransitionsBuilder(),
        },
      ),
      appBarTheme: AppBarTheme(
        centerTitle: false,
        elevation: 0,
        scrolledUnderElevation: 2,
        backgroundColor: scheme.surface,
        surfaceTintColor: scheme.primary,
        foregroundColor: scheme.onSurface,
        titleTextStyle: text.titleLarge?.copyWith(
          color: scheme.onSurface,
          fontSize: 22,
          fontWeight: FontWeight.w800,
          letterSpacing: -0.4,
        ),
      ),
      cardTheme: CardThemeData(
        elevation: 0,
        margin: EdgeInsets.zero,
        color: scheme.surfaceContainerLow,
        surfaceTintColor: Colors.transparent,
        shadowColor: Colors.transparent,
        clipBehavior: Clip.antiAlias,
        shape: RoundedRectangleBorder(
          borderRadius: Radii.card,
          side: BorderSide(color: isDark ? brand.hairline : scheme.outlineVariant.withAlpha(150)),
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: isDark ? scheme.surfaceContainerHigh : scheme.surfaceContainerLowest,
        border: OutlineInputBorder(borderRadius: Radii.field, borderSide: BorderSide.none),
        enabledBorder: OutlineInputBorder(
          borderRadius: Radii.field,
          borderSide: BorderSide(color: scheme.outlineVariant),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: Radii.field,
          borderSide: BorderSide(color: scheme.primary, width: 2),
        ),
        errorBorder: OutlineInputBorder(
          borderRadius: Radii.field,
          borderSide: BorderSide(color: scheme.error),
        ),
        focusedErrorBorder: OutlineInputBorder(
          borderRadius: Radii.field,
          borderSide: BorderSide(color: scheme.error, width: 2),
        ),
        prefixIconColor: scheme.onSurfaceVariant,
        suffixIconColor: scheme.onSurfaceVariant,
        contentPadding: const EdgeInsets.symmetric(horizontal: Space.lg, vertical: Space.lg),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          minimumSize: const Size(64, 52),
          padding: const EdgeInsets.symmetric(horizontal: Space.xl),
          shape: buttonShape,
          textStyle: buttonText,
        ),
      ),
      elevatedButtonTheme: ElevatedButtonThemeData(
        style: ElevatedButton.styleFrom(
          minimumSize: const Size(64, 52),
          shape: buttonShape,
          textStyle: buttonText,
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          minimumSize: const Size(64, 52),
          padding: const EdgeInsets.symmetric(horizontal: Space.xl),
          shape: buttonShape,
          side: BorderSide(color: scheme.outlineVariant),
          textStyle: buttonText,
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          minimumSize: const Size(48, 48),
          shape: buttonShape,
          textStyle: text.labelLarge?.copyWith(fontWeight: FontWeight.w700),
        ),
      ),
      floatingActionButtonTheme: FloatingActionButtonThemeData(
        elevation: 2,
        highlightElevation: 4,
        backgroundColor: scheme.primary,
        foregroundColor: scheme.onPrimary,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(Radii.lg)),
        extendedTextStyle: buttonText,
      ),
      chipTheme: base.chipTheme.copyWith(
        shape: RoundedRectangleBorder(borderRadius: Radii.chip),
        side: BorderSide(color: scheme.outlineVariant),
        labelStyle: text.labelLarge,
        padding: const EdgeInsets.symmetric(horizontal: Space.xs, vertical: Space.xs),
      ),
      navigationBarTheme: NavigationBarThemeData(
        height: 72,
        elevation: 0,
        backgroundColor: isDark ? scheme.surfaceContainerLow : scheme.surfaceContainerLowest,
        surfaceTintColor: Colors.transparent,
        indicatorColor: scheme.primaryContainer,
        indicatorShape: RoundedRectangleBorder(borderRadius: Radii.chip),
        labelBehavior: NavigationDestinationLabelBehavior.alwaysShow,
        labelTextStyle: WidgetStateProperty.resolveWith((states) {
          final selected = states.contains(WidgetState.selected);
          return text.labelMedium?.copyWith(
            fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
            color: selected ? scheme.onSurface : scheme.onSurfaceVariant,
          );
        }),
        iconTheme: WidgetStateProperty.resolveWith((states) {
          final selected = states.contains(WidgetState.selected);
          return IconThemeData(
            size: 24,
            color: selected ? scheme.onPrimaryContainer : scheme.onSurfaceVariant,
          );
        }),
      ),
      navigationRailTheme: NavigationRailThemeData(
        backgroundColor: isDark ? scheme.surfaceContainerLow : scheme.surfaceContainerLowest,
        indicatorColor: scheme.primaryContainer,
        indicatorShape: RoundedRectangleBorder(borderRadius: Radii.chip),
        selectedIconTheme: IconThemeData(color: scheme.onPrimaryContainer),
        unselectedIconTheme: IconThemeData(color: scheme.onSurfaceVariant),
        selectedLabelTextStyle: text.labelMedium?.copyWith(
          fontWeight: FontWeight.w700,
          color: scheme.onSurface,
        ),
        unselectedLabelTextStyle: text.labelMedium?.copyWith(color: scheme.onSurfaceVariant),
      ),
      tabBarTheme: TabBarThemeData(
        dividerColor: Colors.transparent,
        indicatorSize: TabBarIndicatorSize.label,
        labelStyle: text.titleSmall?.copyWith(fontWeight: FontWeight.w700),
        unselectedLabelStyle: text.titleSmall,
      ),
      bottomSheetTheme: BottomSheetThemeData(
        backgroundColor: scheme.surfaceContainerLow,
        surfaceTintColor: Colors.transparent,
        showDragHandle: true,
        constraints: const BoxConstraints(maxWidth: 640),
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(Radii.xl)),
        ),
      ),
      dialogTheme: DialogThemeData(
        // Tablets / landscape: dialogs stay a readable width.
        constraints: const BoxConstraints(minWidth: 280, maxWidth: 560),
        iconColor: scheme.primary,
        backgroundColor: scheme.surfaceContainerLow,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(borderRadius: Radii.hero),
        titleTextStyle: text.titleLarge?.copyWith(color: scheme.onSurface),
      ),
      snackBarTheme: SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        elevation: 2,
        shape: RoundedRectangleBorder(borderRadius: Radii.field),
        backgroundColor: scheme.inverseSurface,
        contentTextStyle: text.bodyMedium?.copyWith(color: scheme.onInverseSurface),
        actionTextColor: scheme.inversePrimary,
      ),
      listTileTheme: ListTileThemeData(
        contentPadding: const EdgeInsets.symmetric(horizontal: Space.lg, vertical: Space.xxs),
        iconColor: scheme.onSurfaceVariant,
        titleTextStyle: text.titleSmall?.copyWith(
          color: scheme.onSurface,
          fontSize: 15,
        ),
        subtitleTextStyle: text.bodySmall?.copyWith(color: scheme.onSurfaceVariant),
      ),
      switchTheme: SwitchThemeData(
        thumbIcon: WidgetStateProperty.resolveWith(
          (states) => states.contains(WidgetState.selected)
              ? const Icon(Icons.check_rounded, size: 16)
              : null,
        ),
      ),
      progressIndicatorTheme: ProgressIndicatorThemeData(
        color: scheme.primary,
        linearTrackColor: scheme.surfaceContainerHighest,
        circularTrackColor: Colors.transparent,
      ),
      tooltipTheme: TooltipThemeData(
        decoration: BoxDecoration(color: scheme.inverseSurface, borderRadius: Radii.small),
        textStyle: text.labelMedium?.copyWith(color: scheme.onInverseSurface),
        waitDuration: const Duration(milliseconds: 400),
      ),
      dividerTheme: DividerThemeData(color: scheme.outlineVariant.withAlpha(140), space: 1),
      badgeTheme: BadgeThemeData(
        backgroundColor: SeverityColors.standard.high,
        textColor: Colors.white,
      ),
    );
  }
}

extension ThemeX on BuildContext {
  ThemeData get theme => Theme.of(this);
  ColorScheme get colors => Theme.of(this).colorScheme;
  TextTheme get text => Theme.of(this).textTheme;
  bool get isDark => Theme.of(this).brightness == Brightness.dark;

  /// [c] adjusted so text / small icons in it stay readable on this theme's
  /// surfaces: light colours (amber, coral) are darkened in light mode and
  /// dark ones lightened in dark mode. Mid-tone colours pass unchanged.
  Color readable(Color c) {
    final l = c.computeLuminance();
    if (isDark) return l < 0.12 ? Color.lerp(c, Colors.white, 0.45)! : c;
    return l > 0.25 ? Color.lerp(c, Colors.black, 0.38)! : c;
  }
  SeverityColors get severity =>
      Theme.of(this).extension<SeverityColors>() ?? SeverityColors.standard;
  BrandColors get brand =>
      Theme.of(this).extension<BrandColors>() ??
      (Theme.of(this).brightness == Brightness.dark ? BrandColors.dark : BrandColors.light);
}
