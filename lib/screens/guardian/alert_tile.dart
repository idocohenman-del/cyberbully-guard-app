import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../models/alert.dart';
import '../../services/app_settings.dart';
import '../../theme/app_theme.dart';
import '../../widgets/common.dart';
import '../../widgets/test_badge.dart';

class AlertTile extends StatelessWidget {
  const AlertTile({super.key, required this.alert, required this.onTap});

  final Alert alert;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final a = alert;
    final c = context.colors;
    final sevColor = context.severity.of(a.severity);
    final reviewed = a.status != AlertStatus.open;
    final time = DateFormat('MMM d, HH:mm').format(a.timestamp);
    final who = a.sender == null ? a.sourceApp : '${a.sourceApp} · ${a.sender}';

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: Space.md, vertical: Space.xs),
      child: Semantics(
        button: true,
        label: '${a.isRead ? '' : 'Unread. '}${a.severity.label} severity '
            '${categoryName(a.primaryCategory)} alert for ${a.childName}, '
            'on $who, $time${reviewed ? ', ${a.status.label}' : ''}',
        excludeSemantics: true,
        child: Card(
          clipBehavior: Clip.antiAlias,
          color: a.isRead ? null : c.surfaceContainerHigh,
          child: InkWell(
            onTap: onTap,
            child: IntrinsicHeight(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Container(width: 5, color: reviewed ? c.outlineVariant : sevColor),
                  Expanded(
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(Space.md, Space.md, Space.md, Space.md),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              if (a.isTest)
                                const TestBadge()
                              else
                                SeverityChip(a.severity, repeated: a.repeated, dense: true),
                              const SizedBox(width: Space.sm),
                              Expanded(
                                child: Text(
                                  categoryName(a.primaryCategory) +
                                      (a.categories.length > 1
                                          ? ' +${a.categories.length - 1}'
                                          : ''),
                                  style: context.text.labelLarge,
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                              if (!a.isRead)
                                Container(
                                  width: 9,
                                  height: 9,
                                  decoration:
                                      BoxDecoration(color: c.primary, shape: BoxShape.circle),
                                ),
                              if (reviewed)
                                Icon(
                                  a.status == AlertStatus.resolved
                                      ? Icons.task_alt
                                      : Icons.thumb_down_alt_outlined,
                                  size: 16,
                                  color: c.onSurfaceVariant,
                                ),
                            ],
                          ),
                          const SizedBox(height: Space.sm),
                          ValueListenableBuilder<bool>(
                            valueListenable: AppSettings.hidePreviews,
                            builder: (_, hide, __) => Text(
                              hide ? 'Message hidden. Tap to view.' : a.messageText,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: context.text.bodyMedium?.copyWith(
                                fontStyle: hide ? FontStyle.italic : null,
                                color: a.isRead || hide ? c.onSurfaceVariant : c.onSurface,
                              ),
                            ),
                          ),
                          const SizedBox(height: Space.sm),
                          Row(
                            children: [
                              Icon(Icons.person_outline, size: 14, color: c.onSurfaceVariant),
                              const SizedBox(width: 2),
                              Text(a.childName, style: context.text.labelSmall),
                              const SizedBox(width: Space.sm),
                              Expanded(
                                child: Text(
                                  '$who · $time',
                                  style: context.text.labelSmall
                                      ?.copyWith(color: c.onSurfaceVariant),
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
