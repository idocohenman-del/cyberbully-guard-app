import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../theme/app_theme.dart';

/// Building blocks for the 2026 look: gradient heroes, stat cards, shimmer
/// skeletons, entrance animations and press feedback. Everything here uses
/// only the Flutter SDK and respects "remove animations" in the OS settings.

/// Light haptic for primary taps (navigation, choosing an option).
void tapFeedback() => HapticFeedback.lightImpact();

/// Even lighter tick for toggles and chips.
void selectFeedback() => HapticFeedback.selectionClick();

bool _reduceMotion(BuildContext context) =>
    MediaQuery.maybeDisableAnimationsOf(context) ?? false;

// ── Shimmer skeletons ────────────────────────────────────────────────────────

/// Paints a moving highlight across every [SkeletonBox] below it. One
/// controller per Shimmer (not per box), isolated in a RepaintBoundary.
class Shimmer extends StatefulWidget {
  const Shimmer({super.key, required this.child});
  final Widget child;

  @override
  State<Shimmer> createState() => _ShimmerState();
}

class _ShimmerState extends State<Shimmer> with SingleTickerProviderStateMixin {
  late final AnimationController _ctrl = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1500),
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_reduceMotion(context)) {
      _ctrl.stop();
    } else if (!_ctrl.isAnimating) {
      _ctrl.repeat();
    }
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final dark = context.isDark;
    final base = dark ? c.surfaceContainerHigh : c.surfaceContainerHighest;
    final highlight = dark
        ? Color.lerp(base, Colors.white, 0.10)!
        : Color.lerp(base, Colors.white, 0.75)!;

    return RepaintBoundary(
      child: AnimatedBuilder(
        animation: _ctrl,
        child: widget.child,
        builder: (context, child) => ShaderMask(
          blendMode: BlendMode.srcATop,
          shaderCallback: (bounds) => LinearGradient(
            begin: Alignment.centerLeft,
            end: Alignment.centerRight,
            colors: [base, highlight, base],
            stops: const [0.35, 0.5, 0.65],
            transform: _SlideGradient(_ctrl.value * 2 - 1),
          ).createShader(bounds),
          child: child,
        ),
      ),
    );
  }
}

class _SlideGradient extends GradientTransform {
  const _SlideGradient(this.percent);
  final double percent;

  @override
  Matrix4? transform(Rect bounds, {TextDirection? textDirection}) =>
      Matrix4.translationValues(bounds.width * percent, 0, 0);
}

/// A grey placeholder shape. Its colour is replaced by the [Shimmer] above.
class SkeletonBox extends StatelessWidget {
  const SkeletonBox({
    super.key,
    this.width,
    this.height = 14,
    this.radius = 8,
    this.circle = false,
  });

  final double? width;
  final double height;
  final double radius;
  final bool circle;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: circle ? height : width,
      height: height,
      decoration: BoxDecoration(
        color: context.colors.surfaceContainerHighest,
        shape: circle ? BoxShape.circle : BoxShape.rectangle,
        borderRadius: circle ? null : BorderRadius.circular(radius),
      ),
    );
  }
}

/// Placeholder shaped like an alert / list card.
class SkeletonCard extends StatelessWidget {
  const SkeletonCard({super.key});

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.symmetric(horizontal: Space.lg, vertical: Space.xs + 2),
      padding: const EdgeInsets.all(Space.lg),
      decoration: BoxDecoration(
        borderRadius: Radii.card,
        border: Border.all(color: context.brand.hairline),
      ),
      child: const Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SkeletonBox(height: 40, circle: true),
          SizedBox(width: Space.md),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    SkeletonBox(width: 64, height: 18, radius: 9),
                    SizedBox(width: Space.sm),
                    SkeletonBox(width: 90, height: 14),
                  ],
                ),
                SizedBox(height: Space.md),
                SkeletonBox(height: 12),
                SizedBox(height: Space.sm),
                FractionallySizedBox(widthFactor: 0.7, child: SkeletonBox(height: 12)),
                SizedBox(height: Space.md),
                SkeletonBox(width: 120, height: 10),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

enum SkeletonLayout { list, dashboard }

/// Shimmering placeholder for a whole screen. Fills a bounded area with as
/// many rows as fit; in an unbounded parent it shows three.
class SkeletonView extends StatelessWidget {
  const SkeletonView({super.key, this.layout = SkeletonLayout.list, this.message});
  final SkeletonLayout layout;
  final String? message;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: message ?? 'Loading',
      liveRegion: true,
      excludeSemantics: true,
      child: LayoutBuilder(
        builder: (context, box) {
          final bounded = box.hasBoundedHeight;
          final int rows = bounded ? math.min(8, math.max(1, (box.maxHeight / 130).ceil())) : 3;
          final children = <Widget>[
            if (message != null)
              Padding(
                padding: const EdgeInsets.fromLTRB(Space.xl, Space.xl, Space.xl, Space.sm),
                child: Row(
                  children: [
                    const SizedBox.square(
                      dimension: 16,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    ),
                    const SizedBox(width: Space.md),
                    Flexible(
                      child: Text(
                        message!,
                        style: context.text.bodyMedium
                            ?.copyWith(color: context.colors.onSurfaceVariant),
                      ),
                    ),
                  ],
                ),
              ),
            Shimmer(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (layout == SkeletonLayout.dashboard) ...const [
                    Padding(
                      padding: EdgeInsets.all(Space.lg),
                      child: SkeletonBox(height: 132, radius: Radii.xl),
                    ),
                    Padding(
                      padding: EdgeInsets.symmetric(horizontal: Space.lg),
                      child: Row(
                        children: [
                          Expanded(child: SkeletonBox(height: 112, radius: Radii.lg)),
                          SizedBox(width: Space.md),
                          Expanded(child: SkeletonBox(height: 112, radius: Radii.lg)),
                        ],
                      ),
                    ),
                    SizedBox(height: Space.md),
                    Padding(
                      padding: EdgeInsets.symmetric(horizontal: Space.lg),
                      child: Row(
                        children: [
                          Expanded(child: SkeletonBox(height: 112, radius: Radii.lg)),
                          SizedBox(width: Space.md),
                          Expanded(child: SkeletonBox(height: 112, radius: Radii.lg)),
                        ],
                      ),
                    ),
                    Padding(
                      padding: EdgeInsets.all(Space.lg),
                      child: SkeletonBox(height: 150, radius: Radii.lg),
                    ),
                  ] else ...[
                    const SizedBox(height: Space.sm),
                    for (var i = 0; i < rows; i++) const SkeletonCard(),
                  ],
                ],
              ),
            ),
          ];
          final column = Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: children,
          );
          if (!bounded) return column;
          return ClipRect(
            child: SingleChildScrollView(
              physics: const NeverScrollableScrollPhysics(),
              child: column,
            ),
          );
        },
      ),
    );
  }
}

// ── Motion helpers ───────────────────────────────────────────────────────────

/// Fades and slides [child] up into place once, when first built. Use
/// [index] to stagger list items; items past [maxStaggered] appear at once
/// so long lists never feel slow.
class FadeSlideIn extends StatelessWidget {
  const FadeSlideIn({
    super.key,
    required this.child,
    this.index = 0,
    this.offset = 14,
    this.duration = Motion.medium,
    this.maxStaggered = 8,
  });

  final Widget child;
  final int index;
  final double offset;
  final Duration duration;
  final int maxStaggered;

  @override
  Widget build(BuildContext context) {
    if (_reduceMotion(context) || index > maxStaggered) return child;
    final delayMs = index * 45;
    final totalMs = duration.inMilliseconds + delayMs;
    final start = delayMs / totalMs;
    return TweenAnimationBuilder<double>(
      tween: Tween<double>(begin: 0, end: 1),
      duration: Motion.of(context, Duration(milliseconds: totalMs)),
      curve: Interval(start, 1, curve: Motion.curve),
      child: child,
      builder: (context, t, child) => Opacity(
        opacity: t,
        child: Transform.translate(offset: Offset(0, (1 - t) * offset), child: child),
      ),
    );
  }
}

/// Shrinks [child] slightly while a finger is on it: tactile feedback for
/// cards. It only listens to pointers, so InkWells inside still get taps.
class PressScale extends StatefulWidget {
  const PressScale({super.key, required this.child, this.scale = 0.97, this.enabled = true});
  final Widget child;
  final double scale;
  final bool enabled;

  @override
  State<PressScale> createState() => _PressScaleState();
}

class _PressScaleState extends State<PressScale> {
  bool _down = false;
  Offset? _origin;

  void _set(bool v) {
    if (_down != v && mounted) setState(() => _down = v);
  }

  @override
  Widget build(BuildContext context) {
    if (!widget.enabled || _reduceMotion(context)) return widget.child;
    return Listener(
      onPointerDown: (e) {
        _origin = e.position;
        _set(true);
      },
      onPointerMove: (e) {
        final o = _origin;
        if (o != null && (e.position - o).distance > 12) _set(false);
      },
      onPointerUp: (_) => _set(false),
      onPointerCancel: (_) => _set(false),
      child: AnimatedScale(
        scale: _down ? widget.scale : 1,
        duration: Motion.of(context, Motion.fast),
        curve: Motion.curve,
        child: widget.child,
      ),
    );
  }
}

/// Cross-fades between loading / error / content. Give each state a
/// distinct [stateKey] (e.g. 'loading', 'error', 'content').
class StateSwitcher extends StatelessWidget {
  const StateSwitcher({super.key, required this.stateKey, required this.child});
  final Object stateKey;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return AnimatedSwitcher(
      duration: Motion.of(context, Motion.medium),
      switchInCurve: Motion.curve,
      switchOutCurve: Curves.easeInCubic,
      layoutBuilder: (current, previous) => Stack(
        fit: StackFit.passthrough,
        alignment: Alignment.topCenter,
        children: [...previous, ?current],
      ),
      transitionBuilder: (child, anim) => FadeTransition(opacity: anim, child: child),
      child: KeyedSubtree(key: ValueKey<Object>(stateKey), child: child),
    );
  }
}

/// A number that counts up/down to its new value.
class AnimatedCount extends StatelessWidget {
  const AnimatedCount(this.value, {super.key, this.style});
  final int value;
  final TextStyle? style;

  @override
  Widget build(BuildContext context) {
    if (_reduceMotion(context)) return Text('$value', style: style);
    return TweenAnimationBuilder<double>(
      tween: Tween<double>(begin: 0, end: value.toDouble()),
      duration: Motion.of(context, const Duration(milliseconds: 700)),
      curve: Motion.curve,
      builder: (context, v, _) => Text(
        '${v.round()}',
        style: style,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
      ),
    );
  }
}

// ── Surfaces ─────────────────────────────────────────────────────────────────

/// Rounded square with a soft tint of [color] and an icon in [color].
class IconBadge extends StatelessWidget {
  const IconBadge(this.icon, {super.key, this.color, this.size = 40, this.background});
  final IconData icon;
  final Color? color;
  final double size;
  final Color? background;

  @override
  Widget build(BuildContext context) {
    final base = color ?? context.colors.primary;
    final fg = context.readable(base);
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: background ?? base.withValues(alpha: context.isDark ? 0.22 : 0.14),
        borderRadius: BorderRadius.circular(size * 0.32),
      ),
      child: ExcludeSemantics(child: Icon(icon, size: size * 0.55, color: fg)),
    );
  }
}

/// Big rounded gradient card with white text: the top of a screen.
class GradientHero extends StatelessWidget {
  const GradientHero({
    super.key,
    required this.title,
    this.subtitle,
    this.icon,
    this.gradient,
    this.trailing,
    this.footer,
    this.onTap,
    this.semanticLabel,
  });

  final String title;
  final String? subtitle;
  final IconData? icon;
  final Gradient? gradient;
  final Widget? trailing;
  final Widget? footer;
  final VoidCallback? onTap;
  final String? semanticLabel;

  @override
  Widget build(BuildContext context) {
    final g = gradient ?? context.brand.heroGradient;
    final shadow = g.colors.last.withValues(alpha: context.isDark ? 0.0 : 0.25);

    final content = Padding(
      padding: const EdgeInsets.all(Space.xl),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              if (icon != null) ...[
                Container(
                  width: 52,
                  height: 52,
                  decoration: BoxDecoration(
                    color: Colors.white.withValues(alpha: 0.18),
                    borderRadius: BorderRadius.circular(Radii.md),
                    border: Border.all(color: Colors.white.withValues(alpha: 0.22)),
                  ),
                  child: Icon(icon, color: Colors.white, size: 28),
                ),
                const SizedBox(width: Space.lg),
              ],
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: context.text.titleLarge?.copyWith(
                        color: Colors.white,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    if (subtitle != null) ...[
                      const SizedBox(height: Space.xs),
                      Text(
                        subtitle!,
                        style: context.text.bodyMedium
                            ?.copyWith(color: Colors.white.withValues(alpha: 0.88)),
                      ),
                    ],
                  ],
                ),
              ),
              if (trailing != null) ...[const SizedBox(width: Space.sm), trailing!],
            ],
          ),
          if (footer != null) ...[const SizedBox(height: Space.lg), footer!],
        ],
      ),
    );

    final card = DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: Radii.hero,
        boxShadow: [BoxShadow(color: shadow, blurRadius: 24, offset: const Offset(0, 10))],
      ),
      child: ClipRRect(
        borderRadius: Radii.hero,
        child: DecoratedBox(
          decoration: BoxDecoration(gradient: g),
          child: Stack(
            children: [
              const Positioned(
                right: -48,
                top: -56,
                child: _Bubble(size: 170, alpha: 0.09),
              ),
              const Positioned(
                right: 48,
                bottom: -80,
                child: _Bubble(size: 140, alpha: 0.06),
              ),
              Material(
                type: MaterialType.transparency,
                child: InkWell(
                  onTap: onTap == null
                      ? null
                      : () {
                          tapFeedback();
                          onTap!();
                        },
                  splashColor: Colors.white.withValues(alpha: 0.12),
                  highlightColor: Colors.white.withValues(alpha: 0.06),
                  child: content,
                ),
              ),
            ],
          ),
        ),
      ),
    );

    return Semantics(
      container: true,
      button: onTap != null,
      label: semanticLabel,
      child: PressScale(enabled: onTap != null, scale: 0.985, child: card),
    );
  }
}

class _Bubble extends StatelessWidget {
  const _Bubble({required this.size, required this.alpha});
  final double size;
  final double alpha;

  @override
  Widget build(BuildContext context) {
    return IgnorePointer(
      child: Container(
        width: size,
        height: size,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: Colors.white.withValues(alpha: alpha),
        ),
      ),
    );
  }
}

/// Small white pill for use on a [GradientHero] footer.
class HeroPill extends StatelessWidget {
  const HeroPill({super.key, required this.icon, required this.label});
  final IconData icon;
  final String label;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: Space.md, vertical: 6),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.16),
        borderRadius: Radii.chip,
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 14, color: Colors.white),
          const SizedBox(width: Space.xs + Space.xxs),
          Flexible(
            child: Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: context.text.labelMedium?.copyWith(color: Colors.white),
            ),
          ),
        ],
      ),
    );
  }
}

/// Metric tile: tinted icon, big number, label and an optional note.
class StatCard extends StatelessWidget {
  const StatCard({
    super.key,
    required this.label,
    required this.value,
    this.count,
    this.icon,
    this.color,
    this.note,
    this.noteColor,
    this.noteIcon,
    this.onTap,
    this.small = false,
  });

  final String label;

  /// Text shown when [count] is null (e.g. an app name).
  final String value;

  /// When set, the value animates as a number.
  final int? count;
  final IconData? icon;
  final Color? color;
  final String? note;
  final Color? noteColor;
  final IconData? noteIcon;
  final VoidCallback? onTap;
  final bool small;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final valueStyle = (small ? context.text.titleLarge : context.text.headlineMedium)
        ?.copyWith(fontWeight: FontWeight.w800, color: c.onSurface);

    return Semantics(
      label: '$label: $value${note == null ? '' : ', $note'}',
      button: onTap != null,
      excludeSemantics: true,
      child: PressScale(
        enabled: onTap != null,
        child: Card(
          child: InkWell(
            onTap: onTap == null
                ? null
                : () {
                    tapFeedback();
                    onTap!();
                  },
            child: Padding(
              padding: const EdgeInsets.all(Space.lg),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Row(
                    children: [
                      if (icon != null) IconBadge(icon!, color: color, size: 36),
                      const Spacer(),
                      if (onTap != null)
                        Icon(Icons.chevron_right_rounded, size: 18, color: c.onSurfaceVariant),
                    ],
                  ),
                  const SizedBox(height: Space.md),
                  if (count != null)
                    AnimatedCount(count!, style: valueStyle)
                  else
                    Text(
                      value,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: valueStyle,
                    ),
                  const SizedBox(height: Space.xxs),
                  Text(
                    label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: context.text.labelLarge?.copyWith(color: c.onSurfaceVariant),
                  ),
                  if (note != null) ...[
                    const SizedBox(height: Space.xs),
                    Row(
                      children: [
                        if (noteIcon != null) ...[
                          Icon(noteIcon, size: 14, color: noteColor ?? c.onSurfaceVariant),
                          const SizedBox(width: Space.xxs),
                        ],
                        Expanded(
                          child: Text(
                            note!,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: context.text.labelSmall
                                ?.copyWith(color: noteColor ?? c.onSurfaceVariant),
                          ),
                        ),
                      ],
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Circle with the first letter of [name] on a soft tint.
class InitialAvatar extends StatelessWidget {
  const InitialAvatar(this.name, {super.key, this.radius = 20, this.color, this.background});
  final String name;
  final double radius;
  final Color? color;
  final Color? background;

  @override
  Widget build(BuildContext context) {
    final fg = color ?? context.brand.child;
    final trimmed = name.trim();
    // Decorative: the name is always shown next to it, so screen readers
    // shouldn't read the initial on its own.
    return ExcludeSemantics(
      child: CircleAvatar(
      radius: radius,
      backgroundColor: background ?? context.brand.childContainer,
      child: Text(
        trimmed.isEmpty ? '?' : trimmed[0].toUpperCase(),
        style: TextStyle(color: fg, fontWeight: FontWeight.w800, fontSize: radius * 0.8),
      ),
    ),
    );
  }
}

/// Inline message box: icon + text on a soft tint. For errors, notes, tips.
class TonalBanner extends StatelessWidget {
  const TonalBanner({
    super.key,
    required this.icon,
    required this.text,
    required this.color,
    required this.onColor,
    this.action,
  });

  final IconData icon;
  final String text;
  final Color color;
  final Color onColor;
  final Widget? action;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      liveRegion: true,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: Space.lg, vertical: Space.md),
        decoration: BoxDecoration(color: color, borderRadius: Radii.field),
        child: Row(
          // Long (friendly) messages wrap; the icon stays by the first line.
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.only(top: 1),
              child: Icon(icon, color: onColor, size: 20),
            ),
            const SizedBox(width: Space.md),
            Expanded(
              child: Text(text, style: context.text.bodyMedium?.copyWith(color: onColor)),
            ),
            ?action,
          ],
        ),
      ),
    );
  }
}

/// Full-bleed gradient header for sign-in screens. Leaves [overlap] px of
/// extra gradient at the bottom so a form card can sit over its edge.
class AuthHeader extends StatelessWidget {
  const AuthHeader({
    super.key,
    required this.title,
    this.subtitle,
    this.icon = Icons.shield_rounded,
    this.overlap = 48,
    this.gradient,
    this.footer,
  });

  final String title;
  final String? subtitle;
  final IconData icon;
  final double overlap;
  final Gradient? gradient;

  /// Optional row under the subtitle (e.g. trust pills).
  final Widget? footer;

  @override
  Widget build(BuildContext context) {
    final top = MediaQuery.paddingOf(context).top;
    const radius = BorderRadius.vertical(bottom: Radius.circular(36));
    return ClipRRect(
      borderRadius: radius,
      child: DecoratedBox(
        decoration: BoxDecoration(gradient: gradient ?? context.brand.heroGradient),
        child: Stack(
          children: [
            const Positioned(left: -60, top: -40, child: _Bubble(size: 200, alpha: 0.07)),
            const Positioned(right: -50, bottom: -30, child: _Bubble(size: 180, alpha: 0.08)),
            Padding(
              padding: EdgeInsets.fromLTRB(Space.xl, top + Space.xxl, Space.xl, Space.xxl + overlap),
              child: FadeSlideIn(
                child: Column(
                  children: [
                    Center(
                      child: Container(
                        width: 84,
                        height: 84,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: Colors.white.withValues(alpha: 0.16),
                          border: Border.all(color: Colors.white.withValues(alpha: 0.28), width: 1.5),
                        ),
                        child: Icon(icon, size: 44, color: Colors.white),
                      ),
                    ),
                    const SizedBox(height: Space.lg),
                    Text(
                      title,
                      textAlign: TextAlign.center,
                      style: context.text.headlineMedium?.copyWith(color: Colors.white),
                    ),
                    if (subtitle != null) ...[
                      const SizedBox(height: Space.xs),
                      Text(
                        subtitle!,
                        textAlign: TextAlign.center,
                        style: context.text.bodyLarge
                            ?.copyWith(color: Colors.white.withValues(alpha: 0.86)),
                      ),
                    ],
                    if (footer != null) ...[const SizedBox(height: Space.lg), footer!],
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Big round status indicator with a slow "breathing" halo (static when the
/// OS asks for reduced motion). Used for the child's protection status.
class StatusOrb extends StatefulWidget {
  const StatusOrb({
    super.key,
    required this.icon,
    required this.color,
    this.pulse = true,
    this.size = 148,
  });

  final IconData icon;
  final Color color;
  final bool pulse;
  final double size;

  @override
  State<StatusOrb> createState() => _StatusOrbState();
}

class _StatusOrbState extends State<StatusOrb> with SingleTickerProviderStateMixin {
  late final AnimationController _ctrl = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 2600),
  );

  void _sync() {
    final animate = widget.pulse && !_reduceMotion(context);
    if (animate && !_ctrl.isAnimating) {
      _ctrl.repeat(reverse: true);
    } else if (!animate && _ctrl.isAnimating) {
      _ctrl
        ..stop()
        ..value = 0;
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _sync();
  }

  @override
  void didUpdateWidget(StatusOrb oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.pulse != widget.pulse) _sync();
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final size = widget.size;
    final color = widget.color;
    final dark = context.isDark;
    final top = dark ? Color.lerp(color, Colors.black, 0.35)! : color;
    final deep = Color.lerp(color, Colors.black, dark ? 0.55 : 0.22)!;
    return ExcludeSemantics(
      child: RepaintBoundary(
        child: SizedBox.square(
          dimension: size,
          child: AnimatedBuilder(
            animation: _ctrl,
            builder: (context, child) {
              final t = Curves.easeInOut.transform(_ctrl.value);
              return Stack(
                alignment: Alignment.center,
                children: [
                  Transform.scale(
                    scale: 0.94 + 0.06 * t,
                    child: Container(
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: color.withValues(alpha: 0.07 + 0.05 * t),
                      ),
                    ),
                  ),
                  Container(
                    width: size * 0.78,
                    height: size * 0.78,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: color.withValues(alpha: 0.14),
                    ),
                  ),
                  child!,
                ],
              );
            },
            child: AnimatedContainer(
              duration: Motion.of(context, Motion.medium),
              width: size * 0.56,
              height: size * 0.56,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                gradient: LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: [top, deep],
                ),
                boxShadow: [
                  BoxShadow(
                    color: color.withValues(alpha: 0.35),
                    blurRadius: 24,
                    offset: const Offset(0, 8),
                  ),
                ],
              ),
              child: Icon(widget.icon, color: Colors.white, size: size * 0.3),
            ),
          ),
        ),
      ),
    );
  }
}

/// Rounded card that groups settings rows with inset dividers.
class SettingsGroup extends StatelessWidget {
  const SettingsGroup({super.key, required this.children, this.padding});
  final List<Widget> children;
  final EdgeInsetsGeometry? padding;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: padding ?? const EdgeInsets.symmetric(horizontal: Space.lg),
      child: Card(
        child: Column(
          children: [
            for (var i = 0; i < children.length; i++) ...[
              if (i > 0) const Divider(indent: 72),
              children[i],
            ],
          ],
        ),
      ),
    );
  }
}

/// Settings row: tinted icon badge, title, optional subtitle, chevron.
class SettingsTile extends StatelessWidget {
  const SettingsTile({
    super.key,
    required this.icon,
    required this.title,
    this.subtitle,
    this.color,
    this.onTap,
    this.trailing,
    this.destructive = false,
    this.external = false,
  });

  final IconData icon;
  final String title;
  final String? subtitle;
  final Color? color;
  final VoidCallback? onTap;
  final Widget? trailing;
  final bool destructive;

  /// Opens something outside the app (shows an "open" arrow).
  final bool external;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final tint = destructive ? c.error : (color ?? c.primary);
    return ListTile(
      contentPadding: const EdgeInsets.symmetric(horizontal: Space.lg, vertical: Space.xs),
      leading: IconBadge(icon, color: tint),
      title: Text(title, style: destructive ? TextStyle(color: c.error) : null),
      subtitle: subtitle == null ? null : Text(subtitle!),
      trailing: trailing ??
          (onTap == null
              ? null
              : Icon(
                  external ? Icons.open_in_new : Icons.chevron_right_rounded,
                  size: external ? 18 : 24,
                  color: c.onSurfaceVariant,
                )),
      onTap: onTap == null
          ? null
          : () {
              tapFeedback();
              onTap!();
            },
    );
  }
}

/// Friendly illustration for empty states, composed from icons and soft
/// shapes only (no image assets): a tinted disc with the main icon, a small
/// badge with [badgeIcon], and a few floating dots and sparkles.
class EmptyArt extends StatelessWidget {
  const EmptyArt({
    super.key,
    required this.icon,
    this.color,
    this.badgeIcon,
    this.size = 140,
  });

  final IconData icon;
  final Color? color;
  final IconData? badgeIcon;
  final double size;

  @override
  Widget build(BuildContext context) {
    final tint = color ?? context.colors.primary;
    final fg = context.readable(tint);
    final dark = context.isDark;
    final accent = context.brand.accent;
    Widget dot(double d, Color c, double a) => Container(
          width: d,
          height: d,
          decoration: BoxDecoration(shape: BoxShape.circle, color: c.withValues(alpha: a)),
        );
    return ExcludeSemantics(
      child: SizedBox.square(
        dimension: size,
        child: Stack(
          clipBehavior: Clip.none,
          children: [
            // outer halo
            Positioned.fill(child: dot(size, tint, dark ? 0.10 : 0.07)),
            // inner disc with a soft gradient
            Center(
              child: Container(
                width: size * 0.66,
                height: size * 0.66,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  gradient: LinearGradient(
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                    colors: [
                      tint.withValues(alpha: dark ? 0.30 : 0.20),
                      tint.withValues(alpha: dark ? 0.14 : 0.08),
                    ],
                  ),
                ),
                child: Icon(icon, size: size * 0.30, color: fg),
              ),
            ),
            // floating decorations
            Positioned(top: size * 0.04, left: size * 0.12, child: dot(size * 0.07, accent, 0.55)),
            Positioned(top: size * 0.16, right: size * 0.02, child: dot(size * 0.05, tint, 0.45)),
            Positioned(
              bottom: size * 0.10,
              left: size * 0.02,
              child: dot(size * 0.045, context.brand.child, 0.5),
            ),
            Positioned(
              top: size * 0.0,
              right: size * 0.20,
              child: Icon(Icons.star_rounded, size: size * 0.11, color: accent.withValues(alpha: 0.7)),
            ),
            if (badgeIcon != null)
              Positioned(
                right: size * 0.10,
                bottom: size * 0.10,
                child: Container(
                  width: size * 0.28,
                  height: size * 0.28,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: dark ? context.colors.surfaceContainerHigh : Colors.white,
                    border: Border.all(color: tint.withValues(alpha: 0.35), width: 1.5),
                    boxShadow: dark
                        ? null
                        : [
                            BoxShadow(
                              color: tint.withValues(alpha: 0.18),
                              blurRadius: 10,
                              offset: const Offset(0, 4),
                            ),
                          ],
                  ),
                  child: Icon(badgeIcon, size: size * 0.15, color: fg),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

/// Wraps a SegmentedButton (or any fixed-width row of options) so that with
/// large text it scrolls sideways instead of overflowing; at normal sizes it
/// is left as is (full width).
class AdaptiveSegments extends StatelessWidget {
  const AdaptiveSegments({super.key, required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final large = MediaQuery.textScalerOf(context).scale(10) > 12.5;
    if (!large) return child;
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: child,
    );
  }
}

/// "Step 2 of 3" label with an animated progress bar.
class StepProgress extends StatelessWidget {
  const StepProgress({super.key, required this.done, required this.total, this.color});
  final int done;
  final int total;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final tint = color ?? context.colors.primary;
    final value = total <= 0 ? 0.0 : (done / total).clamp(0.0, 1.0);
    final label = done >= total ? 'All steps done' : 'Step ${done + 1} of $total';
    return Semantics(
      label: label,
      excludeSemantics: true,
      // Label above the bar: side by side overflowed at large text sizes.
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(label,
              style: context.text.labelLarge?.copyWith(color: context.readable(tint))),
          const SizedBox(height: Space.sm),
          SizedBox(
            child: ClipRRect(
              borderRadius: Radii.chip,
              child: TweenAnimationBuilder<double>(
                tween: Tween<double>(begin: 0, end: value),
                duration: Motion.of(context, const Duration(milliseconds: 500)),
                curve: Motion.curve,
                builder: (context, v, _) => LinearProgressIndicator(
                  value: v,
                  minHeight: 6,
                  color: tint,
                  backgroundColor: context.colors.surfaceContainerHighest,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Numbered vertical stepper. Steps before [current] show a check, the
/// current one is highlighted, later ones are outlined. A line joins them.
class StepList extends StatelessWidget {
  const StepList({super.key, required this.steps, this.current = 0, this.color});
  final List<String> steps;
  final int current;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final tint = color ?? c.primary;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (var i = 0; i < steps.length; i++)
          FadeSlideIn(
            index: i,
            child: IntrinsicHeight(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  SizedBox(
                    width: 30,
                    child: Column(
                      children: [
                        AnimatedContainer(
                          duration: Motion.of(context, Motion.medium),
                          width: 30,
                          height: 30,
                          alignment: Alignment.center,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            color: i < current
                                ? tint
                                : i == current
                                    ? tint.withValues(alpha: context.isDark ? 0.28 : 0.16)
                                    : Colors.transparent,
                            border: Border.all(
                              color: i <= current ? tint : c.outlineVariant,
                              width: 1.5,
                            ),
                          ),
                          child: i < current
                              ? Icon(Icons.check_rounded,
                                  size: 18,
                                  color: context.isDark ? Colors.black : Colors.white)
                              : Text(
                                  '${i + 1}',
                                  style: context.text.labelLarge?.copyWith(
                                    fontWeight: FontWeight.w800,
                                    color: i == current
                                        ? context.readable(tint)
                                        : c.onSurfaceVariant,
                                  ),
                                ),
                        ),
                        if (i < steps.length - 1)
                          Expanded(
                            child: Container(
                              width: 2,
                              margin: const EdgeInsets.symmetric(vertical: Space.xxs),
                              color: i < current ? tint : c.outlineVariant,
                            ),
                          ),
                      ],
                    ),
                  ),
                  const SizedBox(width: Space.md),
                  Expanded(
                    child: Padding(
                      padding: EdgeInsets.only(
                          top: 5, bottom: i < steps.length - 1 ? Space.lg : 0),
                      child: Text(
                        steps[i],
                        style: context.text.bodyMedium?.copyWith(
                          color: i < current ? c.onSurfaceVariant : c.onSurface,
                          fontWeight: i == current ? FontWeight.w600 : null,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
      ],
    );
  }
}

/// Thin progress line for the bottom of an AppBar: "showing saved data,
/// fresh data is on its way". Invisible (and not animating) when idle.
class UpdatingBar extends StatelessWidget implements PreferredSizeWidget {
  const UpdatingBar({super.key, required this.listenable, required this.isActive});

  /// Rebuilds when this notifies (e.g. the AlertsController).
  final Listenable listenable;

  /// Whether an update is running right now.
  final bool Function() isActive;

  @override
  Size get preferredSize => const Size.fromHeight(3);

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: listenable,
      builder: (context, _) {
        final on = isActive();
        return Semantics(
          liveRegion: true,
          label: on ? 'Updating' : null,
          child: AnimatedOpacity(
            opacity: on ? 1 : 0,
            duration: Motion.of(context, Motion.medium),
            child: SizedBox(
              height: 3,
              child: on
                  ? LinearProgressIndicator(
                      minHeight: 3,
                      backgroundColor: Colors.transparent,
                      color: context.colors.primary.withValues(alpha: 0.8),
                    )
                  : null,
            ),
          ),
        );
      },
    );
  }
}

/// Comfortable reading width on tablets and landscape: content is centred
/// and capped at [maxWidth]; on phones it is passed through unchanged.
class ReadableWidth extends StatelessWidget {
  const ReadableWidth({super.key, required this.child, this.maxWidth = 640});
  final Widget child;
  final double maxWidth;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, box) {
        if (!box.hasBoundedWidth || box.maxWidth <= maxWidth + 40) return child;
        return Align(
          alignment: Alignment.topCenter,
          child: ConstrainedBox(
            constraints: BoxConstraints(maxWidth: maxWidth),
            child: child,
          ),
        );
      },
    );
  }
}
