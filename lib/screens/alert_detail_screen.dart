import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../models/alert.dart';
import '../models/family.dart';
import '../services/api_service.dart';
import '../services/server_features.dart';
import '../theme/app_theme.dart';
import '../widgets/common.dart';
import 'guardian/alert_tile.dart';
import 'guardian/alerts_controller.dart';
import 'guardian/coach_screen.dart';
import 'guardian/test_alert_detail.dart';

class AlertDetailScreen extends StatefulWidget {
  const AlertDetailScreen({super.key, required this.alert, required this.controller});

  final Alert alert;
  final AlertsController controller;

  @override
  State<AlertDetailScreen> createState() => _AlertDetailScreenState();
}

class _AlertDetailScreenState extends State<AlertDetailScreen> {
  bool _busy = false;
  Future<AlertExplanation>? _explain;

  Alert get a => widget.alert;

  @override
  void initState() {
    super.initState();
    // Opening an alert counts as reading it.
    widget.controller.markRead(a).catchError((_) {});
    if (!a.isTest && ServerFeatures.has(ServerFeatures.explain)) {
      _explain = ApiService.explainAlert(a.id);
    }
  }

  /// Resolved / not bullying: ask for an optional note and, explicitly, whether
  /// this one message may be used to improve detection (default: no).
  Future<void> _review(AlertStatus status) async {
    final result = await showModalBottomSheet<_ReviewResult>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (_) => _ReviewSheet(status: status, note: a.guardianNote),
    );
    if (result == null) return;
    await _setStatus(status, note: result.note, shareText: result.share);
  }

  Future<void> _setStatus(AlertStatus status, {String? note, bool shareText = false}) async {
    setState(() => _busy = true);
    try {
      await widget.controller.setStatus(a, status, note: note, shareText: shareText);
      if (!mounted) return;
      showSnack(
        context,
        status == AlertStatus.open ? 'Alert reopened' : 'Marked as ${status.label.toLowerCase()}',
        action: status == AlertStatus.open
            ? null
            : SnackBarAction(label: 'Undo', onPressed: () => _setStatus(AlertStatus.open)),
      );
    } on ApiException catch (e) {
      if (mounted) showSnack(context, e.message);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _delete() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        icon: const Icon(Icons.delete_outline),
        title: const Text('Delete this alert?'),
        content: const Text(
            'The alert and the stored message are permanently deleted from the server. '
            'This cannot be undone.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: Theme.of(ctx).colorScheme.error,
              foregroundColor: Theme.of(ctx).colorScheme.onError,
            ),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    setState(() => _busy = true);
    try {
      await widget.controller.delete(a);
      if (!mounted) return;
      Navigator.pop(context);
      showSnack(context, 'Alert deleted');
    } on ApiException catch (e) {
      if (mounted) {
        setState(() => _busy = false);
        showSnack(context, e.message);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    if (a.isTest) return TestAlertDetail(alert: a, controller: widget.controller);
    return ListenableBuilder(
      listenable: widget.controller,
      builder: (context, _) => _build(context),
    );
  }

  Widget _build(BuildContext context) {
    final c = context.colors;
    final sev = a.severity;
    final sevColor = context.severity.of(sev);
    final time = DateFormat('EEEE, MMM d · HH:mm').format(a.timestamp);
    final pct = (a.probBully * 100).clamp(0, 100).toStringAsFixed(0);
    final canReview = ServerFeatures.has(ServerFeatures.alertStatus);
    var i = 0; // entrance stagger order

    return Scaffold(
      appBar: AppBar(
        title: const Text('Alert'),
        actions: [
          IconButton(
            tooltip: 'Delete alert',
            icon: const Icon(Icons.delete_outline),
            onPressed: _busy ? null : _delete,
          ),
        ],
      ),
      // Review actions stay in reach at the bottom while the alert scrolls.
      bottomNavigationBar: canReview ? _actionBar(context) : null,
      body: ReadableWidth(child: ListView(
        padding: const EdgeInsets.fromLTRB(Space.lg, Space.sm, Space.lg, Space.xxxl),
        children: [
          // ── Who / where / when ─────────────────────────────────────────
          Card(
            child: Padding(
              padding: const EdgeInsets.all(Space.lg),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Hero(
                        tag: alertHeroTag(a),
                        child: AlertBadge(alert: a, size: 56, muted: a.status != AlertStatus.open),
                      ),
                      const SizedBox(width: Space.lg),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              categoryName(a.primaryCategory),
                              style: context.text.titleLarge,
                            ),
                            const SizedBox(height: Space.xxs),
                            Text(time,
                                style: context.text.bodySmall?.copyWith(color: c.onSurfaceVariant)),
                          ],
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: Space.lg),
                  Container(
                    padding: const EdgeInsets.all(Space.md),
                    decoration: BoxDecoration(
                      color: c.surfaceContainer,
                      borderRadius: Radii.field,
                    ),
                    child: Row(
                      children: [
                        InitialAvatar(a.childName, radius: 18),
                        const SizedBox(width: Space.md),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(a.childName, style: context.text.titleSmall),
                              Text(
                                a.sender == null
                                    ? a.sourceApp
                                    : '${a.sourceApp} · from ${a.sender}',
                                style: context.text.bodySmall
                                    ?.copyWith(color: c.onSurfaceVariant),
                              ),
                            ],
                          ),
                        ),
                        Icon(Icons.chat_bubble_outline_rounded, size: 18, color: c.onSurfaceVariant),
                      ],
                    ),
                  ),
                  const SizedBox(height: Space.md),
                  // ── What kind and how serious ──────────────────────────
                  Wrap(
                    spacing: Space.sm,
                    runSpacing: Space.sm,
                    children: [
                      SeverityChip(sev, repeated: a.repeated),
                      for (final cat in a.categories) CategoryChip(cat),
                      if (a.status != AlertStatus.open)
                        Chip(
                          visualDensity: VisualDensity.compact,
                          avatar: Icon(
                            a.status == AlertStatus.resolved
                                ? Icons.task_alt
                                : Icons.thumb_down_alt_outlined,
                            size: 16,
                          ),
                          label: Text(a.status.label),
                        ),
                    ],
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: Space.md),
          FadeSlideIn(
            index: i++,
            child: Container(
              padding: const EdgeInsets.all(Space.lg),
              decoration: BoxDecoration(
                color: context.severity.soft(sev, alpha: context.isDark ? 0.16 : 0.10),
                borderRadius: Radii.card,
                border: Border.all(color: sevColor.withValues(alpha: 0.35)),
              ),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Icon(sev.icon, color: sevColor, size: 22),
                  const SizedBox(width: Space.md),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('Why ${sev.label.toLowerCase()} severity',
                            style: context.text.titleSmall),
                        const SizedBox(height: Space.xs),
                        Text(sev.explanation, style: context.text.bodyMedium),
                        if (a.repeated) ...[
                          const SizedBox(height: Space.sm),
                          Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Icon(Icons.repeat_rounded, size: 16, color: c.onSurfaceVariant),
                              const SizedBox(width: Space.xs),
                              Expanded(
                                child: Text(
                                  'Raised one level because this sender has been flagged '
                                  'several times in the last 24 hours.',
                                  style: context.text.bodySmall,
                                ),
                              ),
                            ],
                          ),
                        ],
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: Space.xl),

          // ── The message ────────────────────────────────────────────────
          FadeSlideIn(
            index: i++,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Padding(
                  padding: const EdgeInsets.only(left: Space.xs, bottom: Space.sm),
                  child: Text(
                    a.sender == null ? 'Message' : 'Message from ${a.sender}',
                    style: context.text.titleSmall,
                  ),
                ),
                // Shown as an incoming chat bubble, like in the app it came from.
                Align(
                  alignment: AlignmentDirectional.centerStart,
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(minWidth: 120),
                    child: Container(
                      padding: const EdgeInsets.fromLTRB(Space.lg, Space.md, Space.lg, Space.md),
                      decoration: BoxDecoration(
                        color: c.surfaceContainerHigh,
                        borderRadius: const BorderRadiusDirectional.only(
                          topStart: Radius.circular(6),
                          topEnd: Radius.circular(Radii.lg),
                          bottomStart: Radius.circular(Radii.lg),
                          bottomEnd: Radius.circular(Radii.lg),
                        ).resolve(Directionality.of(context)),
                      ),
                      child: SelectableText(
                        a.messageText.isEmpty ? '(no text stored)' : a.messageText,
                        style: context.text.bodyLarge?.copyWith(height: 1.45),
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: Space.lg),
                Row(
                  children: [
                    Icon(Icons.speed_rounded, size: 18, color: c.onSurfaceVariant),
                    const SizedBox(width: Space.xs),
                    Text('Model confidence', style: context.text.labelMedium),
                    const SizedBox(width: Space.md),
                    Expanded(
                      child: ClipRRect(
                        borderRadius: Radii.chip,
                        child: TweenAnimationBuilder<double>(
                          tween: Tween<double>(begin: 0, end: a.probBully.clamp(0.0, 1.0)),
                          duration: Motion.of(context, const Duration(milliseconds: 700)),
                          curve: Motion.curve,
                          builder: (context, v, _) => LinearProgressIndicator(
                            value: v,
                            minHeight: 8,
                            backgroundColor: c.surfaceContainerHighest,
                            color: sevColor,
                            semanticsLabel: 'Model confidence',
                            semanticsValue: '$pct percent',
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: Space.md),
                    Text('$pct%', style: context.text.labelLarge?.copyWith(fontWeight: FontWeight.w800)),
                  ],
                ),
                const SizedBox(height: Space.xs),
                Text(
                  'The model can be wrong. If this isn\'t bullying, mark it so the '
                  'detection can be improved.',
                  style: context.text.bodySmall?.copyWith(color: c.onSurfaceVariant),
                ),
              ],
            ),
          ),
          const SizedBox(height: Space.xl),

          if (_explain != null) ...[
            FadeSlideIn(index: i++, child: _ExplainCard(future: _explain!)),
            const SizedBox(height: Space.lg),
          ],
          if (a.guardianNote != null) ...[
            Card(
              child: ListTile(
                leading: IconBadge(Icons.sticky_note_2_outlined, color: context.brand.accent),
                title: const Text('Your note'),
                subtitle: Text(a.guardianNote!),
              ),
            ),
            const SizedBox(height: Space.lg),
          ],

          // ── Actions ────────────────────────────────────────────────────
          TextButton.icon(
            onPressed: _busy ? null : _delete,
            icon: Icon(Icons.delete_outline, color: c.error),
            label: Text('Delete alert and message', style: TextStyle(color: c.error)),
          ),
          const SizedBox(height: Space.xl),
          if (ServerFeatures.has(ServerFeatures.coach))
            GradientHero(
              icon: Icons.forum_outlined,
              title: 'How to talk with your child about this',
              subtitle: 'Ideas for their age: how to start, what to avoid, next steps',
              gradient: context.brand.calmGradient,
              trailing: const Icon(Icons.chevron_right_rounded, color: Colors.white),
              semanticLabel: 'Open conversation coach',
              onTap: () => Navigator.push(
                  context, MaterialPageRoute(builder: (_) => CoachScreen(alert: a))),
            )
          else
            _TalkingTips(severity: sev),
        ],
      )),
    );
  }

  Widget _actionBar(BuildContext context) {
    final c = context.colors;
    final open = a.status == AlertStatus.open;
    return Semantics(
      container: true,
      label: open ? 'Review this alert' : 'Alert reviewed: ${a.status.label}',
      child: DecoratedBox(
      decoration: BoxDecoration(
        color: context.isDark ? c.surfaceContainerLow : c.surfaceContainerLowest,
        border: Border(top: BorderSide(color: context.brand.hairline)),
      ),
      child: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(Space.lg, Space.md, Space.lg, Space.md),
          child: AnimatedSwitcher(
            duration: Motion.of(context, Motion.medium),
            transitionBuilder: (child, anim) => FadeTransition(
              opacity: anim,
              child: SizeTransition(sizeFactor: anim, axisAlignment: -1, child: child),
            ),
            child: open
                ? Row(
                    key: const ValueKey('open'),
                    children: [
                      Expanded(
                        child: OutlinedButton.icon(
                          onPressed: _busy
                              ? null
                              : () {
                                  tapFeedback();
                                  _review(AlertStatus.falsePositive);
                                },
                          icon: const Icon(Icons.thumb_down_alt_outlined),
                          label: const Text('Not bullying'),
                        ),
                      ),
                      const SizedBox(width: Space.md),
                      Expanded(
                        child: FilledButton.icon(
                          onPressed: _busy
                              ? null
                              : () {
                                  tapFeedback();
                                  _review(AlertStatus.resolved);
                                },
                          icon: const Icon(Icons.task_alt),
                          label: const Text('Mark resolved'),
                        ),
                      ),
                    ],
                  )
                : Row(
                    key: ValueKey<AlertStatus>(a.status),
                    children: [
                      Icon(
                        a.status == AlertStatus.resolved
                            ? Icons.task_alt
                            : Icons.thumb_down_alt_outlined,
                        color: a.status == AlertStatus.resolved
                            ? context.brand.success
                            : c.onSurfaceVariant,
                      ),
                      const SizedBox(width: Space.sm),
                      Expanded(
                        child: Text(a.status.label,
                            style: context.text.titleSmall, overflow: TextOverflow.ellipsis),
                      ),
                      OutlinedButton.icon(
                        onPressed: _busy
                            ? null
                            : () {
                                tapFeedback();
                                _setStatus(AlertStatus.open);
                              },
                        icon: const Icon(Icons.undo),
                        label: const Text('Reopen'),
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

class _TalkingTips extends StatelessWidget {
  const _TalkingTips({required this.severity});
  final Severity severity;

  @override
  Widget build(BuildContext context) {
    final tips = <String>[
      'Start calm and curious: "I saw something that worried me. Want to talk?"',
      'Make it clear they are not in trouble.',
      if (severity == Severity.high)
        'For threats or self-harm pressure, save evidence and consider the school '
            'or professional help.',
      'Agree together on next steps: block, report, or tell a teacher.',
    ];
    return Card(
      child: ExpansionTile(
        shape: const Border(),
        leading: IconBadge(Icons.forum_outlined, color: context.brand.child),
        title: const Text('Talking with your child'),
        childrenPadding: const EdgeInsets.fromLTRB(Space.lg, 0, Space.lg, Space.lg),
        expandedCrossAxisAlignment: CrossAxisAlignment.start,
        children: [
          for (final t in tips)
            Padding(
              padding: const EdgeInsets.only(bottom: Space.sm),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Padding(
                    padding: const EdgeInsets.only(top: 3, right: Space.sm),
                    child: Icon(Icons.check_circle_outline_rounded,
                        size: 16, color: context.brand.child),
                  ),
                  Expanded(child: Text(t)),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

/// "Why this alert?" from the server: which category, how confident, why this
/// severity, and suggestions. Never contains the message text.
class _ExplainCard extends StatelessWidget {
  const _ExplainCard({required this.future});
  final Future<AlertExplanation> future;

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<AlertExplanation>(
      future: future,
      builder: (context, snap) {
        if (snap.hasError) return const SizedBox.shrink(); // the static box above still explains
        final e = snap.data;
        if (e == null) {
          return Card(
            child: Semantics(
              label: 'Explaining this alert...',
              child: const Padding(
                padding: EdgeInsets.all(Space.lg),
                child: Shimmer(
                  child: Row(
                    children: [
                      SkeletonBox(height: 40, circle: true),
                      SizedBox(width: Space.md),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            SkeletonBox(width: 140, height: 14),
                            SizedBox(height: Space.sm),
                            SkeletonBox(height: 12),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          );
        }
        final c = context.colors;
        return Card(
          child: ExpansionTile(
            shape: const Border(),
            initiallyExpanded: true,
            leading: IconBadge(Icons.psychology_alt_outlined, color: c.primary),
            title: const Text('Why this alert?'),
            subtitle: Text(e.headline),
            childrenPadding: const EdgeInsets.fromLTRB(Space.lg, 0, Space.lg, Space.lg),
            expandedCrossAxisAlignment: CrossAxisAlignment.start,
            children: [
              for (final cat in e.categories)
                Padding(
                  padding: const EdgeInsets.only(bottom: Space.sm),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('${categoryName(cat.category)} · ${cat.confidence}',
                          style: context.text.labelLarge),
                      Text(cat.description, style: context.text.bodySmall),
                    ],
                  ),
                ),
              if (e.reasons.isNotEmpty) ...[
                const SizedBox(height: Space.xs),
                Text(e.severityLabel, style: context.text.labelLarge),
                for (final r in e.reasons) Text('• $r', style: context.text.bodySmall),
              ],
              if (e.suggestions.isNotEmpty) ...[
                const SizedBox(height: Space.md),
                Text('What you can do', style: context.text.labelLarge),
                for (final s in e.suggestions)
                  Padding(
                    padding: const EdgeInsets.only(top: Space.xs),
                    child: Text('• $s', style: context.text.bodyMedium),
                  ),
              ],
              if (e.caveat.isNotEmpty) ...[
                const SizedBox(height: Space.md),
                Text(e.caveat, style: context.text.bodySmall?.copyWith(color: c.onSurfaceVariant)),
              ],
            ],
          ),
        );
      },
    );
  }
}

class _ReviewResult {
  const _ReviewResult(this.note, this.share);
  final String note;
  final bool share;
}

class _ReviewSheet extends StatefulWidget {
  const _ReviewSheet({required this.status, this.note});
  final AlertStatus status;
  final String? note;

  @override
  State<_ReviewSheet> createState() => _ReviewSheetState();
}

class _ReviewSheetState extends State<_ReviewSheet> {
  late final _note = TextEditingController(text: widget.note ?? '');
  bool _share = false; // explicit opt-in, never pre-ticked

  @override
  void dispose() {
    _note.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final fp = widget.status == AlertStatus.falsePositive;
    return Padding(
      padding: EdgeInsets.fromLTRB(Space.xl, 0, Space.xl, MediaQuery.viewInsetsOf(context).bottom + Space.xl),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              IconBadge(
                fp ? Icons.thumb_down_alt_outlined : Icons.task_alt,
                color: fp ? context.colors.onSurfaceVariant : context.brand.success,
              ),
              const SizedBox(width: Space.md),
              Expanded(
                child: Text(fp ? 'Not bullying' : 'Mark as resolved',
                    style: context.text.titleLarge),
              ),
            ],
          ),
          const SizedBox(height: Space.md),
          Text(fp
              ? 'Thanks: false alarms help us see where the detection goes wrong.'
              : 'Good to hear it was handled.'),
          const SizedBox(height: Space.lg),
          TextField(
            controller: _note,
            maxLength: 200,
            minLines: 1,
            maxLines: 3,
            decoration: const InputDecoration(
              labelText: 'Note (optional)',
              hintText: 'e.g. "Talked with the teacher"',
              helperText: 'Visible to the guardians of this family only',
            ),
          ),
          CheckboxListTile(
            value: _share,
            onChanged: (v) => setState(() => _share = v ?? false),
            contentPadding: EdgeInsets.zero,
            controlAffinity: ListTileControlAffinity.leading,
            title: const Text('Share this message to improve detection'),
            subtitle: const Text('Optional. Without this only the category and score are kept, never the text. '
                'Deleting the alert deletes the shared copy too.'),
          ),
          const SizedBox(height: Space.sm),
          FilledButton(
            onPressed: () {
              tapFeedback();
              Navigator.pop(context, _ReviewResult(_note.text, _share));
            },
            child: Text(fp ? 'Mark as not bullying' : 'Mark resolved'),
          ),
        ],
      ),
    );
  }
}
