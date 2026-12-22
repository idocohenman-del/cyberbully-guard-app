import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../models/alert.dart';
import '../../models/family.dart';
import '../../theme/app_theme.dart';
import '../../widgets/common.dart';
import 'alert_tile.dart';
import 'alerts_controller.dart';

/// A linked child plus whatever health info the server reports for them.
class ChildSummary {
  const ChildSummary({
    required this.id,
    required this.name,
    this.lastSeen,
    this.protectionOn,
    this.protection = Protection.unknown,
  });

  final String id;
  final String name;

  /// From the child's heartbeat. null = server doesn't report it (yet).
  final DateTime? lastSeen;
  final bool? protectionOn;

  /// Server-computed health of the child's phone(s): state + reasons.
  final Protection protection;

  /// GET /family/members children[]: "last_heartbeat_at", "protection_on",
  /// "protection" (on/attention/off/silent/unknown), "protection_reasons".
  factory ChildSummary.fromJson(Map<String, dynamic> j) {
    final raw = j['last_heartbeat_at'] as String?;
    DateTime? seen;
    if (raw != null) {
      final hasZone = raw.endsWith('Z') || RegExp(r'[+-]\d\d:?\d\d$').hasMatch(raw);
      seen = DateTime.tryParse(hasZone ? raw : '${raw}Z')?.toLocal();
    }
    return ChildSummary(
      id: j['id'] as String,
      name: '${j['first_name'] ?? ''} ${j['last_name'] ?? ''}'.trim(),
      lastSeen: seen,
      protectionOn: j['protection_on'] is bool ? j['protection_on'] as bool : null,
      protection: j['protection'] is String
          ? Protection(
              j['protection'] as String,
              j['protection_on'] is bool ? j['protection_on'] as bool : null,
              (j['protection_reasons'] as List?)?.whereType<String>().toList() ?? const [],
            )
          : Protection.unknown,
    );
  }

  /// Heartbeats are every ~6 h; allow one missed beat before worrying.
  bool get stale => lastSeen != null && DateTime.now().difference(lastSeen!) > const Duration(hours: 13);
}

class DashboardTab extends StatelessWidget {
  const DashboardTab({
    super.key,
    required this.controller,
    required this.children,
    required this.onOpenAlert,
    required this.onShowAlerts,
    required this.onShowChildren,
    this.onOpenReports,
    this.onOpenCheckins,
    this.header,
  });

  /// Extra cards shown first (onboarding, quiet hours, summary).
  final Widget? header;

  final AlertsController controller;
  final List<ChildSummary> children;
  final void Function(Alert) onOpenAlert;
  final void Function(AlertFilter filter) onShowAlerts;
  final VoidCallback onShowChildren;

  /// 0 = wellbeing, 1 = patterns. null = the server has no reports.
  final void Function(int tab)? onOpenReports;
  final VoidCallback? onOpenCheckins;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: controller,
      builder: (context, _) {
        if (!controller.loadedOnce && controller.loading) {
          return const LoadingView(message: 'Loading your dashboard');
        }
        if (!controller.loadedOnce && controller.error != null) {
          return ErrorView(message: controller.error!.message, onRetry: controller.refresh);
        }
        final s = controller.stats;
        final urgent = controller.all
            .where((a) => a.status == AlertStatus.open && !a.isRead)
            .take(3)
            .toList();

        return RefreshIndicator(
          onRefresh: controller.refresh,
          child: ListView(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: const EdgeInsets.only(bottom: Space.xxl),
            children: [
              if (header != null) header!,
              _Hero(stats: s, onTap: () => onShowAlerts(const AlertFilter(unreadOnly: true))),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: Space.lg),
                child: _StatGrid(stats: s, onShowAlerts: onShowAlerts),
              ),
              const SectionHeader('LAST 7 DAYS'),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: Space.lg),
                child: _DailyBars(perDay: s.perDay),
              ),
              if (s.byCategory.isNotEmpty) ...[
                const SectionHeader('BY CATEGORY (7 DAYS)'),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: Space.lg),
                  child: _CategoryBars(entries: s.byCategory),
                ),
              ],
              if (onOpenReports != null || onOpenCheckins != null) ...[
                const SectionHeader('UNDERSTAND & SUPPORT'),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: Space.lg),
                  child: Card(
                    child: Column(
                      children: [
                        if (onOpenReports != null) ...[
                          ListTile(
                            leading: const Icon(Icons.favorite_outline),
                            title: const Text('Wellbeing report'),
                            subtitle: const Text('This week compared with last, in plain words'),
                            trailing: const Icon(Icons.chevron_right),
                            onTap: () => onOpenReports!(0),
                          ),
                          ListTile(
                            leading: const Icon(Icons.insights),
                            title: const Text('Patterns'),
                            subtitle: const Text('Which apps and what time of day alerts come from'),
                            trailing: const Icon(Icons.chevron_right),
                            onTap: () => onOpenReports!(1),
                          ),
                        ],
                        if (onOpenCheckins != null)
                          ListTile(
                            leading: const Icon(Icons.waving_hand_outlined),
                            title: const Text('Check-ins'),
                            subtitle: const Text('Send a gentle "how are you?" and see answers'),
                            trailing: const Icon(Icons.chevron_right),
                            onTap: onOpenCheckins,
                          ),
                      ],
                    ),
                  ),
                ),
              ],
              SectionHeader(
                'CHILDREN',
                trailing: TextButton(onPressed: onShowChildren, child: const Text('Manage')),
              ),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: Space.lg),
                child: _ChildrenStatus(children: children, onAdd: onShowChildren),
              ),
              if (urgent.isNotEmpty) ...[
                SectionHeader(
                  'NEEDS A LOOK',
                  trailing: TextButton(
                    onPressed: () => onShowAlerts(const AlertFilter(unreadOnly: true)),
                    child: const Text('See all'),
                  ),
                ),
                for (final a in urgent) AlertTile(alert: a, onTap: () => onOpenAlert(a)),
              ],
            ],
          ),
        );
      },
    );
  }
}

class _Hero extends StatelessWidget {
  const _Hero({required this.stats, required this.onTap});
  final WeeklyStats stats;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final calm = stats.unread == 0;
    final c = context.colors;
    final title = calm
        ? (stats.thisWeek == 0 ? 'All quiet this week' : 'You\'re all caught up')
        : '${stats.unread} alert${stats.unread == 1 ? '' : 's'} to review';
    final body = calm
        ? 'No new alerts. Protection keeps running in the background.'
        : stats.highThisWeek > 0
            ? '${stats.highThisWeek} high-severity this week. Start with those.'
            : 'Nothing high-severity. Review when you have a moment.';

    return Padding(
      padding: const EdgeInsets.all(Space.lg),
      child: Card(
        color: calm ? context.brand.childContainer : c.primaryContainer,
        child: InkWell(
          borderRadius: Radii.card,
          onTap: calm ? null : onTap,
          child: Padding(
            padding: const EdgeInsets.all(Space.lg),
            child: Row(
              children: [
                Icon(
                  calm ? Icons.verified_user_rounded : Icons.notifications_active_outlined,
                  size: 40,
                  color: calm ? context.brand.child : c.onPrimaryContainer,
                ),
                const SizedBox(width: Space.lg),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(title, style: context.text.titleMedium),
                      const SizedBox(height: Space.xs),
                      Text(body, style: context.text.bodyMedium),
                    ],
                  ),
                ),
                if (!calm) const Icon(Icons.chevron_right),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _StatGrid extends StatelessWidget {
  const _StatGrid({required this.stats, required this.onShowAlerts});
  final WeeklyStats stats;
  final void Function(AlertFilter) onShowAlerts;

  @override
  Widget build(BuildContext context) {
    final change = stats.changeVsLastWeek;
    String? delta;
    if (change != null) {
      final pct = (change * 100).round();
      delta = pct == 0 ? 'same as last week' : '${pct > 0 ? '+' : ''}$pct% vs last week';
    } else if (stats.thisWeek > 0) {
      delta = 'none the week before';
    }
    // Fewer alerts is good, so "down" gets the success colour.
    final good = change != null && change < 0;

    return LayoutBuilder(builder: (context, box) {
      final w = (box.maxWidth - Space.md) / 2;
      return Wrap(
        spacing: Space.md,
        runSpacing: Space.md,
        children: [
          _StatTile(
            width: w,
            label: 'This week',
            value: '${stats.thisWeek}',
            note: delta,
            noteColor: good ? context.brand.success : null,
            icon: change == null
                ? null
                : change > 0
                    ? Icons.trending_up
                    : change < 0
                        ? Icons.trending_down
                        : Icons.trending_flat,
          ),
          _StatTile(
            width: w,
            label: 'High severity',
            value: '${stats.highThisWeek}',
            note: 'last 7 days',
            leading: Icon(Severity.high.icon, size: 18, color: context.severity.high),
            onTap: () => onShowAlerts(const AlertFilter(severities: {Severity.high})),
          ),
          _StatTile(
            width: w,
            label: 'Unread',
            value: '${stats.unread}',
            onTap: () => onShowAlerts(const AlertFilter(unreadOnly: true)),
          ),
          _StatTile(
            width: w,
            label: 'Most alerts on',
            value: stats.topApp ?? '—',
            small: true,
            note: 'last 7 days',
            onTap: stats.topApp == null
                ? null
                : () => onShowAlerts(AlertFilter(app: stats.topApp)),
          ),
        ],
      );
    });
  }
}

class _StatTile extends StatelessWidget {
  const _StatTile({
    required this.width,
    required this.label,
    required this.value,
    this.note,
    this.noteColor,
    this.icon,
    this.leading,
    this.onTap,
    this.small = false,
  });

  final double width;
  final String label;
  final String value;
  final String? note;
  final Color? noteColor;
  final IconData? icon;
  final Widget? leading;
  final VoidCallback? onTap;
  final bool small;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return SizedBox(
      width: width,
      child: Card(
        child: InkWell(
          borderRadius: Radii.card,
          onTap: onTap,
          child: Semantics(
            label: '$label: $value${note == null ? '' : ', $note'}',
            excludeSemantics: true,
            button: onTap != null,
            child: Padding(
              padding: const EdgeInsets.all(Space.lg),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      if (leading != null) ...[leading!, const SizedBox(width: Space.xs)],
                      Expanded(
                        child: Text(label,
                            style: context.text.labelMedium?.copyWith(color: c.onSurfaceVariant)),
                      ),
                    ],
                  ),
                  const SizedBox(height: Space.sm),
                  Text(
                    value,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: (small ? context.text.titleLarge : context.text.headlineMedium)
                        ?.copyWith(fontWeight: FontWeight.w700),
                  ),
                  if (note != null) ...[
                    const SizedBox(height: Space.xs),
                    Row(
                      children: [
                        if (icon != null) ...[
                          Icon(icon, size: 14, color: noteColor ?? c.onSurfaceVariant),
                          const SizedBox(width: 2),
                        ],
                        Expanded(
                          child: Text(
                            note!,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: context.text.labelSmall
                                ?.copyWith(color: noteColor ?? c.onSurfaceVariant),
                          ),
                        ),
                      ],
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Seven thin bars, one hue. Exact counts on long-press (Tooltip) and for
/// screen readers; only the busiest day is labelled directly.
class _DailyBars extends StatelessWidget {
  const _DailyBars({required this.perDay});
  final List<int> perDay;

  static const _days = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final maxV = perDay.fold<int>(0, math.max);
    final peak = maxV == 0 ? -1 : perDay.indexOf(maxV);
    final today = DateTime.now();
    const barArea = 96.0;

    return Card(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(Space.lg, Space.lg, Space.lg, Space.md),
        child: maxV == 0
            ? SizedBox(
                height: barArea,
                child: Center(
                  child: Text('No alerts in the last 7 days',
                      style: context.text.bodyMedium?.copyWith(color: c.onSurfaceVariant)),
                ),
              )
            : Row(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  for (var i = 0; i < 7; i++)
                    Expanded(
                      child: Builder(builder: (context) {
                        final day = today.subtract(Duration(days: 6 - i));
                        final name = i == 6 ? 'Today' : _days[day.weekday - 1];
                        final v = perDay[i];
                        final h = v == 0 ? 2.0 : math.max(6.0, barArea * v / maxV);
                        return Tooltip(
                          message: '$name: $v alert${v == 1 ? '' : 's'}',
                          child: Semantics(
                            label: '$name, $v alert${v == 1 ? '' : 's'}',
                            excludeSemantics: true,
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                SizedBox(
                                  height: 16,
                                  child: i == peak
                                      ? Text('$v', style: context.text.labelSmall)
                                      : null,
                                ),
                                Container(
                                  height: h,
                                  margin: const EdgeInsets.symmetric(horizontal: 6),
                                  decoration: BoxDecoration(
                                    color: v == 0 ? c.outlineVariant : c.primary,
                                    borderRadius:
                                        const BorderRadius.vertical(top: Radius.circular(4)),
                                  ),
                                ),
                                Container(height: 1, color: c.outlineVariant),
                                const SizedBox(height: Space.xs),
                                Text(
                                  name,
                                  style: context.text.labelSmall?.copyWith(
                                    color: c.onSurfaceVariant,
                                    fontWeight: i == 6 ? FontWeight.w700 : null,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        );
                      }),
                    ),
                ],
              ),
      ),
    );
  }
}

/// Horizontal bars, one hue; label and count in text colours.
class _CategoryBars extends StatelessWidget {
  const _CategoryBars({required this.entries});
  final List<MapEntry<String, int>> entries;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final maxV = entries.first.value;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(Space.lg),
        child: Column(
          children: [
            for (final e in entries.take(6))
              Padding(
                padding: const EdgeInsets.symmetric(vertical: Space.xs + 2),
                child: Semantics(
                  label: '${categoryName(e.key)}: ${e.value}',
                  excludeSemantics: true,
                  child: Row(
                    children: [
                      SizedBox(
                        width: 120,
                        child: Text(categoryName(e.key),
                            style: context.text.bodyMedium, overflow: TextOverflow.ellipsis),
                      ),
                      Expanded(
                        child: LayoutBuilder(
                          builder: (_, box) => Align(
                            alignment: AlignmentDirectional.centerStart,
                            child: Container(
                              height: 10,
                              width: math.max(4, box.maxWidth * e.value / maxV),
                              decoration: BoxDecoration(
                                color: c.primary,
                                borderRadius: const BorderRadiusDirectional.horizontal(
                                  end: Radius.circular(4),
                                ).resolve(Directionality.of(context)),
                              ),
                            ),
                          ),
                        ),
                      ),
                      SizedBox(
                        width: 36,
                        child: Text('${e.value}',
                            textAlign: TextAlign.end, style: context.text.labelLarge),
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

class _ChildrenStatus extends StatelessWidget {
  const _ChildrenStatus({required this.children, required this.onAdd});
  final List<ChildSummary> children;
  final VoidCallback onAdd;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    if (children.isEmpty) {
      return Card(
        child: ListTile(
          leading: const Icon(Icons.person_add_alt),
          title: const Text('No child linked yet'),
          subtitle: const Text('Add a profile and share your invite code'),
          trailing: const Icon(Icons.chevron_right),
          onTap: onAdd,
        ),
      );
    }
    return Card(
      child: Column(
        children: [
          for (final ch in children)
            ListTile(
              leading: CircleAvatar(
                backgroundColor: context.brand.childContainer,
                child: Text(
                  ch.name.isEmpty ? '?' : ch.name[0].toUpperCase(),
                  style: TextStyle(color: context.brand.child, fontWeight: FontWeight.w700),
                ),
              ),
              title: Text(ch.name.isEmpty ? 'Child' : ch.name),
              subtitle: Text(_statusText(ch)),
              trailing: _statusIcon(context, ch, c),
            ),
        ],
      ),
    );
  }

  String _statusText(ChildSummary ch) {
    final p = ch.protection;
    if (p.state != 'unknown') {
      final when = ch.lastSeen == null ? '' : ' · checked in ${relativeTime(ch.lastSeen!)}';
      return '${p.label}$when';
    }
    if (ch.lastSeen == null) return 'Linked';
    if (ch.protectionOn == false) return 'Protection is off on their phone';
    if (ch.stale) return 'No signal since ${relativeTime(ch.lastSeen!)}';
    return 'Protected · checked in ${relativeTime(ch.lastSeen!)}';
  }

  Widget _statusIcon(BuildContext context, ChildSummary ch, ColorScheme c) {
    if (ch.lastSeen == null) return Icon(Icons.link, color: c.onSurfaceVariant);
    if (ch.protectionOn == false || ch.stale || ch.protection.state == 'off' ||
        ch.protection.state == 'silent') {
      return Tooltip(
        message: 'Needs attention',
        child: Icon(Icons.error_outline, color: context.severity.medium),
      );
    }
    return Tooltip(
      message: 'Protected',
      child: Icon(Icons.verified_user, color: context.severity.safe),
    );
  }
}
