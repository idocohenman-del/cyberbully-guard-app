import 'package:flutter/material.dart';

import '../../models/summary.dart';
import '../../services/api_service.dart';
import '../../theme/app_theme.dart';
import '../../widgets/common.dart';

/// "Who sends them": the people whose messages were flagged most, with a
/// 7-day trend (GET /alerts/senders). Names are as the chat notification
/// showed them. Counts only; false alarms are left out by the server.
class SendersScreen extends StatefulWidget {
  const SendersScreen({super.key, this.children = const {}});

  /// child id -> first name, for the filter chips.
  final Map<String, String> children;

  @override
  State<SendersScreen> createState() => _SendersScreenState();
}

class _SendersScreenState extends State<SendersScreen> {
  late Future<List<SenderStat>> _future;
  String? _childId;
  int _days = 30;

  @override
  void initState() {
    super.initState();
    _future = _load();
  }

  Future<List<SenderStat>> _load() => ApiService.senders(days: _days, childId: _childId);

  void _reload() => setState(() => _future = _load());

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Who sends them')),
      body: ReadableWidth(child: Column(
        children: [
          SizedBox(
            height: 56,
            child: ListView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: Space.md, vertical: Space.sm),
              children: [
                for (final d in const [7, 30, 90])
                  Padding(
                    padding: const EdgeInsets.only(right: Space.sm),
                    child: ChoiceChip(
                      label: Text('$d days'),
                      selected: _days == d,
                      onSelected: (_) {
                        _days = d;
                        _reload();
                      },
                    ),
                  ),
                if (widget.children.length > 1) ...[
                  const SizedBox(width: Space.sm),
                  Padding(
                    padding: const EdgeInsets.only(right: Space.sm),
                    child: ChoiceChip(
                      label: const Text('All children'),
                      selected: _childId == null,
                      onSelected: (_) {
                        _childId = null;
                        _reload();
                      },
                    ),
                  ),
                  for (final e in widget.children.entries)
                    Padding(
                      padding: const EdgeInsets.only(right: Space.sm),
                      child: ChoiceChip(
                        label: Text(e.value),
                        selected: _childId == e.key,
                        onSelected: (_) {
                          _childId = e.key;
                          _reload();
                        },
                      ),
                    ),
                ],
              ],
            ),
          ),
          Expanded(
            child: FutureBuilder<List<SenderStat>>(
              future: _future,
              builder: (context, snap) {
                if (snap.connectionState != ConnectionState.done) {
                  return const StateSwitcher(stateKey: 'loading', child: LoadingView());
                }
                if (snap.hasError) {
                  final e = snap.error;
                  return ErrorView(
                      message: e is ApiException ? e.message : 'Something went wrong.',
                      onRetry: _reload);
                }
                final list = snap.data ?? const <SenderStat>[];
                return RefreshIndicator(
                  onRefresh: () async {
                    _reload();
                    await _future.catchError((_) => const <SenderStat>[]);
                  },
                  child: list.isEmpty
                      ? const MessageView(
                          icon: Icons.person_search_outlined,
                          badgeIcon: Icons.check_rounded,
                          title: 'No repeat senders',
                          body: 'Nobody has sent harmful messages in this period.',
                        )
                      : ListView.separated(
                          physics: const AlwaysScrollableScrollPhysics(),
                          padding: const EdgeInsets.all(Space.md),
                          itemCount: list.length + 1,
                          separatorBuilder: (_, _) => const SizedBox(height: Space.sm),
                          itemBuilder: (_, i) => i == list.length
                              ? Padding(
                                  padding: const EdgeInsets.all(Space.md),
                                  child: Text(
                                    'Names are as the chat notification showed them. '
                                    'Alerts marked "not bullying" are left out.',
                                    textAlign: TextAlign.center,
                                    style: context.text.bodySmall
                                        ?.copyWith(color: context.colors.onSurfaceVariant),
                                  ),
                                )
                              : FadeSlideIn(
                                  index: i,
                                  child: _SenderCard(
                                      s: list[i], showChild: widget.children.length > 1),
                                ),
                        ),
                );
              },
            ),
          ),
        ],
      )),
    );
  }
}

class _SenderCard extends StatelessWidget {
  const _SenderCard({required this.s, required this.showChild});
  final SenderStat s;
  final bool showChild;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final sev = Severity.fromLevel(s.maxSeverity);
    final cats = s.byCategory.entries.toList()..sort((a, b) => b.value.compareTo(a.value));
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(Space.lg),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                InitialAvatar(
                  s.sender,
                  radius: 20,
                  color: context.severity.of(sev),
                  background: context.severity.soft(sev),
                ),
                const SizedBox(width: Space.md),
                Expanded(
                  child: Text(s.sender,
                      style: context.text.titleMedium, overflow: TextOverflow.ellipsis),
                ),
                SeverityChip(sev, dense: true),
              ],
            ),
            const SizedBox(height: Space.xs),
            Text(
              '${s.alerts} alert${s.alerts == 1 ? '' : 's'}'
              '${showChild ? ' to ${s.childName}' : ''}'
              '${s.lastSeen != null ? ' · last ${relativeTime(s.lastSeen!)}' : ''}',
              style: context.text.bodyMedium?.copyWith(color: c.onSurfaceVariant),
            ),
            const SizedBox(height: Space.sm),
            Row(
              children: [
                Icon(
                  switch (s.trend) {
                    'up' => Icons.trending_up,
                    'down' => Icons.trending_down,
                    'new' => Icons.fiber_new_outlined,
                    _ => Icons.trending_flat,
                  },
                  size: 18,
                  color: s.trend == 'up' ? context.severity.medium : c.onSurfaceVariant,
                ),
                const SizedBox(width: Space.xs),
                Expanded(
                  child: Text(
                    '${s.last7} in the last 7 days, ${s.previous7} the week before',
                    style: context.text.bodySmall,
                  ),
                ),
              ],
            ),
            if (cats.isNotEmpty) ...[
              const SizedBox(height: Space.sm),
              Wrap(
                spacing: Space.xs,
                runSpacing: Space.xs,
                children: [for (final e in cats.take(3)) CategoryChip(e.key, dense: true)],
              ),
            ],
          ],
        ),
      ),
    );
  }
}
