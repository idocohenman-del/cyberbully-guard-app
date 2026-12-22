import 'package:flutter/material.dart';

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
    builder: (ctx) => AlertDialog(
      icon: const Icon(Icons.done_all),
      title: Text(many
          ? '$unread unread alerts'
          : 'Mark $unread alert${unread == 1 ? '' : 's'} as read?'),
      content: Text([
        if (filtered) 'Only alerts that match your filters are marked as read.',
        if (!filtered) 'Their review status doesn\'t change.',
        if (many)
          'Marking all of them can take a while. You can start with the newest '
              '$kMarkReadNewest.',
      ].join(' ')),
      actions: [
        TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
        if (many)
          TextButton(
            onPressed: () => Navigator.pop(ctx, kMarkReadNewest),
            child: const Text('Newest $kMarkReadNewest'),
          ),
        FilledButton(
          onPressed: () => Navigator.pop(ctx, unread),
          child: Text(many ? 'All $unread' : 'Mark read'),
        ),
      ],
    ),
  );
}
