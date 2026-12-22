import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../services/session.dart';
import '../services/whats_new.dart';
import '../theme/app_theme.dart';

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
        _ => Icons.auto_awesome_outlined,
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
            Text('What\'s new', style: context.text.headlineSmall),
            const SizedBox(height: Space.lg),
            for (final it in items)
              Padding(
                padding: const EdgeInsets.only(bottom: Space.lg),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Icon(_icon(it.icon), color: accent),
                    const SizedBox(width: Space.md),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(it.title, style: context.text.titleSmall),
                          const SizedBox(height: Space.xxs),
                          Text(it.body,
                              style: context.text.bodyMedium
                                  ?.copyWith(color: context.colors.onSurfaceVariant)),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            FilledButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('Got it'),
            ),
          ],
        ),
      ),
    );
  }
}
