import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../models/alert.dart';
import '../../models/family.dart';
import '../../services/api_service.dart';
import '../../theme/app_theme.dart';
import '../../widgets/common.dart';

/// "How do I talk to my child about this?" Age-appropriate openers, what to
/// listen for, what to avoid and next steps, for this alert's category.
///
/// Built by the server from templates (no external AI) using only the alert's
/// category and severity. The child's age band is chosen here and stored ON
/// THIS PHONE only, per child; the server never stores it.
class CoachScreen extends StatefulWidget {
  const CoachScreen({super.key, required this.alert});
  final Alert alert;

  @override
  State<CoachScreen> createState() => _CoachScreenState();
}

class _CoachScreenState extends State<CoachScreen> {
  CoachPlan? _plan;
  String? _error;
  String? _ageBand;

  String get _prefKey => 'coach_age_band_${widget.alert.childId}';

  @override
  void initState() {
    super.initState();
    _init();
  }

  Future<void> _init() async {
    final prefs = await SharedPreferences.getInstance();
    _ageBand = prefs.getString(_prefKey);
    await _load();
  }

  Future<void> _load() async {
    setState(() => _error = null);
    try {
      final plan = await ApiService.coach(widget.alert.id, ageBand: _ageBand);
      if (mounted) setState(() => _plan = plan);
    } on ApiException catch (e) {
      if (mounted) setState(() => _error = e.message);
    }
  }

  Future<void> _setAge(String band) async {
    setState(() => _ageBand = band);
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_prefKey, band);
    await _load();
  }

  @override
  Widget build(BuildContext context) {
    final plan = _plan;
    return Scaffold(
      appBar: AppBar(title: const Text('Talking about it')),
      body: ReadableWidth(child: StateSwitcher(
        stateKey: _error != null ? 'error' : (plan == null ? 'loading' : 'plan-${plan.ageBand}'),
        child: _error != null
            ? ErrorView(message: _error!, onRetry: _load)
            : plan == null
                ? const LoadingView(message: 'Preparing some ideas')
                : _build(context, plan),
      )),
    );
  }

  Widget _build(BuildContext context, CoachPlan plan) {
    final c = context.colors;
    final name = widget.alert.childName;
    return ListView(
      padding: const EdgeInsets.all(Space.lg),
      children: [
        Text('How old is $name?', style: context.text.titleSmall),
        const SizedBox(height: Space.sm),
        // Scrolls sideways if the age bands don't fit (large text, small phone).
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: SegmentedButton<String>(
          showSelectedIcon: false,
          segments: [for (final b in plan.ageBands) ButtonSegment(value: b, label: Text(b))],
          selected: {plan.ageBand},
          onSelectionChanged: (v) {
            selectFeedback();
            _setAge(v.first);
          },
        ),
        ),
        const SizedBox(height: Space.xs),
        Text('Saved on this phone only.', style: context.text.bodySmall?.copyWith(color: c.onSurfaceVariant)),
        if (plan.urgentNote != null) ...[
          const SizedBox(height: Space.lg),
          Container(
            padding: const EdgeInsets.all(Space.md),
            decoration: BoxDecoration(
              color: context.severity.soft(Severity.high, alpha: 0.10),
              borderRadius: Radii.card,
              border: Border.all(color: context.severity.high.withValues(alpha: 0.4)),
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(Icons.priority_high_rounded, color: context.severity.high),
                const SizedBox(width: Space.sm),
                Expanded(child: Text(plan.urgentNote!, style: context.text.bodyMedium)),
              ],
            ),
          ),
        ],
        const SizedBox(height: Space.lg),
        FadeSlideIn(
          child: GradientHero(
            icon: Icons.record_voice_over_outlined,
            title: 'The tone that helps',
            subtitle: plan.tone,
            gradient: context.brand.calmGradient,
          ),
        ),
        FadeSlideIn(
          index: 1,
          child: _Section(
              icon: Icons.chat_bubble_outline,
              title: 'Ways to start',
              items: plan.openers,
              quote: true),
        ),
        FadeSlideIn(
          index: 2,
          child: _Section(
              icon: Icons.self_improvement, title: 'Before you start', items: plan.beforeYouStart),
        ),
        FadeSlideIn(
          index: 3,
          child: _Section(icon: Icons.hearing, title: 'Listen for', items: plan.listenFor),
        ),
        FadeSlideIn(
          index: 4,
          child: _Section(
              icon: Icons.do_not_disturb_on_outlined,
              title: 'Try to avoid',
              items: plan.avoid,
              color: context.severity.medium),
        ),
        FadeSlideIn(
          index: 5,
          child: _Section(
              icon: Icons.checklist,
              title: 'Next steps together',
              items: plan.nextSteps,
              color: context.brand.child),
        ),
        FadeSlideIn(
          index: 6,
          child: _Section(
              icon: Icons.schedule,
              title: 'If they don\'t want to talk yet',
              items: plan.ifNotReady),
        ),
        if (plan.resources.isNotEmpty) ...[
          const SectionHeader('IF YOU NEED SUPPORT', inset: false),
          Card(
            child: Column(
              children: [
                for (final r in plan.resources)
                  // Custom row: the contact can be long and must never push
                  // the name out (large text).
                  Padding(
                    padding: const EdgeInsets.fromLTRB(Space.lg, Space.md, Space.lg, Space.md),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        IconBadge(Icons.support_agent, color: context.brand.child),
                        const SizedBox(width: Space.lg),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(r.name, style: context.text.titleSmall),
                              Text(r.when,
                                  style: context.text.bodySmall
                                      ?.copyWith(color: context.colors.onSurfaceVariant)),
                              const SizedBox(height: Space.xxs),
                              SelectableText(r.contact,
                                  style: context.text.titleMedium
                                      ?.copyWith(color: context.colors.primary)),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
              ],
            ),
          ),
        ],
        const SizedBox(height: Space.lg),
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(Icons.lock_outline, size: 16, color: c.onSurfaceVariant),
            const SizedBox(width: Space.sm),
            Expanded(
              child: Text(plan.privacy, style: context.text.bodySmall?.copyWith(color: c.onSurfaceVariant)),
            ),
          ],
        ),
      ],
    );
  }
}

class _Section extends StatelessWidget {
  const _Section({
    required this.icon,
    required this.title,
    required this.items,
    this.quote = false,
    this.color,
  });
  final IconData icon;
  final String title;
  final List<String> items;
  final bool quote;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    if (items.isEmpty) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(top: Space.lg),
      child: Card(
        child: Padding(
          padding: const EdgeInsets.all(Space.lg),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  IconBadge(icon, color: color ?? context.colors.primary, size: 36),
                  const SizedBox(width: Space.md),
                  Expanded(child: Text(title, style: context.text.titleMedium)),
                ],
              ),
              const SizedBox(height: Space.sm),
              for (final t in items)
                Padding(
                  padding: const EdgeInsets.only(top: Space.sm),
                  child: quote
                      ? Container(
                          width: double.infinity,
                          padding: const EdgeInsets.symmetric(
                              horizontal: Space.md, vertical: Space.sm + 2),
                          decoration: BoxDecoration(
                            color: context.colors.primaryContainer
                                .withValues(alpha: context.isDark ? 0.5 : 0.6),
                            borderRadius: const BorderRadiusDirectional.only(
                              topStart: Radius.circular(Radii.md),
                              topEnd: Radius.circular(Radii.md),
                              bottomEnd: Radius.circular(Radii.md),
                              bottomStart: Radius.circular(4),
                            ).resolve(Directionality.of(context)),
                          ),
                          child: Text('"$t"',
                              style: context.text.bodyLarge?.copyWith(
                                  fontStyle: FontStyle.italic,
                                  color: context.colors.onPrimaryContainer)),
                        )
                      : Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Padding(
                              padding: const EdgeInsets.only(top: 7, right: Space.sm + 2),
                              child: Container(
                                width: 6,
                                height: 6,
                                decoration: BoxDecoration(
                                  color: color ?? context.colors.primary,
                                  shape: BoxShape.circle,
                                ),
                              ),
                            ),
                            Expanded(child: Text(t)),
                          ],
                        ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
