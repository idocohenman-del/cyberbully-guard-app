import 'dart:async';

import 'package:flutter/material.dart';

import '../../models/family.dart';
import '../../services/api_service.dart';
import '../../services/guardian_reminders.dart';
import '../../services/protection_history.dart';
import '../../services/server_features.dart';
import '../../services/session.dart';
import '../../theme/app_theme.dart';
import '../../widgets/common.dart';
import 'alerts_controller.dart';
import 'dashboard_tab.dart' show ChildSummary;
import 'protection_timeline_screen.dart';

/// "Follow up": unanswered check-ins, help requests not yet seen, and phones
/// whose protection is off, newest and most important first. Hidden when
/// there is nothing to follow up.
class GuardianRemindersCard extends StatefulWidget {
  const GuardianRemindersCard({
    super.key,
    required this.controller,
    required this.linked,
    this.onOpenCheckins,
  });

  /// Only used to reload after the dashboard refreshes.
  final AlertsController controller;
  final List<ChildSummary> linked;
  final VoidCallback? onOpenCheckins;

  @override
  State<GuardianRemindersCard> createState() => _GuardianRemindersCardState();
}

class _GuardianRemindersCardState extends State<GuardianRemindersCard> {
  static String? _user; // the static copy belongs to this account only
  static List<CheckIn> _checkins = const [];
  static DateTime _loadedAt = DateTime.fromMillisecondsSinceEpoch(0);
  List<ProtectionEvent> _history = const [];
  bool _wasLoading = false;

  @override
  void initState() {
    super.initState();
    if (_user != Session.userId) {
      _user = Session.userId;
      _checkins = const [];
      _loadedAt = DateTime.fromMillisecondsSinceEpoch(0);
    }
    _wasLoading = widget.controller.loading;
    widget.controller.addListener(_onAlerts);
    _load(force: false);
  }

  @override
  void dispose() {
    widget.controller.removeListener(_onAlerts);
    super.dispose();
  }

  void _onAlerts() {
    final finished = _wasLoading && !widget.controller.loading;
    _wasLoading = widget.controller.loading;
    if (finished) _load(force: false);
  }

  Future<void> _load({required bool force}) async {
    final h = await ProtectionHistory.load();
    if (mounted) setState(() => _history = h);
    if (!ServerFeatures.has(ServerFeatures.checkins)) return;
    if (!force && DateTime.now().difference(_loadedAt) < const Duration(minutes: 1)) return;
    _loadedAt = DateTime.now();
    try {
      final list = await ApiService.listCheckins(days: 7);
      _checkins = list;
      scheduleMicrotask(() {
        if (mounted) setState(() {});
      });
    } on ApiException {
      // offline: keep the last list
    }
  }

  List<Reminder> get _reminders {
    final now = DateTime.now();
    final since = <String, Duration?>{
      for (final c in widget.linked) c.id: ProtectionHistory.since(_history, c.id, now),
    };
    return GuardianReminders.sorted([
      ...GuardianReminders.fromCheckins(_checkins, now),
      ...GuardianReminders.fromProtection(
          [for (final c in widget.linked) (c.id, _first(c.name), c.protection)], since),
    ]);
  }

  static String _first(String name) => name.trim().isEmpty ? 'Your child' : name.trim().split(' ').first;

  void _open(Reminder r) {
    if (r.kind == ReminderKind.protectionOff || r.kind == ReminderKind.listenerPaused) {
      Navigator.push(
          context,
          MaterialPageRoute(
              builder: (_) =>
                  ProtectionTimelineScreen(childId: r.childId, childName: r.childName)));
    } else {
      widget.onOpenCheckins?.call();
    }
  }

  @override
  Widget build(BuildContext context) {
    final list = _reminders;
    if (list.isEmpty) return const SizedBox.shrink();
    final c = context.colors;
    return Padding(
      padding: const EdgeInsets.fromLTRB(Space.lg, Space.lg, Space.lg, 0),
      child: Card(
        clipBehavior: Clip.antiAlias,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(Space.lg, Space.lg, Space.lg, Space.xs),
              child: Row(
                children: [
                  Expanded(child: Text('Follow up', style: context.text.titleMedium)),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: Space.sm, vertical: 2),
                    decoration: BoxDecoration(
                      color: context.brand.accentContainer,
                      borderRadius: Radii.chip,
                    ),
                    child: Text('${list.length}',
                        style: context.text.labelLarge?.copyWith(
                            color: context.readable(context.brand.accent),
                            fontWeight: FontWeight.w800)),
                  ),
                ],
              ),
            ),
            for (final r in list.take(3))
              ListTile(
                leading: IconBadge(
                  switch (r.kind) {
                    ReminderKind.helpRequest => Icons.volunteer_activism_outlined,
                    ReminderKind.needsReply => Icons.forum_outlined,
                    ReminderKind.unanswered => Icons.hourglass_bottom,
                    ReminderKind.protectionOff => Icons.shield_outlined,
                    ReminderKind.listenerPaused => Icons.pause_circle_outline,
                  },
                  color: r.kind == ReminderKind.helpRequest
                      ? context.severity.high
                      : r.kind == ReminderKind.protectionOff
                          ? context.severity.medium
                          : c.primary,
                ),
                title: Text(r.title),
                subtitle: Text(r.body),
                trailing: Icon(Icons.chevron_right_rounded, color: c.onSurfaceVariant),
                onTap: () {
                  tapFeedback();
                  _open(r);
                },
              ),
            if (list.length > 3)
              Padding(
                padding: const EdgeInsets.fromLTRB(Space.lg, 0, Space.lg, Space.md),
                child: Text('+${list.length - 3} more',
                    style: context.text.bodySmall?.copyWith(color: c.onSurfaceVariant)),
              ),
          ],
        ),
      ),
    );
  }
}
