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
    final iconColor = muted
        ? c.onSurfaceVariant
        : Color.lerp(sev, context.isDark ? Colors.white : Colors.black, context.isDark ? 0.2 : 0.25);
    // Animated so a status change (e.g. resolved -> muted) fades in place.
    return AnimatedContainer(
      duration: Motion.of(context, Motion.medium),
      curve: Motion.curve,
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: muted ? c.surfaceContainerHighest : sev.withValues(alpha: context.isDark ? 0.24 : 0.16),
        borderRadius: BorderRadius.circular(size * 0.32),
      ),
      child: TweenAnimationBuilder<Color?>(
        tween: ColorTween(end: iconColor),
        duration: Motion.of(context, Motion.medium),
        builder: (context, color, _) => Icon(
          CategoryStyle.icon(alert.primaryCategory),
          size: size * 0.52,
          color: color,
        ),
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
          // Read / unread and review changes animate in place (no jump).
          child: AnimatedContainer(
            duration: Motion.of(context, Motion.medium),
            curve: Motion.curve,
            decoration: BoxDecoration(
              color: unread
                  ? Color.alphaBlend(
                      c.primary.withValues(alpha: context.isDark ? 0.10 : 0.045),
                      c.surfaceContainerLow,
                    )
                  : c.surfaceContainerLow,
              borderRadius: Radii.card,
              border: Border.all(
                color: unread ? c.primary.withValues(alpha: 0.28) : context.brand.hairline,
              ),
            ),
            child: Material(
              type: MaterialType.transparency,
              child: InkWell(
              borderRadius: Radii.card,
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
                                child: AnimatedDefaultTextStyle(
                                  duration: Motion.of(context, Motion.medium),
                                  style: context.text.titleSmall!.copyWith(
                                    fontWeight: unread ? FontWeight.w800 : FontWeight.w600,
                                  ),
                                  child: Text(
                                    categoryName(a.primaryCategory) +
                                        (a.categories.length > 1
                                            ? ' +${a.categories.length - 1}'
                                            : ''),
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ),
                              ),
                              const SizedBox(width: Space.sm),
                              Text(
                                relativeTime(a.timestamp),
                                style: context.text.labelSmall?.copyWith(
                                  color: unread ? c.primary : c.onSurfaceVariant,
                                ),
                              ),
                              // Unread dot shrinks away when the alert is read.
                              AnimatedScale(
                                scale: unread ? 1 : 0,
                                duration: Motion.of(context, Motion.medium),
                                curve: Motion.curve,
                                child: Padding(
                                  padding: const EdgeInsetsDirectional.only(start: Space.xs + 2),
                                  child: Container(
                                    width: 8,
                                    height: 8,
                                    decoration:
                                        BoxDecoration(color: c.primary, shape: BoxShape.circle),
                                  ),
                                ),
                              ),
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
                          _MetaRow(
                            chip: a.isTest
                                ? const TestBadge()
                                : SeverityChip(a.severity, repeated: a.repeated, dense: true),
                            who: '${a.childName} · $who',
                            status: AnimatedSwitcher(
                                duration: Motion.of(context, Motion.medium),
                                transitionBuilder: (child, anim) =>
                                    ScaleTransition(scale: anim, child: child),
                                child: !reviewed
                                    ? const SizedBox.shrink(key: ValueKey('open'))
                                    : Padding(
                                        key: ValueKey<AlertStatus>(a.status),
                                        padding:
                                            const EdgeInsetsDirectional.only(start: Space.xs),
                                        child: Tooltip(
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
                                      ),
                              ),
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
      ),
    );
  }
}

/// Bottom line of an alert tile: severity chip, child · app · sender, and the
/// review icon. With large text it stacks (chip on its own line) instead of
/// overflowing; the names always ellipsize.
class _MetaRow extends StatelessWidget {
  const _MetaRow({required this.chip, required this.who, required this.status});
  final Widget chip;
  final String who;
  final Widget status;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final large = MediaQuery.textScalerOf(context).scale(10) > 12.5;
    final names = Row(
      children: [
        Icon(Icons.person_outline_rounded, size: 14, color: c.onSurfaceVariant),
        const SizedBox(width: Space.xxs),
        Expanded(
          child: Text(
            who,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: context.text.labelSmall?.copyWith(color: c.onSurfaceVariant),
          ),
        ),
        status,
      ],
    );
    if (large) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          chip,
          const SizedBox(height: Space.xs),
          names,
        ],
      );
    }
    return Row(
      children: [
        chip,
        const SizedBox(width: Space.sm),
        Expanded(child: names),
      ],
    );
  }
}
