import 'dart:async';

import 'package:flutter/material.dart';

import '../../services/schedule_status.dart';
import '../../theme/app_theme.dart';
import '../../widgets/common.dart';

/// Top of Family settings: what quiet / school hours mean right now and when
/// that changes next ("Quiet hours start at 22:00"). Follows the unsaved
/// draft, so the guardian sees the effect while editing.
class ScheduleStatusTile extends StatefulWidget {
  const ScheduleStatusTile({
    super.key,
    required this.quietHours,
    required this.schoolHours,
    this.pushMode = 'instant',
  });

  final Map<String, dynamic> quietHours;
  final Map<String, dynamic> schoolHours;
  final String pushMode;

  @override
  State<ScheduleStatusTile> createState() => _ScheduleStatusTileState();
}

class _ScheduleStatusTileState extends State<ScheduleStatusTile> {
  Timer? _tick;

  @override
  void initState() {
    super.initState();
    _tick = Timer.periodic(const Duration(minutes: 1), (_) {
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    _tick?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final now = DateTime.now();
    final status = ScheduleStatus.compute(
      quietHours: widget.quietHours,
      schoolHours: widget.schoolHours,
      pushMode: widget.pushMode,
      now: now,
    );
    final next = nextScheduleChange(
        quietHours: widget.quietHours, schoolHours: widget.schoolHours, now: now);
    if (!status.quietConfigured && !status.schoolConfigured && !status.urgentOnly) {
      return const SizedBox.shrink();
    }
    final c = context.colors;
    final nowText = status.headline ??
        (status.quietConfigured || status.schoolConfigured
            ? 'Right now alerts notify you as usual.'
            : null);
    return Padding(
      padding: const EdgeInsets.fromLTRB(Space.lg, Space.lg, Space.lg, 0),
      child: Container(
        padding: const EdgeInsets.all(Space.md),
        decoration: BoxDecoration(color: c.secondaryContainer, borderRadius: Radii.card),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            IconBadge(
              status.holding ? Icons.bedtime_outlined : Icons.schedule,
              color: c.onSecondaryContainer,
              background: c.onSecondaryContainer.withValues(alpha: 0.10),
              size: 36,
            ),
            const SizedBox(width: Space.md),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (nowText != null)
                    AnimatedSwitcher(
                      duration: Motion.of(context, Motion.medium),
                      child: Text(nowText,
                          key: ValueKey<String>(nowText),
                          style: context.text.titleSmall?.copyWith(color: c.onSecondaryContainer)),
                    ),
                  if (next != null) ...[
                    const SizedBox(height: Space.xs),
                    Text('Next: ${next.label(now)}.',
                        style: context.text.labelLarge?.copyWith(color: c.onSecondaryContainer)),
                  ],
                  const SizedBox(height: Space.xs),
                  Text(
                    'High-severity alerts always notify you at once. Uses this phone\'s clock.',
                    style: context.text.bodySmall?.copyWith(color: c.onSecondaryContainer),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
