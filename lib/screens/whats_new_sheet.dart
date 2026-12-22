import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../services/session.dart';
import '../services/whats_new.dart';
import '../theme/app_theme.dart';
import '../widgets/common.dart';

/// Shows the "What's new" sheet once after an update. Call after the first
/// frame with the app's navigator key (main.dart).
Future<void> maybeShowWhatsNew(GlobalKey<NavigatorState> navigatorKey) async {
  final p = await SharedPreferences.getInstance();
  final show = WhatsNew.shouldShow(seen: p.getInt(WhatsNew.prefKey), signedIn: Session.isSignedIn);
  await p.setInt(WhatsNew.prefKey, WhatsNew.version);
  if (!show) return;
  await Future<void>.delayed(const Duration(milliseconds: 900)); // let the home screen settle
  final ctx = navigatorKey.currentState?.overlay?.context;
  if (ctx == null || !ctx.mounted || !Session.isSignedIn) return;
  await showModalBottomSheet<void>(
    context: ctx,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (_) => WhatsNewSheet(guardian: Session.isGuardian),
  );
}

class WhatsNewSheet extends StatelessWidget {
  const WhatsNewSheet({super.key, required this.guardian});
  final bool guardian;

  static IconData _icon(String name) => switch (name) {
        'checklist' => Icons.checklist,
        'notifications' => Icons.notifications_active_outlined,
        'search' => Icons.search,
        'cloud_off' => Icons.cloud_off_outlined,
        'history' => Icons.history,
        'fact_check' => Icons.fact_check_outlined,
        'volunteer' => Icons.volunteer_activism_outlined,
        'support' => Icons.support_agent,
        _ => Icons.star_outline,
      };

  @override
  Widget build(BuildContext context) {
    final items = WhatsNew.itemsFor(guardian: guardian);
    final accent = guardian ? context.colors.primary : context.brand.child;
    return SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(Space.xl, 0, Space.xl, Space.xl),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            FadeSlideIn(
              child: GradientHero(
                icon: Icons.new_releases_outlined,
                title: 'What\'s new',
                subtitle: 'A few things got better since last time.',
                gradient: guardian ? context.brand.heroGradient : context.brand.calmGradient,
              ),
            ),
            const SizedBox(height: Space.xl),
            for (var i = 0; i < items.length; i++)
              FadeSlideIn(
                index: i + 1,
                child: Padding(
                padding: const EdgeInsets.only(bottom: Space.lg),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    IconBadge(_icon(items[i].icon), color: accent),
                    const SizedBox(width: Space.md),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(items[i].title, style: context.text.titleSmall),
                          const SizedBox(height: Space.xxs),
                          Text(items[i].body,
                              style: context.text.bodyMedium
                                  ?.copyWith(color: context.colors.onSurfaceVariant)),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              ),
            FilledButton(
              style: guardian ? null : FilledButton.styleFrom(backgroundColor: accent),
              onPressed: () {
                tapFeedback();
                Navigator.pop(context);
              },
              child: const Text('Got it'),
            ),
          ],
        ),
      ),
    );
  }
}
