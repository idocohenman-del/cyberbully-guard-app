import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../models/alert.dart';
import '../services/api_service.dart';
import '../services/server_features.dart';
import '../theme/app_theme.dart';
import '../widgets/common.dart';
import 'guardian/alerts_controller.dart';

class AlertDetailScreen extends StatefulWidget {
  const AlertDetailScreen({super.key, required this.alert, required this.controller});

  final Alert alert;
  final AlertsController controller;

  @override
  State<AlertDetailScreen> createState() => _AlertDetailScreenState();
}

class _AlertDetailScreenState extends State<AlertDetailScreen> {
  bool _busy = false;

  Alert get a => widget.alert;

  @override
  void initState() {
    super.initState();
    // Opening an alert counts as reading it.
    widget.controller.markRead(a).catchError((_) {});
  }

  Future<void> _setStatus(AlertStatus status) async {
    setState(() => _busy = true);
    try {
      await widget.controller.setStatus(a, status);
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
                onPressed: _busy ? null : () => _setStatus(AlertStatus.resolved),
                icon: const Icon(Icons.task_alt),
                label: const Text('Mark resolved'),
              ),
              const SizedBox(height: Space.md),
              OutlinedButton.icon(
                onPressed: _busy ? null : () => _setStatus(AlertStatus.falsePositive),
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
