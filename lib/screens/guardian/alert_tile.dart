import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../models/alert.dart';
import '../../services/app_settings.dart';
import '../../theme/app_theme.dart';
import '../../widgets/common.dart';
import '../../widgets/test_badge.dart';

/// Hero tag shared by an alert's tile badge and the detail screen header.
String alertHeroTag(Alert a) => 'alert-badge-${a.id}';

/// Leading badge: category icon on a soft severity tint.
class AlertBadge extends StatelessWidget {
  const AlertBadge({super.key, required this.alert, this.size = 44, this.muted = false});
  final Alert alert;
  final double size;
  final bool muted;

  @override
  Widget build(BuildContext context) {
    final sev = context.severity.of(alert.severity);
    final c = context.colors;
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: muted ? c.surfaceContainerHighest : sev.withValues(alpha: context.isDark ? 0.24 : 0.16),
        borderRadius: BorderRadius.circular(size * 0.32),
      ),
      child: Icon(
        CategoryStyle.icon(alert.primaryCategory),
        size: size * 0.52,
        color: muted
            ? c.onSurfaceVariant
            : Color.lerp(sev, context.isDark ? Colors.white : Colors.black, context.isDark ? 0.2 : 0.25),
      ),
    );
  }
}

class AlertTile extends StatelessWidget {
  const AlertTile({super.key, required this.alert, required this.onTap});

  final Alert alert;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final a = alert;
    final c = context.colors;
    final reviewed = a.status != AlertStatus.open;
    final time = DateFormat('MMM d, HH:mm').format(a.timestamp);
    final who = a.sender == null ? a.sourceApp : '${a.sourceApp} · ${a.sender}';
    final unread = !a.isRead;

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: Space.lg, vertical: Space.xs + 1),
      child: Semantics(
        button: true,
        label: '${a.isRead ? '' : 'Unread. '}${a.severity.label} severity '
            '${categoryName(a.primaryCategory)} alert for ${a.childName}, '
            'on $who, $time${reviewed ? ', ${a.status.label}' : ''}',
        excludeSemantics: true,
        child: PressScale(
          child: Card(
            color: unread
                ? Color.alphaBlend(
                    c.primary.withValues(alpha: context.isDark ? 0.10 : 0.045),
                    c.surfaceContainerLow,
                  )
                : null,
            shape: RoundedRectangleBorder(
              borderRadius: Radii.card,
              side: BorderSide(
                color: unread ? c.primary.withValues(alpha: 0.28) : context.brand.hairline,
              ),
            ),
            child: InkWell(
              onTap: () {
                tapFeedback();
                onTap();
              },
              child: Padding(
                padding: const EdgeInsets.all(Space.md + 2),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Hero(
                      tag: alertHeroTag(a),
                      child: AlertBadge(alert: a, muted: reviewed),
                    ),
                    const SizedBox(width: Space.md),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Expanded(
                                child: Text(
                                  categoryName(a.primaryCategory) +
                                      (a.categories.length > 1
                                          ? ' +${a.categories.length - 1}'
                                          : ''),
                                  maxLines: 1,
                                  style: context.text.titleSmall?.copyWith(
                                    fontWeight: unread ? FontWeight.w800 : FontWeight.w600,
                                  ),
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                              const SizedBox(width: Space.sm),
                              Text(
                                relativeTime(a.timestamp),
                                style: context.text.labelSmall?.copyWith(
                                  color: unread ? c.primary : c.onSurfaceVariant,
                                ),
                              ),
                              if (unread) ...[
                                const SizedBox(width: Space.xs + 2),
                                Container(
                                  width: 8,
                                  height: 8,
                                  decoration:
                                      BoxDecoration(color: c.primary, shape: BoxShape.circle),
                                ),
                              ],
                            ],
                          ),
                          const SizedBox(height: Space.xs),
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
                          const SizedBox(height: Space.sm + 2),
                          Row(
                            children: [
                              if (a.isTest)
                                const TestBadge()
                              else
                                SeverityChip(a.severity, repeated: a.repeated, dense: true),
                              const SizedBox(width: Space.sm),
                              Icon(Icons.person_outline_rounded, size: 14, color: c.onSurfaceVariant),
                              const SizedBox(width: 2),
                              Flexible(
                                flex: 2,
                                child: Text(
                                  a.childName,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: context.text.labelSmall?.copyWith(color: c.onSurface),
                                ),
                              ),
                              const SizedBox(width: Space.xs),
                              Expanded(
                                flex: 3,
                                child: Text(
                                  '· $who',
                                  maxLines: 1,
                                  style: context.text.labelSmall
                                      ?.copyWith(color: c.onSurfaceVariant),
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                              if (reviewed) ...[
                                const SizedBox(width: Space.xs),
                                Tooltip(
                                  message: a.status.label,
                                  child: Icon(
                                    a.status == AlertStatus.resolved
                                        ? Icons.task_alt
                                        : Icons.thumb_down_alt_outlined,
                                    size: 16,
                                    color: a.status == AlertStatus.resolved
                                        ? context.brand.success
                                        : c.onSurfaceVariant,
                                  ),
                                ),
                              ],
                            ],
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
