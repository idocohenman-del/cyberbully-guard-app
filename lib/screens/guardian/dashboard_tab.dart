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
    this.onAddChild,
    this.familyReady = true,
  });

  /// Extra cards shown first (onboarding, quiet hours, summary).
  final Widget? header;

  /// Opens "Add child" (first-run hero). null = send to the Children tab.
  final VoidCallback? onAddChild;

  /// false while the family is still loading, so the first-run hero doesn't
  /// flash before the children arrive.
  final bool familyReady;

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
          return const StateSwitcher(
            stateKey: 'loading',
            child: LoadingView(layout: SkeletonLayout.dashboard),
          );
        }
        if (!controller.loadedOnce && controller.error != null) {
          return StateSwitcher(
            stateKey: 'error',
            child: ErrorView(message: controller.error!.message, onRetry: controller.refresh),
          );
        }
        final firstRun = familyReady && children.isEmpty && controller.all.isEmpty;
        return StateSwitcher(
          stateKey: firstRun ? 'first-run' : 'content',
          child: firstRun ? _firstRun(context) : _content(context),
        );
      },
    );
  }

  /// No children and no alerts yet: one big, friendly start instead of a
  /// dashboard full of zeros.
  Widget _firstRun(BuildContext context) {
    final brand = context.brand;
    return RefreshIndicator(
      onRefresh: controller.refresh,
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.only(bottom: Space.xxxl),
        children: [
          if (header != null) header!,
          Padding(
            padding: const EdgeInsets.fromLTRB(Space.lg, Space.lg, Space.lg, 0),
            child: FadeSlideIn(
              child: DecoratedBox(
                decoration: BoxDecoration(
                  borderRadius: Radii.hero,
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [
                      brand.childContainer,
                      context.colors.surfaceContainerLow,
                    ],
                  ),
                  border: Border.all(color: brand.hairline),
                ),
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(Space.xl, Space.xxl, Space.xl, Space.xl),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Center(
                        child: EmptyArt(
                          icon: Icons.family_restroom,
                          badgeIcon: Icons.person_add_alt_1_rounded,
                          color: brand.child,
                        ),
                      ),
                      const SizedBox(height: Space.xl),
                      Text('Add your first child',
                          textAlign: TextAlign.center, style: context.text.headlineSmall),
                      const SizedBox(height: Space.sm),
                      Text(
                        'Register your child, then they join from their own phone with your '
                        'invite code. Alerts and reports appear here after that.',
                        textAlign: TextAlign.center,
                        style: context.text.bodyLarge
                            ?.copyWith(color: context.colors.onSurfaceVariant),
                      ),
                      const SizedBox(height: Space.xl),
                      FilledButton.icon(
                        style: FilledButton.styleFrom(backgroundColor: brand.child),
                        onPressed: () {
                          tapFeedback();
                          (onAddChild ?? onShowChildren)();
                        },
                        icon: const Icon(Icons.person_add_alt_1_rounded),
                        label: const Text('Add your first child'),
                      ),
                      const SizedBox(height: Space.sm),
                      TextButton(
                        onPressed: onShowChildren,
                        child: const Text('See how linking works'),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _content(BuildContext context) {
    final s = controller.stats;
    final urgent = controller.all
        .where((a) => a.status == AlertStatus.open && !a.isRead)
        .take(3)
        .toList();
    var i = 0; // entrance stagger order

    return RefreshIndicator(
      onRefresh: controller.refresh,
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.only(bottom: Space.xxxl),
        children: [
          if (header != null) FadeSlideIn(index: i++, child: header!),
          FadeSlideIn(
            index: i++,
            child: _Hero(stats: s, onTap: () => onShowAlerts(const AlertFilter(unreadOnly: true))),
          ),
          FadeSlideIn(
            index: i++,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: Space.lg),
              child: _StatGrid(stats: s, onShowAlerts: onShowAlerts),
            ),
          ),
          if (urgent.isNotEmpty) ...[
            SectionHeader(
              'NEEDS A LOOK',
              trailing: TextButton(
                onPressed: () => onShowAlerts(const AlertFilter(unreadOnly: true)),
                child: const Text('See all'),
              ),
            ),
            for (final a in urgent)
              FadeSlideIn(
                index: i++,
                child: AlertTile(alert: a, onTap: () => onOpenAlert(a)),
              ),
          ],
          const SectionHeader('LAST 7 DAYS'),
          FadeSlideIn(
            index: i++,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: Space.lg),
              child: _DailyBars(perDay: s.perDay),
            ),
          ),
          if (s.byCategory.isNotEmpty) ...[
            const SectionHeader('BY CATEGORY (7 DAYS)'),
            FadeSlideIn(
              index: i++,
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: Space.lg),
                child: _CategoryBars(entries: s.byCategory),
              ),
            ),
          ],
          if (onOpenReports != null || onOpenCheckins != null) ...[
            const SectionHeader('UNDERSTAND & SUPPORT'),
            FadeSlideIn(
              index: i++,
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: Space.lg),
                child: Card(
                  child: Column(
                    children: [
                      if (onOpenReports != null) ...[
                        _NavRow(
                          icon: Icons.favorite_outline,
                          color: const Color(0xFFDB2777),
                          title: 'Wellbeing report',
                          subtitle: 'This week compared with last, in plain words',
                          onTap: () => onOpenReports!(0),
                        ),
                        const Divider(indent: 72),
                        _NavRow(
                          icon: Icons.insights,
                          color: context.colors.primary,
                          title: 'Patterns',
                          subtitle: 'Which apps and what time of day alerts come from',
                          onTap: () => onOpenReports!(1),
                        ),
                      ],
                      if (onOpenReports != null && onOpenCheckins != null)
                        const Divider(indent: 72),
                      if (onOpenCheckins != null)
                        _NavRow(
                          icon: Icons.waving_hand_outlined,
                          color: context.brand.child,
                          title: 'Check-ins',
                          subtitle: 'Send a gentle "how are you?" and see answers',
                          onTap: onOpenCheckins!,
                        ),
                    ],
                  ),
                ),
              ),
            ),
          ],
          SectionHeader(
            'CHILDREN',
            trailing: TextButton(onPressed: onShowChildren, child: const Text('Manage')),
          ),
          FadeSlideIn(
            index: i++,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: Space.lg),
              child: _ChildrenStatus(children: children, onAdd: onShowChildren),
            ),
          ),
        ],
      ),
    );
  }
}

/// ListTile-like row with a tinted icon badge; used in grouped cards.
class _NavRow extends StatelessWidget {
  const _NavRow({
    required this.icon,
    required this.color,
    required this.title,
    required this.subtitle,
    required this.onTap,
  });

  final IconData icon;
  final Color color;
  final String title;
  final String subtitle;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return ListTile(
      contentPadding: const EdgeInsets.symmetric(horizontal: Space.lg, vertical: Space.xs),
      leading: IconBadge(icon, color: color),
      title: Text(title),
      subtitle: Text(subtitle),
      trailing: Icon(Icons.chevron_right_rounded, color: context.colors.onSurfaceVariant),
      onTap: () {
        tapFeedback();
        onTap();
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
    final title = calm
        ? (stats.thisWeek == 0 ? 'All quiet this week' : 'You\'re all caught up')
        : '${stats.unread} alert${stats.unread == 1 ? '' : 's'} to review';
    final body = calm
        ? 'No new alerts. Protection keeps running in the background.'
        : stats.highThisWeek > 0
            ? '${stats.highThisWeek} high-severity this week. Start with those.'
            : 'Nothing high-severity. Review when you have a moment.';

    return Padding(
      padding: const EdgeInsets.fromLTRB(Space.lg, Space.sm, Space.lg, Space.lg),
      child: GradientHero(
        title: title,
        subtitle: body,
        icon: calm ? Icons.verified_user_rounded : Icons.notifications_active_rounded,
        gradient: calm ? context.brand.calmGradient : context.brand.heroGradient,
        semanticLabel: calm ? null : 'Review unread alerts',
        trailing: calm ? null : const Icon(Icons.chevron_right_rounded, color: Colors.white),
        onTap: calm ? null : onTap,
        footer: Wrap(
          spacing: Space.sm,
          runSpacing: Space.sm,
          children: [
            HeroPill(
              icon: Icons.calendar_today_rounded,
              label: '${stats.thisWeek} this week',
            ),
            if (stats.highThisWeek > 0)
              HeroPill(
                icon: Severity.high.icon,
                label: '${stats.highThisWeek} high severity',
              ),
            if (calm)
              const HeroPill(icon: Icons.shield_outlined, label: 'Watching quietly'),
          ],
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

    Widget row(Widget a, Widget b) => IntrinsicHeight(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Expanded(child: a),
              const SizedBox(width: Space.md),
              Expanded(child: b),
            ],
          ),
        );

    return Column(
      children: [
        row(
          StatCard(
            label: 'This week',
            value: '${stats.thisWeek}',
            count: stats.thisWeek,
            icon: Icons.calendar_month_outlined,
            color: context.colors.primary,
            note: delta,
            noteColor: good ? context.brand.success : null,
            noteIcon: change == null
                ? null
                : change > 0
                    ? Icons.trending_up
                    : change < 0
                        ? Icons.trending_down
                        : Icons.trending_flat,
          ),
          StatCard(
            label: 'High severity',
            value: '${stats.highThisWeek}',
            count: stats.highThisWeek,
            icon: Severity.high.icon,
            color: context.severity.high,
            note: 'last 7 days',
            onTap: () => onShowAlerts(const AlertFilter(severities: {Severity.high})),
          ),
        ),
        const SizedBox(height: Space.md),
        row(
          StatCard(
            label: 'Unread',
            value: '${stats.unread}',
            count: stats.unread,
            icon: Icons.mark_email_unread_outlined,
            color: context.brand.accent,
            onTap: () => onShowAlerts(const AlertFilter(unreadOnly: true)),
          ),
          StatCard(
            label: 'Most alerts on',
            value: stats.topApp ?? '—',
            small: true,
            icon: Icons.apps_rounded,
            color: context.brand.child,
            note: 'last 7 days',
            onTap: stats.topApp == null
                ? null
                : () => onShowAlerts(AlertFilter(app: stats.topApp)),
          ),
        ),
      ],
    );
  }
}

/// Seven rounded bars that grow in on first show. Exact counts on long-press
/// (Tooltip) and for screen readers; only the busiest day is labelled.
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
    const barArea = 104.0;
    final reduce = MediaQuery.maybeDisableAnimationsOf(context) ?? false;

    return Card(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(Space.md, Space.lg, Space.md, Space.md),
        child: maxV == 0
            ? SizedBox(
                height: barArea,
                child: Center(
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(Icons.wb_sunny_outlined, color: context.brand.child, size: 20),
                      const SizedBox(width: Space.sm),
                      Flexible(
                        child: Text('No alerts in the last 7 days',
                            style: context.text.bodyMedium?.copyWith(color: c.onSurfaceVariant)),
                      ),
                    ],
                  ),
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
                        final h = v == 0 ? 4.0 : math.max(8.0, barArea * v / maxV);
                        final isPeak = i == peak;
                        return Tooltip(
                          message: '$name: $v alert${v == 1 ? '' : 's'}',
                          child: Semantics(
                            label: '$name, $v alert${v == 1 ? '' : 's'}',
                            excludeSemantics: true,
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                SizedBox(
                                  height: 18,
                                  child: isPeak
                                      ? Text('$v',
                                          style: context.text.labelSmall
                                              ?.copyWith(color: c.primary, fontWeight: FontWeight.w800))
                                      : null,
                                ),
                                TweenAnimationBuilder<double>(
                                  tween: Tween<double>(begin: reduce ? h : 0, end: h),
                                  duration: Motion.of(context, Duration(milliseconds: 420 + i * 40)),
                                  curve: Motion.curve,
                                  builder: (context, value, _) => Container(
                                    height: value,
                                    margin: const EdgeInsets.symmetric(horizontal: 5),
                                    decoration: BoxDecoration(
                                      borderRadius: Radii.bar,
                                      color: v == 0 ? c.surfaceContainerHighest : null,
                                      gradient: v == 0
                                          ? null
                                          : LinearGradient(
                                              begin: Alignment.topCenter,
                                              end: Alignment.bottomCenter,
                                              colors: isPeak
                                                  ? [context.brand.heroEnd, c.primary]
                                                  : [
                                                      c.primary.withValues(alpha: 0.55),
                                                      c.primary.withValues(alpha: 0.35),
                                                    ],
                                            ),
                                    ),
                                  ),
                                ),
                                const SizedBox(height: Space.sm),
                                Text(
                                  name,
                                  maxLines: 1,
                                  overflow: TextOverflow.clip,
                                  style: context.text.labelSmall?.copyWith(
                                    color: i == 6 ? c.onSurface : c.onSurfaceVariant,
                                    fontWeight: i == 6 ? FontWeight.w800 : null,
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

/// Horizontal bars, one hue per category (name and icon always shown).
class _CategoryBars extends StatelessWidget {
  const _CategoryBars({required this.entries});
  final List<MapEntry<String, int>> entries;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final b = Theme.of(context).brightness;
    final maxV = entries.first.value;
    final reduce = MediaQuery.maybeDisableAnimationsOf(context) ?? false;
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
                      Icon(CategoryStyle.icon(e.key),
                          size: 18, color: CategoryStyle.foreground(e.key, b)),
                      const SizedBox(width: Space.sm),
                      SizedBox(
                        width: 112,
                        child: Text(categoryName(e.key),
                            style: context.text.bodyMedium,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis),
                      ),
                      Expanded(
                        child: LayoutBuilder(
                          builder: (_, box) => Stack(
                            children: [
                              Container(
                                height: 10,
                                decoration: BoxDecoration(
                                  color: c.surfaceContainerHighest.withValues(alpha: 0.6),
                                  borderRadius: Radii.chip,
                                ),
                              ),
                              TweenAnimationBuilder<double>(
                                tween: Tween<double>(begin: reduce ? 1 : 0, end: 1),
                                duration: Motion.of(context, const Duration(milliseconds: 600)),
                                curve: Motion.curve,
                                builder: (context, t, _) => Container(
                                  height: 10,
                                  width: math.max(10.0, box.maxWidth * e.value / maxV) * t,
                                  decoration: BoxDecoration(
                                    color: CategoryStyle.hue(e.key),
                                    borderRadius: Radii.chip,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                      SizedBox(
                        width: 36,
                        child: Text('${e.value}',
                            textAlign: TextAlign.end,
                            style: context.text.labelLarge?.copyWith(fontWeight: FontWeight.w800)),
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
          contentPadding: const EdgeInsets.symmetric(horizontal: Space.lg, vertical: Space.sm),
          leading: IconBadge(Icons.person_add_alt_1_rounded, color: context.brand.child),
          title: const Text('No child linked yet'),
          subtitle: const Text('Add a profile and share your invite code'),
          trailing: Icon(Icons.chevron_right_rounded, color: c.onSurfaceVariant),
          onTap: () {
            tapFeedback();
            onAdd();
          },
        ),
      );
    }
    return Card(
      child: Column(
        children: [
          for (var i = 0; i < children.length; i++) ...[
            if (i > 0) const Divider(indent: 72),
            ListTile(
              contentPadding: const EdgeInsets.symmetric(horizontal: Space.lg, vertical: Space.xs),
              leading: InitialAvatar(children[i].name),
              title: Text(children[i].name.isEmpty ? 'Child' : children[i].name),
              subtitle: Text(_statusText(children[i])),
              trailing: _statusIcon(context, children[i], c),
            ),
          ],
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
        child: IconBadge(Icons.error_outline, color: context.severity.medium, size: 32),
      );
    }
    return Tooltip(
      message: 'Protected',
      child: IconBadge(Icons.verified_user, color: context.severity.safe, size: 32),
    );
  }
}
