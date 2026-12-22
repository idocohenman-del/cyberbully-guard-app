import 'package:flutter/material.dart';

import '../../models/alert.dart' show categoryName;
import '../../models/family.dart';
import '../../services/api_service.dart';
import '../../services/server_features.dart';
import '../../theme/app_theme.dart';
import '../../widgets/common.dart';

/// Two calm views instead of a feed of scary messages:
///  * Wellbeing: this week vs last, per child, in plain language.
///  * Patterns: which apps and which times of day the alerts come from.
/// Both are numbers only: the server sends no message text or sender names.
class ReportsScreen extends StatelessWidget {
  const ReportsScreen({super.key, required this.children, this.initialTab = 0});

  /// child id -> first name, for the child filter.
  final Map<String, String> children;
  final int initialTab;

  @override
  Widget build(BuildContext context) {
    final hasInsights = ServerFeatures.has(ServerFeatures.insights);
    final hasWellbeing = ServerFeatures.has(ServerFeatures.wellbeing);
    final tabs = [
      if (hasWellbeing) const Tab(icon: Icon(Icons.favorite_outline), text: 'Wellbeing'),
      if (hasInsights) const Tab(icon: Icon(Icons.insights), text: 'Patterns'),
    ];
    if (tabs.isEmpty) {
      return Scaffold(
        appBar: AppBar(title: const Text('Reports')),
        body: ReadableWidth(child: const MessageView(
          icon: Icons.update,
          title: 'Not available yet',
          body: 'Your server version does not have reports yet.',
        )),
      );
    }
    return DefaultTabController(
      length: tabs.length,
      initialIndex: initialTab < 0 ? 0 : (initialTab >= tabs.length ? tabs.length - 1 : initialTab),
      child: Scaffold(
        appBar: AppBar(title: const Text('Reports'), bottom: TabBar(tabs: tabs)),
        body: ReadableWidth(child: TabBarView(
          children: [
            if (hasWellbeing) _WellbeingView(children: children),
            if (hasInsights) _InsightsView(children: children),
          ],
        )),
      ),
    );
  }
}

// ── Shared: child + period pickers ───────────────────────────────────────────

class _Filters extends StatelessWidget {
  const _Filters({
    required this.children,
    required this.childId,
    required this.onChild,
    required this.days,
    required this.dayOptions,
    required this.onDays,
  });

  final Map<String, String> children;
  final String? childId;
  final ValueChanged<String?> onChild;
  final int days;
  final List<int> dayOptions;
  final ValueChanged<int> onDays;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(Space.lg, Space.lg, Space.lg, 0),
      child: Wrap(
        spacing: Space.md,
        runSpacing: Space.sm,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          AdaptiveSegments(
                child: SegmentedButton<int>(
            showSelectedIcon: false,
            segments: [for (final d in dayOptions) ButtonSegment(value: d, label: Text('$d days'))],
            selected: {days},
            onSelectionChanged: (v) {
              selectFeedback();
              onDays(v.first);
            },
          ),
              ),
          if (children.length > 1)
            // Bounded width + ellipsis: a long child name with large text
            // must not push the dropdown off screen (it overflowed by 243 px
            // at 1.8x). Full width when text is large, compact otherwise.
            SizedBox(
              width: MediaQuery.textScalerOf(context).scale(10) > 12.5 ? double.infinity : 220,
              child: DropdownButton<String?>(
                isExpanded: true,
                value: childId,
                hint: const Text('All children', maxLines: 1, overflow: TextOverflow.ellipsis),
                items: [
                  const DropdownMenuItem<String?>(
                    value: null,
                    child: Text('All children', maxLines: 1, overflow: TextOverflow.ellipsis),
                  ),
                  for (final e in children.entries)
                    DropdownMenuItem<String?>(
                      value: e.key,
                      child: Text(e.value, maxLines: 1, overflow: TextOverflow.ellipsis),
                    ),
                ],
                onChanged: onChild,
              ),
            ),
        ],
      ),
    );
  }
}

// ── Wellbeing ────────────────────────────────────────────────────────────────

class _WellbeingView extends StatefulWidget {
  const _WellbeingView({required this.children});
  final Map<String, String> children;

  @override
  State<_WellbeingView> createState() => _WellbeingViewState();
}

class _WellbeingViewState extends State<_WellbeingView> with AutomaticKeepAliveClientMixin {
  WellbeingReport? _report;
  String? _error;
  int _days = 7;
  String? _childId;

  @override
  bool get wantKeepAlive => true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _error = null);
    try {
      final r = await ApiService.wellbeing(days: _days, childId: _childId);
      if (mounted) setState(() => _report = r);
    } on ApiException catch (e) {
      if (mounted) setState(() => _error = e.message);
    }
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    final r = _report;
    if (_error != null) {
      return StateSwitcher(
          stateKey: 'error', child: ErrorView(message: _error!, onRetry: _load));
    }
    if (r == null) return const StateSwitcher(stateKey: 'loading', child: LoadingView());
    return StateSwitcher(stateKey: 'content', child: RefreshIndicator(
      onRefresh: _load,
      child: ListView(
        padding: const EdgeInsets.only(bottom: Space.xxl),
        children: [
          _Filters(
            children: widget.children,
            childId: _childId,
            onChild: (v) {
              setState(() => _childId = v);
              _load();
            },
            days: _days,
            dayOptions: const [7, 14, 30],
            onDays: (d) {
              setState(() => _days = d);
              _load();
            },
          ),
          if (!r.comparisonComplete)
            Padding(
              padding: const EdgeInsets.fromLTRB(Space.lg, Space.md, Space.lg, 0),
              child: Text(
                'Alerts are kept for a shorter time than this comparison needs, so "the period before" may look emptier.',
                style: context.text.bodySmall?.copyWith(color: context.colors.onSurfaceVariant),
              ),
            ),
          if (r.children.isEmpty)
            const SizedBox(
              height: 300,
              child: MessageView(
                  icon: Icons.family_restroom,
                  badgeIcon: Icons.link_rounded,
                  title: 'No children linked yet'),
            ),
          for (var i = 0; i < r.children.length; i++)
            FadeSlideIn(
              index: i,
              child: _ChildReportCard(report: r.children[i], days: r.days),
            ),
        ],
      ),
    ));
  }
}

class _ChildReportCard extends StatelessWidget {
  const _ChildReportCard({required this.report, required this.days});
  final ChildWellbeing report;
  final int days;

  @override
  Widget build(BuildContext context) {
    final r = report;
    final c = context.colors;
    final (IconData trendIcon, String trendText, Color trendColor) = switch (r.trend) {
      'up' => (Icons.trending_up, 'More than before (${r.previousTotal})', context.severity.medium),
      'down' => (Icons.trending_down, 'Fewer than before (${r.previousTotal})', context.brand.success),
      'new' => (Icons.fiber_new_outlined, 'None the period before', c.onSurfaceVariant),
      _ => (Icons.trending_flat, 'About the same as before', c.onSurfaceVariant),
    };
    final maxDay = r.byDay.fold<int>(0, (m, d) => d.alerts > m ? d.alerts : m);

    return Padding(
      padding: const EdgeInsets.fromLTRB(Space.lg, Space.lg, Space.lg, 0),
      child: Card(
        child: Padding(
          padding: const EdgeInsets.all(Space.lg),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  InitialAvatar(r.firstName, radius: 22),
                  const SizedBox(width: Space.md),
                  Expanded(child: Text(r.firstName, style: context.text.titleMedium)),
                  AnimatedCount(r.alertsTotal,
                      style: context.text.headlineSmall?.copyWith(fontWeight: FontWeight.w800)),
                  const SizedBox(width: Space.xs),
                  Text(r.alertsTotal == 1 ? 'alert' : 'alerts', style: context.text.bodySmall),
                ],
              ),
              const SizedBox(height: Space.sm),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: Space.md, vertical: Space.xs + 1),
                decoration: BoxDecoration(
                  color: trendColor.withValues(alpha: context.isDark ? 0.18 : 0.10),
                  borderRadius: Radii.chip,
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(trendIcon, size: 16, color: context.readable(trendColor)),
                    const SizedBox(width: Space.xs),
                    Flexible(
                      child: Text(trendText,
                          style: context.text.labelLarge
                              ?.copyWith(color: context.readable(trendColor))),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: Space.md),
              for (final line in r.summary)
                Padding(
                  padding: const EdgeInsets.only(bottom: Space.xs),
                  child: Text(line, style: context.text.bodyMedium),
                ),
              if (r.byDay.isNotEmpty && maxDay > 0) ...[
                const SizedBox(height: Space.md),
                SizedBox(
                  height: 56,
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      for (final d in r.byDay)
                        Expanded(
                          child: Tooltip(
                            message: '${d.date}: ${d.alerts}',
                            child: Container(
                              margin: const EdgeInsets.symmetric(horizontal: 1.5),
                              height: d.alerts == 0 ? 2.0 : 6 + 50 * d.alerts / maxDay,
                              decoration: BoxDecoration(
                                color: d.alerts == 0 ? c.surfaceContainerHighest : null,
                                gradient: d.alerts == 0
                                    ? null
                                    : LinearGradient(
                                        begin: Alignment.topCenter,
                                        end: Alignment.bottomCenter,
                                        colors: [context.brand.heroEnd, c.primary],
                                      ),
                                borderRadius: Radii.bar,
                              ),
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
              ],
              if (r.byCategory.isNotEmpty) ...[
                const SizedBox(height: Space.md),
                Wrap(
                  spacing: Space.sm,
                  runSpacing: Space.xs,
                  children: [
                    for (final e in (r.byCategory.entries.toList()..sort((a, b) => b.value.compareTo(a.value))))
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: Space.md, vertical: 6),
                        decoration: BoxDecoration(
                          color: CategoryStyle.background(e.key, Theme.of(context).brightness),
                          borderRadius: Radii.chip,
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(CategoryStyle.icon(e.key),
                                size: 14,
                                color: CategoryStyle.foreground(e.key, Theme.of(context).brightness)),
                            const SizedBox(width: Space.xs),
                            Flexible(
                              child: Text(
                                '${categoryName(e.key)} · ${e.value}',
                                style: context.text.labelMedium?.copyWith(
                                  color: CategoryStyle.foreground(
                                      e.key, Theme.of(context).brightness),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                  ],
                ),
              ],
              const Divider(height: Space.xl),
              Wrap(
                spacing: Space.lg,
                runSpacing: Space.sm,
                children: [
                  _Fact(icon: Icons.priority_high_rounded, label: 'High risk', value: '${r.bySeverity['3'] ?? 0}'),
                  _Fact(icon: Icons.repeat, label: 'Repeat senders', value: '${r.repeatSenders}'),
                  _Fact(icon: Icons.volunteer_activism_outlined, label: 'Asked for help', value: '${r.helpRequests}'),
                  if (r.checkinsSent > 0)
                    _Fact(
                        icon: Icons.waving_hand_outlined,
                        label: 'Check-ins answered',
                        value: '${r.checkinsAnswered}/${r.checkinsSent}'),
                  if (r.topApps.isNotEmpty)
                    _Fact(icon: Icons.apps, label: 'Top app', value: r.topApps.first.key),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _Fact extends StatelessWidget {
  const _Fact({required this.icon, required this.label, required this.value});
  final IconData icon;
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.fromLTRB(Space.sm, Space.xs + 2, Space.md, Space.xs + 2),
      decoration: BoxDecoration(
        color: context.colors.surfaceContainer,
        borderRadius: Radii.field,
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 16, color: context.colors.primary),
          const SizedBox(width: Space.xs + 2),
          Flexible(child: Text('$label: ', style: context.text.bodySmall)),
          Text(value, style: context.text.labelLarge?.copyWith(fontWeight: FontWeight.w800)),
        ],
      ),
    );
  }
}

// ── Patterns (per-app, time of day) ─────────────────────────────────────────

class _InsightsView extends StatefulWidget {
  const _InsightsView({required this.children});
  final Map<String, String> children;

  @override
  State<_InsightsView> createState() => _InsightsViewState();
}

class _InsightsViewState extends State<_InsightsView> with AutomaticKeepAliveClientMixin {
  RiskInsights? _data;
  String? _error;
  int _days = 30;
  String? _childId;

  @override
  bool get wantKeepAlive => true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _error = null);
    try {
      final d = await ApiService.insights(days: _days, childId: _childId);
      if (mounted) setState(() => _data = d);
    } on ApiException catch (e) {
      if (mounted) setState(() => _error = e.message);
    }
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    final d = _data;
    if (_error != null) {
      return StateSwitcher(
          stateKey: 'error', child: ErrorView(message: _error!, onRetry: _load));
    }
    if (d == null) return const StateSwitcher(stateKey: 'loading', child: LoadingView());
    final c = context.colors;
    final maxBand = d.bands.fold<int>(0, (m, b) => b.alerts > m ? b.alerts : m);
    final maxHour = d.byHour.fold<int>(0, (m, h) => h > m ? h : m);

    return StateSwitcher(stateKey: 'content', child: RefreshIndicator(
      onRefresh: _load,
      child: ListView(
        padding: const EdgeInsets.only(bottom: Space.xxl),
        children: [
          _Filters(
            children: widget.children,
            childId: _childId,
            onChild: (v) {
              setState(() => _childId = v);
              _load();
            },
            days: _days,
            dayOptions: const [7, 30, 90],
            onDays: (v) {
              setState(() => _days = v);
              _load();
            },
          ),
          // ── What stands out ──────────────────────────────────────────────
          Padding(
            padding: const EdgeInsets.fromLTRB(Space.lg, Space.lg, Space.lg, 0),
            child: FadeSlideIn(
              child: GradientHero(
                icon: Icons.lightbulb_outline,
                title: 'What stands out',
                footer: d.insights.isEmpty
                    ? null
                    : Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          for (final line in d.insights)
                            Padding(
                              padding: const EdgeInsets.only(top: Space.xs),
                              child: Row(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  const Padding(
                                    padding: EdgeInsets.only(top: 3, right: Space.sm),
                                    child: Icon(Icons.star_outline,
                                        size: 14, color: Colors.white),
                                  ),
                                  Expanded(
                                    child: Text(line,
                                        style: context.text.bodyMedium?.copyWith(
                                            color: Colors.white.withValues(alpha: 0.92))),
                                  ),
                                ],
                              ),
                            ),
                        ],
                      ),
              ),
            ),
          ),
          if (d.apps.isNotEmpty) ...[
            const SectionHeader('BY APP'),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: Space.lg),
              child: Card(
                child: Column(
                  children: [
                    for (final a in d.apps.take(8))
                      ListTile(
                        leading: IconBadge(Icons.apps, color: c.primary, size: 36),
                        title: Row(
                          children: [
                            Expanded(child: Text(a.app)),
                            Text('${a.alerts}', style: context.text.titleMedium),
                          ],
                        ),
                        subtitle: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const SizedBox(height: Space.xs),
                            ClipRRect(
                              borderRadius: Radii.bar,
                              child: LinearProgressIndicator(
                                value: a.share / 100,
                                minHeight: 6,
                                backgroundColor: c.surfaceContainerHighest,
                                semanticsLabel: '${a.app} share',
                                semanticsValue: '${a.share} percent',
                              ),
                            ),
                            const SizedBox(height: Space.xs),
                            Text([
                              '${a.share}% of alerts',
                              if (a.peakBand.isNotEmpty) 'mostly ${_bandShort(a.peakBand)}',
                              if (a.topCategory != null) categoryName(a.topCategory!).toLowerCase(),
                              if (a.high > 0) '${a.high} high risk',
                            ].join(' · ')),
                          ],
                        ),
                      ),
                  ],
                ),
              ),
            ),
          ],
          if (d.total > 0) ...[
            const SectionHeader('BY TIME OF DAY'),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: Space.lg),
              child: Card(
                child: Padding(
                  padding: const EdgeInsets.all(Space.lg),
                  child: Column(
                    children: [
                      for (final b in d.bands)
                        Padding(
                          padding: const EdgeInsets.only(bottom: Space.sm),
                          child: Row(
                            children: [
                              SizedBox(
                                width: 110,
                                child: Text(_bandShort(b.band),
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: context.text.bodySmall),
                              ),
                              Expanded(
                                child: ClipRRect(
                                  borderRadius: Radii.bar,
                                  child: LinearProgressIndicator(
                                    value: maxBand == 0 ? 0.0 : b.alerts / maxBand,
                                    minHeight: 10,
                                    backgroundColor: c.surfaceContainerHighest,
                                    color: (b.band == 'late' || b.band == 'night') ? context.severity.medium : c.primary,
                                    semanticsLabel: b.label,
                                    semanticsValue: '${b.alerts} alerts',
                                  ),
                                ),
                              ),
                              SizedBox(
                                width: 40,
                                child: Text('${b.alerts}',
                                    maxLines: 1, textAlign: TextAlign.end),
                              ),
                            ],
                          ),
                        ),
                      const SizedBox(height: Space.md),
                      SizedBox(
                        height: 48,
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.end,
                          children: [
                            for (var h = 0; h < 24; h++)
                              Expanded(
                                child: Tooltip(
                                  message: '${h.toString().padLeft(2, '0')}:00 · ${d.byHour[h]}',
                                  child: Container(
                                    margin: const EdgeInsets.symmetric(horizontal: 1),
                                    height: maxHour == 0 || d.byHour[h] == 0 ? 2.0 : 4 + 44 * d.byHour[h] / maxHour,
                                    decoration: BoxDecoration(
                                      color: d.byHour[h] == 0
                                          ? c.outlineVariant
                                          : (h >= 22 || h < 6) ? context.severity.medium : c.primary,
                                      borderRadius: Radii.bar,
                                    ),
                                  ),
                                ),
                              ),
                          ],
                        ),
                      ),
                      const SizedBox(height: Space.xs),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          for (final t in const ['00', '06', '12', '18', '23'])
                            Text(t, style: context.text.labelSmall?.copyWith(color: c.onSurfaceVariant)),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ],
          Padding(
            padding: const EdgeInsets.all(Space.lg),
            child: Text(
              'Times are in your family\'s time zone. False alarms you marked are left out. '
              'Only counts are used: no messages, no names.',
              style: context.text.bodySmall?.copyWith(color: c.onSurfaceVariant),
            ),
          ),
        ],
      ),
    ));
  }

  static String _bandShort(String band) => switch (band) {
        'night' => '00:00-06:00',
        'morning' => 'Morning',
        'school' => 'School hours',
        'afternoon' => 'Afternoon',
        'evening' => 'Evening',
        'late' => 'After 22:00',
        _ => band,
      };
}
