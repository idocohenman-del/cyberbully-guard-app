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
      icon: const Icon(Icons.person_remove_outlined),
      title: Text('Remove $name from the family?'),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            for (final line in removeChildConsequences(name))
              Padding(
                padding: const EdgeInsets.only(bottom: Space.sm),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Padding(
                      padding: EdgeInsets.only(top: 3),
                      child: Icon(Icons.circle, size: 6),
                    ),
                    const SizedBox(width: Space.sm),
                    Expanded(child: Text(line)),
                  ],
                ),
              ),
          ],
        ),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
        FilledButton(
          style: FilledButton.styleFrom(backgroundColor: Theme.of(ctx).colorScheme.error),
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
