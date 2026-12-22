import 'package:flutter/material.dart';

import '../../services/native_actions.dart';
import '../../services/protection_channel.dart';
import '../../theme/app_theme.dart';

/// Explains, step by step, how to turn on notification access, including the
/// Android 13+ "Restricted setting" block that hits apps installed from an
/// APK (the switch is greyed out until "Allow restricted settings" is tapped
/// on the app's App info page).
Future<void> showNotificationAccessSheet(BuildContext context) =>
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (_) => const _AccessSheet(),
    );

class _AccessSheet extends StatelessWidget {
  const _AccessSheet();

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    Widget step(int n, String text) => Padding(
          padding: const EdgeInsets.symmetric(vertical: Space.xs),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              CircleAvatar(
                radius: 12,
                backgroundColor: context.brand.child,
                child: Text('$n', style: context.text.labelMedium?.copyWith(color: Colors.white)),
              ),
              const SizedBox(width: Space.md),
              Expanded(child: Text(text, style: context.text.bodyMedium)),
            ],
          ),
        );

    return SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(Space.xl, 0, Space.xl, Space.xl),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text('Turn on notification access', style: context.text.titleLarge),
            const SizedBox(height: Space.sm),
            Text(
              'CyberBully Guard reads new chat notifications on this phone so it can warn your '
              'guardian about hurtful ones. Safe messages are never stored.',
              style: context.text.bodyMedium?.copyWith(color: c.onSurfaceVariant),
            ),
            const SizedBox(height: Space.lg),
            step(1, 'Tap "Open settings" below.'),
            step(2, 'Find CyberBully Guard in the list and tap it.'),
            step(3, 'Switch on "Allow notification access" and confirm.'),
            step(4, 'Come back here. The app checks again by itself.'),
            const SizedBox(height: Space.lg),
            FilledButton.icon(
              style: FilledButton.styleFrom(backgroundColor: context.brand.child),
              onPressed: () async {
                await ProtectionChannel.openNotificationAccessSettings();
                if (context.mounted) Navigator.pop(context);
              },
              icon: const Icon(Icons.settings),
              label: const Text('Open settings'),
            ),
            const SizedBox(height: Space.xl),
            Card(
              child: Padding(
                padding: const EdgeInsets.all(Space.lg),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Icon(Icons.lock_outline, size: 20, color: c.onSurfaceVariant),
                        const SizedBox(width: Space.sm),
                        Expanded(
                          child: Text('Switch greyed out or "Restricted setting"?',
                              style: context.text.titleSmall),
                        ),
                      ],
                    ),
                    const SizedBox(height: Space.sm),
                    Text(
                      'Android blocks this for apps installed from a file. Open App info, tap the '
                      'three dots (top right), choose "Allow restricted settings", confirm, then '
                      'try step 1 again.',
                      style: context.text.bodyMedium,
                    ),
                    const SizedBox(height: Space.sm),
                    Align(
                      alignment: AlignmentDirectional.centerStart,
                      child: OutlinedButton.icon(
                        onPressed: () async {
                          final ok = await NativeActions.openAppDetails();
                          if (!ok && context.mounted) Navigator.pop(context);
                        },
                        icon: const Icon(Icons.info_outline),
                        label: const Text('Open App info'),
                      ),
                    ),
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
