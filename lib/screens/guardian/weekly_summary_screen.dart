import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../models/alert.dart';
import '../../models/family.dart';
import '../../services/api_service.dart';
import '../../services/server_features.dart';
import '../../services/weekly_summary.dart';
import '../../theme/app_theme.dart';
import '../../widgets/common.dart';
import 'alerts_controller.dart';

/// "This week at a glance": this week vs last week for the whole family, by
/// category and by child, plus the server's plain-language lines and
/// check-in/help counts (GET /reports/wellbeing). Counts only, no messages.
class WeeklySummaryScreen extends StatefulWidget {
  const WeeklySummaryScreen({super.key, required this.controller, this.onOpenReports});
  final AlertsController controller;
  final void Function(int tab)? onOpenReports;

  @override
  State<WeeklySummaryScreen> createState() => _WeeklySummaryScreenState();
}

class _WeeklySummaryScreenState extends State<WeeklySummaryScreen> {
  WellbeingReport? _report;

  @override
  void initState() {
    super.initState();
    _loadReport();
  }

  Future<void> _loadReport() async {
    if (!ServerFeatures.has(ServerFeatures.wellbeing)) return;
    try {
      final r = await ApiService.wellbeing(days: 7);
      if (mounted) setState(() => _report = r);
    } on ApiException {
      // offline: the on-phone numbers below still work
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('This week')),
      body: ListenableBuilder(
        listenable: widget.controller,
        builder: (context, _) {
          final s = WeeklySummary.build(widget.controller.all);
          final c = context.colors;
          final r = _report;
          final help = r?.children.fold<int>(0, (n, k) => n + k.helpRequests) ?? 0;
          final sent = r?.children.fold<int>(0, (n, k) => n + k.checkinsSent) ?? 0;
          final answered = r?.children.fold<int>(0, (n, k) => n + k.checkinsAnswered) ?? 0;
          return RefreshIndicator(
            onRefresh: () async {
              await Future.wait([widget.controller.refresh(), _loadReport()]);
            },
            child: ListView(
              physics: const AlwaysScrollableScrollPhysics(),
              padding: const EdgeInsets.only(bottom: Space.xxl),
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(Space.lg, Space.sm, Space.lg, 0),
                  child: FadeSlideIn(
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        gradient: context.brand.heroGradient,
                        borderRadius: Radii.hero,
                      ),
                      child: Padding(
                        padding: const EdgeInsets.all(Space.xl),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              crossAxisAlignment: CrossAxisAlignment.end,
                              children: [
                                Text(
                                  '${s.thisWeek}',
                                  style: context.text.displaySmall?.copyWith(color: Colors.white),
                                ),
                                const SizedBox(width: Space.sm),
                                Flexible(
                                  child: Padding(
                                    padding: const EdgeInsets.only(bottom: Space.xs),
                                    child: Text('alerts in 7 days',
                                        style: context.text.titleMedium
                                            ?.copyWith(color: Colors.white)),
                                  ),
                                ),
                                const SizedBox(width: Space.sm),
                                _Trend(trend: s.trend, onGradient: true),
                              ],
                            ),
                            const SizedBox(height: Space.sm),
                            for (final line in s.highlights())
                              Padding(
                                padding: const EdgeInsets.only(top: Space.xs),
                                child: Text(line,
                                    style: context.text.bodyMedium?.copyWith(
                                        color: Colors.white.withValues(alpha: 0.9))),
                              ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
                if (s.categories.isNotEmpty) ...[
                  const SectionHeader('BY CATEGORY · THIS WEEK VS LAST'),
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: Space.lg),
                    child: Card(
                      child: Column(
                        children: [
                          for (final cat in s.categories)
                            Padding(
                              padding: const EdgeInsets.fromLTRB(
                                  Space.lg, Space.md, Space.lg, Space.md),
                              child: Row(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  IconBadge(CategoryStyle.icon(cat.category),
                                      color: CategoryStyle.hue(cat.category), size: 36),
                                  const SizedBox(width: Space.md),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment: CrossAxisAlignment.start,
                                      children: [
                                        Row(
                                          children: [
                                            Expanded(
                                              child: Text(categoryName(cat.category),
                                                  style: context.text.titleSmall),
                                            ),
                                            const SizedBox(width: Space.sm),
                                            Text(
                                              '${cat.thisWeek} / ${cat.lastWeek}',
                                              style: context.text.labelLarge
                                                  ?.copyWith(fontWeight: FontWeight.w800),
                                            ),
                                          ],
                                        ),
                                        _Bars(
                                          color: CategoryStyle.hue(cat.category),
                                          thisWeek: cat.thisWeek,
                                          lastWeek: cat.lastWeek,
                                          max: s.categories
                                              .map((x) =>
                                                  x.thisWeek > x.lastWeek ? x.thisWeek : x.lastWeek)
                                              .fold<int>(1, (m, v) => v > m ? v : m),
                                        ),
                                      ],
                                    ),
                                  ),
                                ],
                              ),
                            ),
                        ],
                      ),
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(Space.lg, Space.xs, Space.lg, 0),
                    child: Text('Numbers: this week / last week. An alert can have several categories.',
                        style: context.text.bodySmall?.copyWith(color: c.onSurfaceVariant)),
                  ),
                ],
                if (s.children.length > 1) ...[
                  const SectionHeader('BY CHILD'),
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: Space.lg),
                    child: Card(
                      child: Column(
                        children: [
                          for (final k in s.children)
                            Padding(
                              padding: const EdgeInsets.fromLTRB(
                                  Space.lg, Space.md, Space.lg, Space.md),
                              child: Row(
                                children: [
                                  InitialAvatar(k.name),
                                  const SizedBox(width: Space.md),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment: CrossAxisAlignment.start,
                                      children: [
                                        Text(k.name, style: context.text.titleSmall),
                                        Text(
                                          '${k.lastWeek} last week'
                                          '${k.high > 0 ? ' · ${k.high} high severity' : ''}',
                                          style: context.text.bodySmall
                                              ?.copyWith(color: c.onSurfaceVariant),
                                        ),
                                      ],
                                    ),
                                  ),
                                  const SizedBox(width: Space.sm),
                                  Text('${k.thisWeek}',
                                      style: context.text.titleLarge
                                          ?.copyWith(fontWeight: FontWeight.w800)),
                                ],
                              ),
                            ),
                        ],
                      ),
                    ),
                  ),
                ],
                const SectionHeader('THIS WEEK'),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: Space.lg),
                  child: Card(
                    child: Column(
                      children: [
                        _Fact('Reviewed (resolved)', '${s.reviewed} of ${s.thisWeek}'),
                        if (s.busiestDay != null)
                          _Fact('Busiest day', DateFormat('EEEE d MMM').format(s.busiestDay!)),
                        if (s.topApp != null) _Fact('Most alerts on', s.topApp!),
                        if (r != null) ...[
                          _Fact('Asked you for help', '$help'),
                          if (sent > 0) _Fact('Check-ins answered', '$answered of $sent'),
                        ],
                      ],
                    ),
                  ),
                ),
                if (r != null)
                  for (final k in r.children)
                    if (k.summary.isNotEmpty) ...[
                      SectionHeader(k.firstName.toUpperCase()),
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: Space.lg),
                        child: Text(k.summary.join(' '), style: context.text.bodyMedium),
                      ),
                    ],
                if (widget.onOpenReports != null)
                  Padding(
                    padding: const EdgeInsets.all(Space.lg),
                    child: OutlinedButton.icon(
                      onPressed: () {
                        tapFeedback();
                        widget.onOpenReports!(1);
                      },
                      icon: const Icon(Icons.insights),
                      label: const Text('See patterns by app and time of day'),
                    ),
                  ),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: Space.lg),
                  child: Text(
                    (widget.controller.windowCapped
                            ? 'There were more than ${AlertsController.maxWindowAlerts} alerts in two '
                                'weeks: these numbers count the newest ${AlertsController.maxWindowAlerts}. '
                            : '') +
                        'Test alerts and alerts marked "not bullying" are left out.',
                    textAlign: TextAlign.center,
                    style: context.text.bodySmall?.copyWith(color: c.onSurfaceVariant),
                  ),
                ),
              ],
            ),
          );
        },
      ),
    );
  }
}

class _Trend extends StatelessWidget {
  const _Trend({required this.trend, this.onGradient = false});
  final String trend;
  final bool onGradient;

  @override
  Widget build(BuildContext context) {
    final (IconData icon, Color color, String label) = switch (trend) {
      'up' => (Icons.trending_up, context.severity.medium, 'More than last week'),
      'down' => (Icons.trending_down, context.brand.success, 'Fewer than last week'),
      'new' => (Icons.fiber_new_outlined, context.severity.low, 'New this week'),
      _ => (Icons.trending_flat, context.colors.onSurfaceVariant, 'About the same'),
    };
    if (onGradient) {
      return Tooltip(
        message: label,
        child: Container(
          width: 44,
          height: 44,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: Colors.white.withValues(alpha: 0.18),
            border: Border.all(color: Colors.white.withValues(alpha: 0.25)),
          ),
          child: Icon(icon, color: Colors.white, size: 26, semanticLabel: label),
        ),
      );
    }
    return Tooltip(message: label, child: Icon(icon, color: color, size: 32, semanticLabel: label));
  }
}

class _Bars extends StatelessWidget {
  const _Bars({
    required this.thisWeek,
    required this.lastWeek,
    required this.max,
    this.color,
  });
  final int thisWeek;
  final int lastWeek;
  final int max;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    Widget bar(int v, Color color) => ClipRRect(
          borderRadius: Radii.bar,
          child: TweenAnimationBuilder<double>(
            tween: Tween<double>(begin: 0, end: max <= 0 ? 0 : v / max),
            duration: Motion.of(context, const Duration(milliseconds: 600)),
            curve: Motion.curve,
            builder: (context, t, _) => LinearProgressIndicator(
              value: t,
              minHeight: 6,
              color: color,
              backgroundColor: c.surfaceContainerHighest,
            ),
          ),
        );
    return Padding(
      padding: const EdgeInsets.only(top: Space.xs),
      child: Column(
        children: [
          bar(thisWeek, color ?? c.primary),
          const SizedBox(height: Space.xxs),
          bar(lastWeek, c.outline),
        ],
      ),
    );
  }
}

class _Fact extends StatelessWidget {
  const _Fact(this.label, this.value);
  final String label;
  final String value;

  // Label left, value right; when both don't fit (large text) the value
  // moves under the label instead of squeezing it.
  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.symmetric(horizontal: Space.lg, vertical: Space.sm + 2),
        child: SizedBox(
          width: double.infinity,
          child: Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: Space.md,
            runSpacing: Space.xxs,
            children: [
              Text(label, style: context.text.bodyMedium),
              Text(value,
                  style: context.text.titleSmall?.copyWith(fontWeight: FontWeight.w800)),
            ],
          ),
        ),
      );
}
