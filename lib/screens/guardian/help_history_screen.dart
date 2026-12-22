import 'dart:async';

import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../services/api_service.dart';
import '../../services/help_history.dart';
import '../../theme/app_theme.dart';
import '../../widgets/common.dart';

/// Every time a child asked for help in the last 90 days (GET /checkins),
/// newest first, with their optional note and "Mark as seen" (the child's
/// app then shows that you saw it).
class HelpHistoryScreen extends StatefulWidget {
  const HelpHistoryScreen({super.key});

  @override
  State<HelpHistoryScreen> createState() => _HelpHistoryScreenState();
}

class _HelpHistoryScreenState extends State<HelpHistoryScreen> {
  HelpHistory? _all;
  bool _truncated = false;
  String? _error;
  String? _childId;
  final _busy = <String>{};

  /// "Mark as seen" waits a few seconds before telling the server, so Undo
  /// works (the server has no "unsee"). Leaving the screen sends them at once.
  static const _undoWindow = Duration(seconds: 4);
  final _pendingAcks = <String, Timer>{};

  @override
  void dispose() {
    for (final e in _pendingAcks.entries) {
      e.value.cancel();
      // Not _sendAck: no setState while the screen is being disposed.
      unawaited(ApiService.ackCheckin(e.key).catchError((Object _) {}));
    }
    _pendingAcks.clear();
    super.dispose();
  }

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _error = null);
    try {
      // 90 days of check-ins can exceed the server's default page of 100.
      final list = await ApiService.listCheckins(days: 90, limit: HelpHistory.fetchLimit);
      if (mounted) {
        setState(() {
          _all = HelpHistory.from(list);
          _truncated = HelpHistory.isTruncated(list.length);
        });
      }
    } on ApiException catch (e) {
      if (mounted) setState(() => _error = e.message);
    }
  }

  void _ack(String id) {
    setState(() => _all = _all?.acknowledged(id));
    _pendingAcks[id]?.cancel();
    _pendingAcks[id] = Timer(_undoWindow, () {
      _pendingAcks.remove(id);
      unawaited(_sendAck(id));
    });
    showSnack(
      context,
      'Marked as seen.',
      action: SnackBarAction(label: 'Undo', onPressed: () => _undo(id)),
    );
  }

  void _undo(String id) {
    final t = _pendingAcks.remove(id);
    if (t == null) return; // already sent
    t.cancel();
    if (mounted) setState(() => _all = _all?.unacknowledged(id));
  }

  Future<void> _sendAck(String id) async {
    if (mounted) setState(() => _busy.add(id));
    try {
      await ApiService.ackCheckin(id);
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() => _all = _all?.unacknowledged(id)); // the child's app still says "not seen"
      showSnack(context, e.message);
    } finally {
      if (mounted) setState(() => _busy.remove(id));
    }
  }

  @override
  Widget build(BuildContext context) {
    final all = _all;
    return Scaffold(
      appBar: AppBar(title: const Text('Help requests')),
      body: StateSwitcher(
        stateKey: _error != null && all == null ? 'error' : (all == null ? 'loading' : 'list'),
        child: _error != null && all == null
            ? ErrorView(message: _error!, onRetry: _load)
            : all == null
                ? const LoadingView()
                : RefreshIndicator(onRefresh: _load, child: _list(context, all)),
      ),
    );
  }

  Widget _list(BuildContext context, HelpHistory all) {
    final c = context.colors;
    final names = <String, String>{for (final h in all.items) h.childId: h.childName};
    final shown = all.forChild(_childId);
    return ListView(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.only(bottom: Space.xxl),
      children: [
        if (names.length > 1)
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: Space.lg, vertical: Space.sm),
            child: Row(
              children: [
                Padding(
                  padding: const EdgeInsets.only(right: Space.sm),
                  child: ChoiceChip(
                    label: Text('Everyone (${all.items.length})'),
                    selected: _childId == null,
                    onSelected: (_) {
                      selectFeedback();
                      setState(() => _childId = null);
                    },
                  ),
                ),
                for (final e in names.entries)
                  Padding(
                    padding: const EdgeInsets.only(right: Space.sm),
                    child: ChoiceChip(
                      label: Text('${e.value} (${all.perChild[e.key] ?? 0})'),
                      selected: _childId == e.key,
                      onSelected: (_) {
                        selectFeedback();
                        setState(() => _childId = e.key);
                      },
                    ),
                  ),
              ],
            ),
          ),
        if (shown.items.isEmpty)
          const SizedBox(
            height: 400,
            child: MessageView(
              icon: Icons.volunteer_activism_outlined,
              badgeIcon: Icons.check_rounded,
              title: 'No help requests',
              body: 'When your child taps "I need help", it appears here and on your phone.',
            ),
          )
        else ...[
          if (shown.unseen > 0)
            Padding(
              padding: const EdgeInsets.fromLTRB(Space.lg, Space.md, Space.lg, 0),
              child: TonalBanner(
                icon: Icons.notifications_active_outlined,
                text: '${shown.unseen} not marked as seen yet',
                color: context.severity.soft(Severity.high, alpha: context.isDark ? 0.22 : 0.12),
                onColor: context.readable(context.severity.high),
              ),
            ),
          for (final h in shown.items)
            FadeSlideIn(
              index: shown.items.indexOf(h),
              child: Padding(
              padding: const EdgeInsets.fromLTRB(Space.lg, Space.md, Space.lg, 0),
              child: Card(
                child: Padding(
                  padding: const EdgeInsets.all(Space.lg),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          IconBadge(Icons.volunteer_activism_outlined,
                              color: h.acknowledged ? c.onSurfaceVariant : context.severity.high,
                              size: 36),
                          const SizedBox(width: Space.md),
                          Expanded(
                            child: Text('${h.childName} asked for help',
                                style: context.text.titleMedium),
                          ),
                        ],
                      ),
                      const SizedBox(height: Space.xs),
                      Text(
                        [
                          if (HelpHistory.askedAt(h) != null)
                            DateFormat('EEE d MMM, HH:mm').format(HelpHistory.askedAt(h)!),
                          h.fromChild ? 'from the help button' : 'answering your check-in',
                        ].join(' · '),
                        style: context.text.bodySmall?.copyWith(color: c.onSurfaceVariant),
                      ),
                      if (h.note != null && h.note!.trim().isNotEmpty) ...[
                        const SizedBox(height: Space.sm),
                        Container(
                          width: double.infinity,
                          padding: const EdgeInsets.symmetric(
                              horizontal: Space.md, vertical: Space.sm + 2),
                          decoration: BoxDecoration(
                            color: context.brand.childContainer,
                            borderRadius: const BorderRadiusDirectional.only(
                              topStart: Radius.circular(4),
                              topEnd: Radius.circular(Radii.md),
                              bottomStart: Radius.circular(Radii.md),
                              bottomEnd: Radius.circular(Radii.md),
                            ).resolve(Directionality.of(context)),
                          ),
                          child: Text('"${h.note!.trim()}"', style: context.text.bodyLarge),
                        ),
                      ],
                      const SizedBox(height: Space.sm),
                      h.acknowledged
                          ? Row(
                              children: [
                                Icon(Icons.done_all, size: 18, color: context.brand.success),
                                const SizedBox(width: Space.xs),
                                Text('Seen', style: context.text.labelLarge),
                              ],
                            )
                          : FilledButton.tonalIcon(
                              onPressed: _busy.contains(h.id)
                                  ? null
                                  : () {
                                      tapFeedback();
                                      _ack(h.id);
                                    },
                              icon: const Icon(Icons.done),
                              label: const Text('Mark as seen'),
                            ),
                    ],
                  ),
                ),
              ),
            ),
            ),
        ],
        Padding(
          padding: const EdgeInsets.all(Space.lg),
          child: Text(
            (_truncated
                    ? 'Older help requests are not shown: only the latest '
                        '${HelpHistory.fetchLimit} check-ins of the last 90 days were loaded. '
                    : 'The last 90 days. ') +
                'A note is only what your child chose to write.',
            textAlign: TextAlign.center,
            style: context.text.bodySmall?.copyWith(color: c.onSurfaceVariant),
          ),
        ),
      ],
    );
  }
}
