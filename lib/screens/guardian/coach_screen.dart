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
      body: _error != null
          ? ErrorView(message: _error!, onRetry: _load)
          : plan == null
              ? const LoadingView(message: 'Preparing some ideas')
              : _build(context, plan),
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
        SegmentedButton<String>(
          segments: [for (final b in plan.ageBands) ButtonSegment(value: b, label: Text(b))],
          selected: {plan.ageBand},
          onSelectionChanged: (v) => _setAge(v.first),
        ),
        const SizedBox(height: Space.xs),
        Text('Saved on this phone only.', style: context.text.bodySmall?.copyWith(color: c.onSurfaceVariant)),
        if (plan.urgentNote != null) ...[
          const SizedBox(height: Space.lg),
          Container(
            padding: const EdgeInsets.all(Space.md),
            decoration: BoxDecoration(
              color: context.severity.high.withAlpha(28),
              borderRadius: Radii.card,
              border: Border(left: BorderSide(color: context.severity.high, width: 4)),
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
        Card(
          color: context.brand.childContainer,
          child: Padding(
            padding: const EdgeInsets.all(Space.lg),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(Icons.record_voice_over_outlined, color: context.brand.child),
                const SizedBox(width: Space.md),
                Expanded(child: Text(plan.tone)),
              ],
            ),
          ),
        ),
        _Section(icon: Icons.chat_bubble_outline, title: 'Ways to start', items: plan.openers, quote: true),
        _Section(icon: Icons.self_improvement, title: 'Before you start', items: plan.beforeYouStart),
        _Section(icon: Icons.hearing, title: 'Listen for', items: plan.listenFor),
        _Section(icon: Icons.do_not_disturb_on_outlined, title: 'Try to avoid', items: plan.avoid),
        _Section(icon: Icons.checklist, title: 'Next steps together', items: plan.nextSteps),
        _Section(icon: Icons.schedule, title: 'If they don\'t want to talk yet', items: plan.ifNotReady),
        if (plan.resources.isNotEmpty) ...[
          const SectionHeader('IF YOU NEED SUPPORT'),
          Card(
            child: Column(
              children: [
                for (final r in plan.resources)
                  ListTile(
                    leading: const Icon(Icons.support_agent),
                    title: Text(r.name),
                    subtitle: Text(r.when),
                    trailing: SelectableText(r.contact, style: context.text.titleMedium),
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
  const _Section({required this.icon, required this.title, required this.items, this.quote = false});
  final IconData icon;
  final String title;
  final List<String> items;
  final bool quote;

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
                  Icon(icon, size: 20, color: context.colors.primary),
                  const SizedBox(width: Space.sm),
                  Text(title, style: context.text.titleMedium),
                ],
              ),
              const SizedBox(height: Space.sm),
              for (final t in items)
                Padding(
                  padding: const EdgeInsets.only(top: Space.sm),
                  child: quote
                      ? Text('"$t"', style: context.text.bodyLarge?.copyWith(fontStyle: FontStyle.italic))
                      : Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [const Text('•  '), Expanded(child: Text(t))],
                        ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
