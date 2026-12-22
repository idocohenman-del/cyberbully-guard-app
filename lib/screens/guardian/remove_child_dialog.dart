import 'package:flutter/material.dart';

import '../../theme/app_theme.dart';

/// Confirmation before removing a child from the family, saying plainly what
/// happens on their phone (api/routers/family.py remove_child: membership
/// deleted, the child's phone keys revoked, their profile unlinked).
/// Returns true when the guardian confirms.
Future<bool> confirmRemoveChild(BuildContext context, {required String name}) async {
  final ok = await showDialog<bool>(
    context: context,
    builder: (ctx) => AlertDialog(
      icon: Icon(Icons.person_remove_outlined, color: Theme.of(context).colorScheme.error),
      title: Text('Remove $name from the family?'),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            for (final (i, line) in removeChildConsequences(name).indexed)
              Padding(
                padding: const EdgeInsets.only(bottom: Space.md),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // Numbered steps: what happens, in order.
                    Container(
                      width: 22,
                      height: 22,
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: Theme.of(ctx).colorScheme.errorContainer,
                      ),
                      child: Text(
                        '${i + 1}',
                        style: Theme.of(ctx).textTheme.labelSmall?.copyWith(
                              color: Theme.of(ctx).colorScheme.onErrorContainer,
                              fontWeight: FontWeight.w800,
                            ),
                      ),
                    ),
                    const SizedBox(width: Space.md),
                    Expanded(child: Text(line, style: Theme.of(ctx).textTheme.bodyMedium)),
                  ],
                ),
              ),
          ],
        ),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
        FilledButton(
          style: FilledButton.styleFrom(
            backgroundColor: Theme.of(ctx).colorScheme.error,
            foregroundColor: Theme.of(ctx).colorScheme.onError,
          ),
          onPressed: () => Navigator.pop(ctx, true),
          child: const Text('Remove'),
        ),
      ],
    ),
  );
  return ok == true;
}

/// What removing a child does, in order (also unit-tested).
List<String> removeChildConsequences(String name) => [
      'Protection on $name\'s phone stops right away: their phone can no longer send '
          'anything to your family.',
      'Their app shows "Join your family" with a note that they were removed.',
      'Their account is not deleted, and alerts you already have stay until you delete '
          'them or they expire.',
      'To protect them again, they join with your invite code. Their profile stays under '
          'Children, so you don\'t have to add them again.',
    ];
