import 'package:flutter/material.dart';

/// Material "shared axis (horizontal)" page transition, built from SDK
/// widgets only: the new page slides in a little from the side while fading
/// in; the old page slides the other way while fading out. Each page keeps
/// its own background behind the fading content, so there is never a dark
/// flash between them. Instant when the OS asks to remove animations.
class SharedAxisPageTransitionsBuilder extends PageTransitionsBuilder {
  const SharedAxisPageTransitionsBuilder();

  @override
  Widget buildTransitions<T>(
    PageRoute<T> route,
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
    Widget child,
  ) {
    if (MediaQuery.maybeDisableAnimationsOf(context) ?? false) return child;
    return SharedAxisTransition(
      animation: animation,
      secondaryAnimation: secondaryAnimation,
      child: child,
    );
  }
}

class SharedAxisTransition extends StatelessWidget {
  const SharedAxisTransition({
    super.key,
    required this.animation,
    required this.secondaryAnimation,
    required this.child,
  });

  final Animation<double> animation;
  final Animation<double> secondaryAnimation;
  final Widget child;

  // Tweens are built once; drive() adds no listeners until the
  // transition widgets listen, so nothing leaks across rebuilds.
  static final Animatable<double> _fadeIn =
      CurveTween(curve: const Interval(0.3, 1.0, curve: Curves.easeOut));
  static final Animatable<double> _fadeOut = Tween<double>(begin: 1, end: 0)
      .chain(CurveTween(curve: const Interval(0.0, 0.35, curve: Curves.easeIn)));
  static final Animatable<Offset> _slideIn =
      Tween<Offset>(begin: const Offset(0.06, 0), end: Offset.zero)
          .chain(CurveTween(curve: Curves.easeOutCubic));
  static final Animatable<Offset> _slideOut =
      Tween<Offset>(begin: Offset.zero, end: const Offset(-0.06, 0))
          .chain(CurveTween(curve: Curves.easeOutCubic));

  @override
  Widget build(BuildContext context) {
    final rtl = Directionality.of(context) == TextDirection.rtl;
    return FadeTransition(
      opacity: animation.drive(_fadeIn),
      child: SlideTransition(
        position: animation.drive(_slideIn),
        textDirection: rtl ? TextDirection.rtl : TextDirection.ltr,
        child: ColoredBox(
          color: Theme.of(context).scaffoldBackgroundColor,
          child: FadeTransition(
            opacity: secondaryAnimation.drive(_fadeOut),
            child: SlideTransition(
              position: secondaryAnimation.drive(_slideOut),
              textDirection: rtl ? TextDirection.rtl : TextDirection.ltr,
              child: child,
            ),
          ),
        ),
      ),
    );
  }
}
