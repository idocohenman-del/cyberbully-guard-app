import 'package:flutter/material.dart';

import '../../theme/app_theme.dart';
import '../../widgets/common.dart';

/// With many unread alerts, "Mark all read" offers the newest ones only (one
/// request per alert on the server, so thousands take a while).
const kMarkReadChoiceAbove = 100;
const kMarkReadNewest = 50;

/// The counts the guardian can choose from: just [unread], or the newest
/// [kMarkReadNewest] and all of them when there are more than
/// [kMarkReadChoiceAbove]. Pure: unit-tested.
List<int> markReadChoices(int unread) => unread > kMarkReadChoiceAbove
    ? [kMarkReadNewest, unread]
    : [if (unread > 0) unread];

/// Asks how many to mark as read. null = cancelled.
Future<int?> askMarkReadCount(BuildContext context,
    {required int unread, required bool filtered}) {
  final choices = markReadChoices(unread);
  if (choices.isEmpty) return Future.value(null);
  final many = choices.length > 1;
  return showDialog<int>(
    context: context,
    builder: (ctx) {
      final c = Theme.of(ctx).colorScheme;
      final text = Theme.of(ctx).textTheme;
      final note = [
        if (filtered) 'Only alerts that match your filters are marked as read.',
        if (!filtered) 'Their review status doesn\'t change.',
        if (many)
          'Marking all of them can take a while. You can start with the newest '
              '$kMarkReadNewest.',
      ].join(' ');
      return AlertDialog(
        icon: const Icon(Icons.done_all),
        title: Text(many
            ? '$unread unread alerts'
            : 'Mark $unread alert${unread == 1 ? '' : 's'} as read?'),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(note, style: text.bodyMedium?.copyWith(color: c.onSurfaceVariant)),
              if (many) ...[
                const SizedBox(height: Space.lg),
                // Two clear choices instead of three buttons in a row (which
                // wrap awkwardly with large text).
                _Choice(
                  icon: Icons.bolt_outlined,
                  title: 'Newest $kMarkReadNewest',
                  subtitle: 'Quick. The rest stay unread.',
                  recommended: true,
                  onTap: () => Navigator.pop(ctx, kMarkReadNewest),
                ),
                const SizedBox(height: Space.sm),
                _Choice(
                  icon: Icons.done_all,
                  title: 'All $unread',
                  subtitle: 'Can take a while.',
                  onTap: () => Navigator.pop(ctx, unread),
                ),
              ],
            ],
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
          if (!many)
            FilledButton(
              onPressed: () => Navigator.pop(ctx, unread),
              child: const Text('Mark read'),
            ),
        ],
      );
    },
  );
}

class _Choice extends StatelessWidget {
  const _Choice({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.onTap,
    this.recommended = false,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final VoidCallback onTap;
  final bool recommended;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Semantics(
      button: true,
      child: Material(
        color: recommended ? c.primaryContainer : c.surfaceContainer,
        borderRadius: Radii.field,
        child: InkWell(
          borderRadius: Radii.field,
          onTap: () {
            tapFeedback();
            onTap();
          },
          child: Padding(
            padding: const EdgeInsets.all(Space.md),
            child: Row(
              children: [
                IconBadge(icon, color: recommended ? c.primary : c.onSurfaceVariant, size: 36),
                const SizedBox(width: Space.md),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(title,
                          style: context.text.titleSmall?.copyWith(
                              color: recommended ? c.onPrimaryContainer : c.onSurface)),
                      Text(subtitle,
                          style: context.text.bodySmall?.copyWith(
                              color: recommended ? c.onPrimaryContainer : c.onSurfaceVariant)),
                    ],
                  ),
                ),
                Icon(Icons.chevron_right_rounded,
                    color: recommended ? c.onPrimaryContainer : c.onSurfaceVariant),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
