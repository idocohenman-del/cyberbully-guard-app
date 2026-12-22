import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../models/alert.dart';
import '../models/family.dart';
import '../services/api_service.dart';
import '../services/server_features.dart';
import '../theme/app_theme.dart';
import '../widgets/common.dart';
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
    final time = DateFormat('EEEE, MMM d · HH:mm').format(a.timestamp);
    final pct = (a.probBully * 100).clamp(0, 100).toStringAsFixed(0);
    final canReview = ServerFeatures.has(ServerFeatures.alertStatus);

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
      body: ListView(
        padding: const EdgeInsets.all(Space.lg),
        children: [
          // ── Who / where / when ─────────────────────────────────────────
          Card(
            child: Padding(
              padding: const EdgeInsets.all(Space.lg),
              child: Row(
                children: [
                  CircleAvatar(
                    radius: 24,
                    backgroundColor: context.brand.childContainer,
                    child: Text(
                      a.childName[0].toUpperCase(),
                      style: TextStyle(
                          color: context.brand.child, fontWeight: FontWeight.w700, fontSize: 18),
                    ),
                  ),
                  const SizedBox(width: Space.lg),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(a.childName, style: context.text.titleMedium),
                        const SizedBox(height: 2),
                        Text(
                          a.sender == null ? a.sourceApp : '${a.sourceApp} · from ${a.sender}',
                          style: context.text.bodyMedium,
                        ),
                        Text(time,
                            style: context.text.bodySmall?.copyWith(color: c.onSurfaceVariant)),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: Space.lg),

          // ── What kind and how serious ──────────────────────────────────
          Wrap(
            spacing: Space.sm,
            runSpacing: Space.sm,
            children: [
              SeverityChip(sev, repeated: a.repeated),
              for (final cat in a.categories) CategoryChip(cat),
              if (a.status != AlertStatus.open)
                Chip(
                  avatar: Icon(
                    a.status == AlertStatus.resolved ? Icons.task_alt : Icons.thumb_down_alt_outlined,
                    size: 16,
                  ),
                  label: Text(a.status.label),
                ),
            ],
          ),
          const SizedBox(height: Space.md),
          Container(
            padding: const EdgeInsets.all(Space.md),
            decoration: BoxDecoration(
              color: context.severity.of(sev).withAlpha(28),
              borderRadius: Radii.card,
              border: Border(
                left: BorderSide(color: context.severity.of(sev), width: 4),
              ),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Why ${sev.label.toLowerCase()} severity', style: context.text.labelLarge),
                const SizedBox(height: Space.xs),
                Text(sev.explanation, style: context.text.bodyMedium),
                if (a.repeated) ...[
                  const SizedBox(height: Space.xs),
                  Text(
                    'Raised one level because this sender has been flagged '
                    'several times in the last 24 hours.',
                    style: context.text.bodySmall,
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(height: Space.xl),

          if (_explain != null) ...[
            _ExplainCard(future: _explain!),
            const SizedBox(height: Space.xl),
          ],
          if (a.guardianNote != null) ...[
            Card(
              child: ListTile(
                leading: const Icon(Icons.sticky_note_2_outlined),
                title: const Text('Your note'),
                subtitle: Text(a.guardianNote!),
              ),
            ),
            const SizedBox(height: Space.lg),
          ],

          // ── The message ────────────────────────────────────────────────
          Text('Message', style: context.text.titleSmall),
          const SizedBox(height: Space.sm),
          Container(
            padding: const EdgeInsets.all(Space.lg),
            decoration: BoxDecoration(
              color: c.surfaceContainerHighest.withAlpha(120),
              borderRadius: Radii.card,
            ),
            child: SelectableText(
              a.messageText.isEmpty ? '(no text stored)' : a.messageText,
              style: context.text.bodyLarge?.copyWith(height: 1.45),
            ),
          ),
          const SizedBox(height: Space.sm),
          Row(
            children: [
              Text('Model confidence', style: context.text.labelMedium),
              const SizedBox(width: Space.md),
              Expanded(
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(4),
                  child: LinearProgressIndicator(
                    value: a.probBully.clamp(0.0, 1.0),
                    minHeight: 6,
                    backgroundColor: c.surfaceContainerHighest,
                    color: c.primary,
                    semanticsLabel: 'Model confidence',
                    semanticsValue: '$pct percent',
                  ),
                ),
              ),
              const SizedBox(width: Space.md),
              Text('$pct%', style: context.text.labelLarge),
            ],
          ),
          const SizedBox(height: Space.xs),
          Text(
            'The model can be wrong. If this isn\'t bullying, mark it so the '
            'detection can be improved.',
            style: context.text.bodySmall?.copyWith(color: c.onSurfaceVariant),
          ),
          const SizedBox(height: Space.xl),

          // ── Actions ────────────────────────────────────────────────────
          if (canReview) ...[
            if (a.status == AlertStatus.open) ...[
              FilledButton.icon(
                onPressed: _busy ? null : () => _review(AlertStatus.resolved),
                icon: const Icon(Icons.task_alt),
                label: const Text('Mark resolved'),
              ),
              const SizedBox(height: Space.md),
              OutlinedButton.icon(
                onPressed: _busy ? null : () => _review(AlertStatus.falsePositive),
                icon: const Icon(Icons.thumb_down_alt_outlined),
                label: const Text('Not bullying (false alarm)'),
              ),
            ] else
              OutlinedButton.icon(
                onPressed: _busy ? null : () => _setStatus(AlertStatus.open),
                icon: const Icon(Icons.undo),
                label: const Text('Reopen'),
              ),
            const SizedBox(height: Space.md),
          ],
          TextButton.icon(
            onPressed: _busy ? null : _delete,
            icon: Icon(Icons.delete_outline, color: c.error),
            label: Text('Delete alert and message', style: TextStyle(color: c.error)),
          ),
          const SizedBox(height: Space.xl),
          if (ServerFeatures.has(ServerFeatures.coach))
            Card(
              color: context.brand.childContainer,
              child: ListTile(
                leading: Icon(Icons.forum_outlined, color: context.brand.child),
                title: const Text('How to talk with your child about this'),
                subtitle: const Text('Ideas for their age: how to start, what to avoid, next steps'),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => Navigator.push(
                    context, MaterialPageRoute(builder: (_) => CoachScreen(alert: a))),
              ),
            )
          else
            _TalkingTips(severity: sev),
        ],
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
        leading: const Icon(Icons.forum_outlined),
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
                  const Text('•  '),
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
          return const Card(
            child: ListTile(
              leading: SizedBox.square(dimension: 20, child: CircularProgressIndicator(strokeWidth: 2)),
              title: Text('Explaining this alert...'),
            ),
          );
        }
        final c = context.colors;
        return Card(
          child: ExpansionTile(
            shape: const Border(),
            initiallyExpanded: true,
            leading: const Icon(Icons.psychology_alt_outlined),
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
          Text(fp ? 'Not bullying' : 'Mark as resolved', style: context.text.titleLarge),
          const SizedBox(height: Space.xs),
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
            onPressed: () => Navigator.pop(context, _ReviewResult(_note.text, _share)),
            child: Text(fp ? 'Mark as not bullying' : 'Mark resolved'),
          ),
        ],
      ),
    );
  }
}
