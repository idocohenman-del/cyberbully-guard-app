import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../models/alert.dart';
import '../../models/family.dart';
import '../../models/summary.dart';
import '../../services/api_service.dart';
import '../../services/guardian_onboarding.dart';
import '../../services/native_actions.dart';
import '../../services/schedule_status.dart';
import '../../services/server_features.dart';
import '../../services/session.dart';
import '../../theme/app_theme.dart';
import '../../widgets/common.dart';
import 'alerts_controller.dart';
import 'dashboard_tab.dart';
import 'senders_screen.dart';

/// Extra cards at the top of the guardian's dashboard:
/// the first-run checklist (with "Share invite code"), whether notifications
/// are being held right now (quiet / school hours), and a today + this-week
/// summary from the server's digest and wellbeing endpoints.
///
/// Everything here is counts only. It reloads after each dashboard refresh
/// (at most once a minute).
class DashboardExtras extends StatefulWidget {
  const DashboardExtras({
    super.key,
    required this.controller,
    required this.inviteCode,
    required this.linked,
    required this.registeredCount,
    required this.familyLoading,
    required this.onAddChild,
    required this.onShowChildren,
    this.onOpenReports,
    this.names = const {},
  });

  final AlertsController controller;
  final String? inviteCode;
  final List<ChildSummary> linked;
  final int registeredCount;
  final bool familyLoading;
  final VoidCallback onAddChild;
  final VoidCallback onShowChildren;
  final void Function(int tab)? onOpenReports;

  /// child id -> first name (for the senders screen filter).
  final Map<String, String> names;

  @override
  State<DashboardExtras> createState() => _DashboardExtrasState();
}

class _DashboardExtrasState extends State<DashboardExtras> {
  static String get _kDismissed => 'guardian_onboarding_dismissed_${Session.userId}';
  static String get _kTestSeen => 'guardian_test_alert_seen_${Session.userId}';

  bool _dismissed = false;
  bool _testSeen = false;
  bool _prefsLoaded = false;

  // Kept across rebuilds (the dashboard list may drop this card when it is
  // scrolled away), for the signed-in account only.
  static String? _cacheUser;
  static Digest? _today;
  static WellbeingReport? _week;
  static FamilySettings? _settings;
  static DateTime _loadedAt = DateTime.fromMillisecondsSinceEpoch(0);

  ScheduleStatus? _schedule;
  bool _wasLoading = false;
  Timer? _clock;

  AlertsController get ctrl => widget.controller;

  @override
  void initState() {
    super.initState();
    ctrl.addListener(_onAlerts);
    _wasLoading = ctrl.loading;
    _loadPrefs();
    if (_cacheUser != Session.userId) {
      _cacheUser = Session.userId;
      _today = null;
      _week = null;
      _settings = null;
      _loadedAt = DateTime.fromMillisecondsSinceEpoch(0);
    }
    _computeSchedule();
    if (DateTime.now().difference(_loadedAt) > const Duration(minutes: 1)) _loadSummary();
    // Quiet/school hours start and end while the app is open: re-evaluate.
    _clock = Timer.periodic(const Duration(minutes: 1), (_) {
      if (mounted && _settings != null) setState(_computeSchedule);
    });
  }

  @override
  void dispose() {
    ctrl.removeListener(_onAlerts);
    _clock?.cancel();
    super.dispose();
  }

  Future<void> _loadPrefs() async {
    final p = await SharedPreferences.getInstance();
    if (!mounted) return;
    setState(() {
      _dismissed = p.getBool(_kDismissed) ?? false;
      _testSeen = p.getBool(_kTestSeen) ?? false;
      _prefsLoaded = true;
    });
  }

  void _onAlerts() {
    // Only what this card shows from the alert list: whether a test alert
    // arrived (setup checklist) and when a load finished. An alert being
    // marked read must not rebuild the whole card.
    var changed = false;
    if (!_testSeen && ctrl.hasTestAlert) {
      _testSeen = true;
      changed = true;
      unawaited(SharedPreferences.getInstance().then((p) => p.setBool(_kTestSeen, true)));
    }
    final finished = _wasLoading && !ctrl.loading;
    _wasLoading = ctrl.loading;
    if (finished && DateTime.now().difference(_loadedAt) > const Duration(minutes: 1)) {
      _loadSummary();
    }
    if (!changed && !finished) return;
    // Not synchronously: the controller may notify while another route builds.
    scheduleMicrotask(() {
      if (mounted) setState(() {});
    });
  }

  void _computeSchedule() {
    final s = _settings;
    if (s == null) return;
    _schedule = ScheduleStatus.compute(
      quietHours: s.quietHours,
      schoolHours: s.schoolHours,
      pushMode: s.pushMode,
      now: DateTime.now(),
    );
  }

  Future<void> _loadSummary() async {
    _loadedAt = DateTime.now();
    final jobs = <Future<void>>[
      if (ServerFeatures.has(ServerFeatures.digest))
        _quietly(() async => _today = await ApiService.digestSummary(hours: 24)),
      if (ServerFeatures.has(ServerFeatures.wellbeing))
        _quietly(() async => _week = await ApiService.wellbeing(days: 7)),
      if (ServerFeatures.has(ServerFeatures.familySettings))
        _quietly(() async {
          _settings = await ApiService.getSettings();
          _computeSchedule();
        }),
    ];
    if (jobs.isEmpty) return;
    await Future.wait(jobs);
    if (mounted) setState(() {});
  }

  /// The cards are extras: a failed request just leaves its card out.
  static Future<void> _quietly(Future<void> Function() job) async {
    try {
      await job();
    } on ApiException {
      // offline / not supported: keep what we had
    }
  }

  Future<void> _dismiss() async {
    setState(() => _dismissed = true);
    await (await SharedPreferences.getInstance()).setBool(_kDismissed, true);
  }

  Future<void> _shareInvite() async {
    final code = widget.inviteCode;
    if (code == null) return;
    final shared = await NativeActions.shareText(inviteShareText(code),
        subject: 'CyberBully Guard invite code');
    if (!shared) {
      await Clipboard.setData(ClipboardData(text: code));
      if (mounted) showSnack(context, 'Invite code copied.');
    }
  }

  GuardianOnboarding get _onboarding => GuardianOnboarding.from(
        familyCreated: widget.inviteCode != null,
        registered: widget.registeredCount,
        linked: widget.linked.length,
        protectedChildren: widget.linked.where((c) => c.protectionOn == true).length,
        testAlertSeen: _testSeen || ctrl.hasTestAlert,
      );

  @override
  Widget build(BuildContext context) {
    final ob = _onboarding;
    final showOnboarding =
        _prefsLoaded && !_dismissed && !ob.complete && !widget.familyLoading;
    final headline = _schedule?.headline;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (showOnboarding)
          Padding(
            padding: const EdgeInsets.fromLTRB(Space.lg, Space.lg, Space.lg, 0),
            child: _OnboardingCard(
              onboarding: ob,
              inviteCode: widget.inviteCode,
              onAddChild: widget.onAddChild,
              onShowChildren: widget.onShowChildren,
              onShare: _shareInvite,
              onDismiss: _dismiss,
            ),
          ),
        if (headline != null)
          Padding(
            padding: const EdgeInsets.fromLTRB(Space.lg, Space.lg, Space.lg, 0),
            child: _ScheduleBanner(text: headline, holding: _schedule?.holding ?? false),
          ),
        if (_today != null || (_week?.children.isNotEmpty ?? false))
          Padding(
            padding: const EdgeInsets.fromLTRB(Space.lg, Space.lg, Space.lg, 0),
            child: _SummaryCard(
              today: _today,
              week: _week,
              onOpen: widget.onOpenReports == null ? null : () => widget.onOpenReports!(0),
              onSenders: ServerFeatures.has(ServerFeatures.senders)
                  ? () => Navigator.push(
                      context,
                      MaterialPageRoute(builder: (_) => SendersScreen(children: widget.names)))
                  : null,
            ),
          ),
      ],
    );
  }
}

// ── First-run checklist ─────────────────────────────────────────────────────

class _OnboardingCard extends StatelessWidget {
  const _OnboardingCard({
    required this.onboarding,
    required this.inviteCode,
    required this.onAddChild,
    required this.onShowChildren,
    required this.onShare,
    required this.onDismiss,
  });

  final GuardianOnboarding onboarding;
  final String? inviteCode;
  final VoidCallback onAddChild;
  final VoidCallback onShowChildren;
  final VoidCallback onShare;
  final VoidCallback onDismiss;

  Widget _action(OnboardingStep step) {
    switch (step) {
      case OnboardingStep.childAdded:
        return FilledButton.icon(
          onPressed: onAddChild,
          icon: const Icon(Icons.person_add_alt),
          label: const Text('Add child'),
        );
      case OnboardingStep.childLinked:
        return _InviteRow(code: inviteCode, onShare: onShare);
      case OnboardingStep.familyCreated:
        return const SizedBox.shrink();
      case OnboardingStep.protectionOn:
      case OnboardingStep.testAlert:
        return OutlinedButton.icon(
          onPressed: onShowChildren,
          icon: const Icon(Icons.people_outline),
          label: const Text('See children'),
        );
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final next = onboarding.next;
    return Card(
      shape: RoundedRectangleBorder(
        borderRadius: Radii.card,
        side: BorderSide(color: c.primary.withValues(alpha: 0.35)),
      ),
      child: Padding(
        padding: const EdgeInsets.all(Space.lg),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                IconBadge(Icons.flag_outlined, color: c.primary, size: 36),
                const SizedBox(width: Space.md),
                Expanded(child: Text('Get set up', style: context.text.titleMedium)),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: Space.sm, vertical: 2),
                  decoration: BoxDecoration(color: c.primaryContainer, borderRadius: Radii.chip),
                  child: Text('${onboarding.doneCount}/${onboarding.items.length}',
                      style: context.text.labelLarge?.copyWith(color: c.onPrimaryContainer)),
                ),
                IconButton(
                  tooltip: 'Hide checklist',
                  icon: const Icon(Icons.close, size: 20),
                  onPressed: onDismiss,
                ),
              ],
            ),
            const SizedBox(height: Space.sm),
            ClipRRect(
              borderRadius: Radii.chip,
              child: TweenAnimationBuilder<double>(
                tween: Tween<double>(begin: 0, end: onboarding.progress),
                duration: Motion.of(context, const Duration(milliseconds: 600)),
                curve: Motion.curve,
                builder: (context, v, _) => LinearProgressIndicator(
                  value: v,
                  minHeight: 8,
                  semanticsLabel: 'Setup progress',
                ),
              ),
            ),
            const SizedBox(height: Space.sm),
            for (final item in onboarding.items)
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: AnimatedSwitcher(
                  duration: Motion.of(context, Motion.medium),
                  transitionBuilder: (child, anim) => ScaleTransition(scale: anim, child: child),
                  child: IconBadge(
                    item.done ? Icons.check_rounded : Icons.radio_button_unchecked,
                    key: ValueKey<bool>(item.done),
                    color: item.done ? context.severity.safe : c.outline,
                    size: 32,
                  ),
                ),
                title: Text(
                  item.title,
                  style: item.done
                      ? context.text.bodyMedium?.copyWith(
                          color: c.onSurfaceVariant,
                          decoration: TextDecoration.lineThrough,
                          decorationColor: c.onSurfaceVariant,
                        )
                      : context.text.titleSmall,
                ),
                subtitle: item.done || item != next ? null : Text(item.hint),
              ),
            if (next != null) ...[
              const SizedBox(height: Space.sm),
              _action(next.step),
            ],
          ],
        ),
      ),
    );
  }
}

class _InviteRow extends StatelessWidget {
  const _InviteRow({required this.code, required this.onShare});
  final String? code;
  final VoidCallback onShare;

  @override
  Widget build(BuildContext context) {
    final c = code;
    if (c == null) return const SizedBox.shrink();
    return Row(
      children: [
        Expanded(
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: Space.md, vertical: Space.sm),
            decoration: BoxDecoration(
              color: context.colors.primaryContainer,
              borderRadius: Radii.field,
            ),
            child: FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: Alignment.center,
                    child: Text(
              c,
                            maxLines: 1,
              style: context.text.titleLarge?.copyWith(
                letterSpacing: 4,
                fontWeight: FontWeight.w800,
                color: context.colors.onPrimaryContainer,
              ),
            ),
                  ),
          ),
        ),
        const SizedBox(width: Space.sm),
        IconButton(
          tooltip: 'Copy invite code',
          icon: const Icon(Icons.copy),
          onPressed: () async {
            tapFeedback();
            await Clipboard.setData(ClipboardData(text: c));
            if (context.mounted) showSnack(context, 'Invite code copied.');
          },
        ),
        // Narrow screen or large text: icon-only so the code keeps its room.
        if (MediaQuery.sizeOf(context).width < 400 ||
            MediaQuery.textScalerOf(context).scale(14) > 16)
          IconButton.filled(
            tooltip: 'Share invite code',
            onPressed: onShare,
            icon: const Icon(Icons.share_outlined),
          )
        else
          FilledButton.icon(
            onPressed: onShare,
            icon: const Icon(Icons.share_outlined, size: 18),
            label: const Text('Share'),
          ),
      ],
    );
  }
}

// ── Quiet / school hours ─────────────────────────────────────────────────────

class _ScheduleBanner extends StatelessWidget {
  const _ScheduleBanner({required this.text, required this.holding});
  final String text;
  final bool holding;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Semantics(
      liveRegion: true,
      child: Container(
        padding: const EdgeInsets.all(Space.md),
        decoration: BoxDecoration(
          color: c.secondaryContainer,
          borderRadius: Radii.card,
        ),
        child: Row(
          children: [
            IconBadge(
              holding ? Icons.bedtime_outlined : Icons.school_outlined,
              color: c.onSecondaryContainer,
              background: c.onSecondaryContainer.withValues(alpha: 0.10),
              size: 36,
            ),
            const SizedBox(width: Space.md),
            Expanded(
              child: Text(text,
                  style: context.text.bodyMedium?.copyWith(color: c.onSecondaryContainer)),
            ),
          ],
        ),
      ),
    );
  }
}

// ── Today / this week ─────────────────────────────────────────────────────────

class _SummaryCard extends StatelessWidget {
  const _SummaryCard({required this.today, required this.week, this.onOpen, this.onSenders});
  final Digest? today;
  final WellbeingReport? week;
  final VoidCallback? onOpen;
  final VoidCallback? onSenders;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final t = today;
    final kids = week?.children ?? const <ChildWellbeing>[];
    return Card(
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (t != null)
            Padding(
              padding: const EdgeInsets.fromLTRB(Space.lg, Space.lg, Space.lg, Space.sm),
              child: Row(
                children: [
                  IconBadge(Icons.today_outlined, color: c.primary, size: 36),
                  const SizedBox(width: Space.md),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          t.total == 0
                              ? 'No alerts in the last 24 hours'
                              : '${t.total} alert${t.total == 1 ? '' : 's'} in the last 24 hours',
                          style: context.text.titleSmall,
                        ),
                        if (t.total > 0)
                          Text(
                            t.high > 0
                                ? '${t.high} high severity'
                                : _topCategories(t.children),
                            style: context.text.bodySmall?.copyWith(color: c.onSurfaceVariant),
                          ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          for (final k in kids)
            ListTile(
              leading: InitialAvatar(k.firstName, radius: 18),
              title: Text('${k.firstName}: ${k.alertsTotal} this week'),
              subtitle: Text('${trendLabel(k.trend, current: k.alertsTotal, previous: k.previousTotal)}'
                  '${k.previousTotal > 0 ? ' (${k.previousTotal} last week)' : ''}'),
              trailing: _TrendIcon(trend: k.trend),
              onTap: onOpen,
            ),
          if (onOpen != null || onSenders != null)
            OverflowBar(
              alignment: MainAxisAlignment.end,
              children: [
                if (onSenders != null)
                  TextButton.icon(
                    onPressed: onSenders,
                    icon: const Icon(Icons.person_search_outlined, size: 18),
                    label: const Text('Who sends them'),
                  ),
                if (onOpen != null)
                  TextButton(onPressed: onOpen, child: const Text('Full report')),
              ],
            ),
        ],
      ),
    );
  }

  static String _topCategories(List<DigestChild> children) {
    final counts = <String, int>{};
    for (final ch in children) {
      ch.byCategory.forEach((k, v) => counts[k] = (counts[k] ?? 0) + v);
    }
    if (counts.isEmpty) return 'Nothing high severity';
    final list = counts.entries.toList()..sort((a, b) => b.value.compareTo(a.value));
    return list.take(2).map((e) => '${e.value} ${categoryName(e.key).toLowerCase()}').join(', ');
  }
}

class _TrendIcon extends StatelessWidget {
  const _TrendIcon({required this.trend});
  final String trend;

  @override
  Widget build(BuildContext context) {
    final (IconData icon, Color color, String label) = switch (trend) {
      'up' => (Icons.trending_up, context.severity.medium, 'Going up'),
      'down' => (Icons.trending_down, context.brand.success, 'Going down'),
      'new' => (Icons.fiber_new_outlined, context.severity.low, 'New'),
      _ => (Icons.trending_flat, context.colors.onSurfaceVariant, 'Steady'),
    };
    return Semantics(
      label: label,
      child: ExcludeSemantics(child: IconBadge(icon, color: color, size: 32)),
    );
  }
}
