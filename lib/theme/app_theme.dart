import 'package:flutter/material.dart';

/// CyberBully Guard design system.
///
/// One place for colours, spacing, radii and type so every screen looks like
/// the same app. Screens read these through `Theme.of(context)` and
/// `context.severity` / `context.brand` (see the extensions at the bottom)
/// instead of hard-coding `Colors.indigo` / `Colors.red` everywhere.

// ── Spacing & shape ──────────────────────────────────────────────────────────

abstract final class Space {
  static const double xxs = 2;
  static const double xs = 4;
  static const double sm = 8;
  static const double md = 12;
  static const double lg = 16;
  static const double xl = 24;
  static const double xxl = 32;
}

abstract final class Radii {
  static const double sm = 8;
  static const double md = 12;
  static const double lg = 16;
  static const double pill = 999;

  static BorderRadius get card => BorderRadius.circular(md);
  static BorderRadius get chip => BorderRadius.circular(pill);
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
  });

  final Color guardian;
  final Color child;
  final Color childContainer;
  final Color success; // text-safe green ("all good", positive deltas)
  final Color hairline;

  static const light = BrandColors(
    guardian: Color(0xFF3949AB),
    child: Color(0xFF00796B),
    childContainer: Color(0xFFE0F2F1),
    success: Color(0xFF006C10),
    hairline: Color(0xFFE7E7E7),
  );

  static const dark = BrandColors(
    guardian: Color(0xFF9FA8DA),
    child: Color(0xFF4DB6AC),
    childContainer: Color(0xFF12302D),
    success: Color(0xFF53C556),
    hairline: Color(0xFF303030),
  );

  @override
  BrandColors copyWith({
    Color? guardian,
    Color? child,
    Color? childContainer,
    Color? success,
    Color? hairline,
  }) =>
      BrandColors(
        guardian: guardian ?? this.guardian,
        child: child ?? this.child,
        childContainer: childContainer ?? this.childContainer,
        success: success ?? this.success,
        hairline: hairline ?? this.hairline,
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
    );
  }
}

// ── Theme ────────────────────────────────────────────────────────────────────

abstract final class AppTheme {
  static const Color seed = Color(0xFF3949AB);

  static ThemeData light() => _build(Brightness.light);
  static ThemeData dark() => _build(Brightness.dark);

  static ThemeData _build(Brightness brightness) {
    final isDark = brightness == Brightness.dark;
    final scheme = ColorScheme.fromSeed(seedColor: seed, brightness: brightness);
    final base = ThemeData(colorScheme: scheme, useMaterial3: true, brightness: brightness);

    final text = base.textTheme.copyWith(
      headlineSmall: base.textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.w700),
      titleLarge: base.textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w700),
      titleMedium: base.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w600),
      labelLarge: base.textTheme.labelLarge?.copyWith(fontWeight: FontWeight.w600),
    );

    return base.copyWith(
      textTheme: text,
      scaffoldBackgroundColor: isDark ? const Color(0xFF121318) : const Color(0xFFF7F7FB),
      extensions: [
        SeverityColors.standard,
        isDark ? BrandColors.dark : BrandColors.light,
      ],
      appBarTheme: AppBarTheme(
        centerTitle: false,
        elevation: 0,
        scrolledUnderElevation: 1,
        backgroundColor: scheme.surface,
        foregroundColor: scheme.onSurface,
        titleTextStyle: text.titleLarge?.copyWith(color: scheme.onSurface),
      ),
      cardTheme: CardThemeData(
        elevation: 0,
        margin: EdgeInsets.zero,
        color: scheme.surfaceContainerLow,
        shape: RoundedRectangleBorder(
          borderRadius: Radii.card,
          side: BorderSide(color: scheme.outlineVariant.withAlpha(110)),
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: scheme.surfaceContainerHighest.withAlpha(isDark ? 90 : 120),
        border: OutlineInputBorder(borderRadius: Radii.card, borderSide: BorderSide.none),
        enabledBorder: OutlineInputBorder(
          borderRadius: Radii.card,
          borderSide: BorderSide(color: scheme.outlineVariant.withAlpha(120)),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: Radii.card,
          borderSide: BorderSide(color: scheme.primary, width: 2),
        ),
        contentPadding: const EdgeInsets.symmetric(horizontal: Space.lg, vertical: Space.md + 2),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          minimumSize: const Size(64, 48),
          shape: RoundedRectangleBorder(borderRadius: Radii.card),
          textStyle: text.labelLarge?.copyWith(fontSize: 16),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          minimumSize: const Size(64, 48),
          shape: RoundedRectangleBorder(borderRadius: Radii.card),
        ),
      ),
      chipTheme: base.chipTheme.copyWith(
        shape: RoundedRectangleBorder(borderRadius: Radii.chip),
        side: BorderSide(color: scheme.outlineVariant),
      ),
      snackBarTheme: const SnackBarThemeData(behavior: SnackBarBehavior.floating),
      listTileTheme: const ListTileThemeData(
        contentPadding: EdgeInsets.symmetric(horizontal: Space.lg),
      ),
      dividerTheme: DividerThemeData(color: scheme.outlineVariant.withAlpha(120), space: 1),
    );
  }
}

extension ThemeX on BuildContext {
  ThemeData get theme => Theme.of(this);
  ColorScheme get colors => Theme.of(this).colorScheme;
  TextTheme get text => Theme.of(this).textTheme;
  SeverityColors get severity =>
      Theme.of(this).extension<SeverityColors>() ?? SeverityColors.standard;
  BrandColors get brand =>
      Theme.of(this).extension<BrandColors>() ??
      (Theme.of(this).brightness == Brightness.dark ? BrandColors.dark : BrandColors.light);
}
