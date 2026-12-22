import 'package:flutter/material.dart';

import '../../models/alert.dart';
import '../../theme/app_theme.dart';
import '../../widgets/common.dart';
import 'alert_tile.dart';
import 'alerts_search_bar.dart';
import 'alerts_controller.dart';

/// Filterable, paginated alert list with pull-to-refresh.
class AlertsTab extends StatefulWidget {
  const AlertsTab({
    super.key,
    required this.controller,
    required this.onOpen,
    required this.children,
  });

  final AlertsController controller;
  final void Function(Alert) onOpen;

  /// id -> first name, for the child filter.
  final Map<String, String> children;

  @override
  State<AlertsTab> createState() => _AlertsTabState();
}

class _AlertsTabState extends State<AlertsTab> {
  final _scroll = ScrollController();

  AlertsController get ctrl => widget.controller;

  @override
  void initState() {
    super.initState();
    _scroll.addListener(() {
      if (_scroll.position.extentAfter < 600) ctrl.loadMore();
    });
  }

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: ctrl,
      builder: (context, _) {
        if (!ctrl.loadedOnce && ctrl.loading) return const LoadingView(message: 'Loading alerts');
        if (!ctrl.loadedOnce && ctrl.error != null) {
          return ErrorView(message: ctrl.error!.message, onRetry: ctrl.refresh);
        }
        final items = ctrl.visible;
        return Column(
          children: [
            AlertsSearchBar(controller: ctrl),
            _FilterBar(
              filter: ctrl.filter,
              onChanged: ctrl.setFilter,
              onMore: () => _openFilterSheet(context),
            ),
            if (ctrl.error != null && ctrl.loadedOnce)
              MaterialBanner(
                content: Text(ctrl.error!.message),
                leading: const Icon(Icons.cloud_off_outlined),
                actions: [TextButton(onPressed: ctrl.refresh, child: const Text('Retry'))],
              ),
            Expanded(
              child: RefreshIndicator(
                onRefresh: ctrl.refresh,
                child: items.isEmpty
                    ? (ctrl.filter.isEmpty
                        ? MessageView(
                            icon: Icons.verified_user_outlined,
                            iconColor: context.brand.success,
                            title: 'No alerts',
                            body: 'Nothing hurtful has been detected. '
                                'Pull down to check again.',
                          )
                        : MessageView(
                            icon: Icons.filter_alt_off_outlined,
                            title: 'No alerts match these filters',
                            action: OutlinedButton(
                              onPressed: () => ctrl.setFilter(const AlertFilter()),
                              child: const Text('Clear filters'),
                            ),
                          ))
                    : ListView.builder(
                        controller: _scroll,
                        physics: const AlwaysScrollableScrollPhysics(),
                        padding: const EdgeInsets.only(top: Space.xs, bottom: 96),
                        itemCount: items.length + 1,
                        itemBuilder: (_, i) {
                          if (i == items.length) return _footer(context);
                          final a = items[i];
                          return AlertTile(alert: a, onTap: () => widget.onOpen(a));
                        },
                      ),
              ),
            ),
          ],
        );
      },
    );
  }

  Widget _footer(BuildContext context) {
    if (ctrl.loadingMore) {
      return const Padding(
        padding: EdgeInsets.all(Space.lg),
        child: Center(child: CircularProgressIndicator()),
      );
    }
    if (ctrl.hasMore) {
      return Center(
        child: TextButton(onPressed: ctrl.loadMore, child: const Text('Load more')),
      );
    }
    return Padding(
      padding: const EdgeInsets.all(Space.lg),
      child: Text(
        'Alerts are kept for 30 days.',
        textAlign: TextAlign.center,
        style: context.text.bodySmall?.copyWith(color: context.colors.onSurfaceVariant),
      ),
    );
  }

  Future<void> _openFilterSheet(BuildContext context) async {
    final result = await showModalBottomSheet<AlertFilter>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (_) => _FilterSheet(
        initial: ctrl.filter,
        apps: ctrl.apps,
        senders: ctrl.senders.take(12).toList(),
        children: widget.children,
        categories: ctrl.categories,
      ),
    );
    if (result != null) ctrl.setFilter(result);
  }
}

/// One row of quick filters above the list.
class _FilterBar extends StatelessWidget {
  const _FilterBar({required this.filter, required this.onChanged, required this.onMore});

  final AlertFilter filter;
  final ValueChanged<AlertFilter> onChanged;
  final VoidCallback onMore;

  @override
  Widget build(BuildContext context) {
    Widget sev(Severity s) {
      final on = filter.severities.contains(s);
      return Padding(
        padding: const EdgeInsets.only(right: Space.sm),
        child: FilterChip(
          avatar: Icon(s.icon, size: 16, color: context.severity.of(s)),
          label: Text(s.label),
          selected: on,
          showCheckmark: false,
          onSelected: (v) {
            final next = {...filter.severities};
            v ? next.add(s) : next.remove(s);
            onChanged(filter.copyWith(severities: next));
          },
        ),
      );
    }

    final extra = filter.activeCount -
        (filter.severities.isEmpty ? 0 : 1) -
        (filter.unreadOnly ? 1 : 0) -
        (filter.query.trim().isEmpty ? 0 : 1);

    return SizedBox(
      height: 56,
      child: ListView(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: Space.md, vertical: Space.sm),
        children: [
          Padding(
            padding: const EdgeInsets.only(right: Space.sm),
            child: FilterChip(
              label: const Text('Unread'),
              selected: filter.unreadOnly,
              onSelected: (v) => onChanged(filter.copyWith(unreadOnly: v)),
            ),
          ),
          sev(Severity.high),
          sev(Severity.medium),
          sev(Severity.low),
          ActionChip(
            avatar: const Icon(Icons.tune, size: 18),
            label: Text(extra > 0 ? 'More filters ($extra)' : 'More filters'),
            onPressed: onMore,
          ),
          if (!filter.isEmpty) ...[
            const SizedBox(width: Space.sm),
            ActionChip(
              label: const Text('Clear'),
              onPressed: () => onChanged(const AlertFilter()),
            ),
          ],
        ],
      ),
    );
  }
}

class _FilterSheet extends StatefulWidget {
  const _FilterSheet({
    required this.initial,
    required this.apps,
    required this.senders,
    required this.children,
    this.categories = const [],
  });

  final AlertFilter initial;
  final List<String> apps;
  final List<String> senders;
  final Map<String, String> children;
  final List<String> categories;

  @override
  State<_FilterSheet> createState() => _FilterSheetState();
}

class _FilterSheetState extends State<_FilterSheet> {
  late AlertFilter f = widget.initial;

  Widget _choices<T>(
    String title,
    List<T> values,
    T? selected,
    String Function(T) label,
    void Function(T?) onPick,
  ) {
    if (values.isEmpty) return const SizedBox.shrink();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const SizedBox(height: Space.lg),
        Text(title, style: context.text.titleSmall),
        const SizedBox(height: Space.sm),
        Wrap(
          spacing: Space.sm,
          runSpacing: Space.sm,
          children: [
            ChoiceChip(label: const Text('Any'), selected: selected == null, onSelected: (_) => onPick(null)),
            for (final v in values)
              ChoiceChip(
                label: Text(label(v), overflow: TextOverflow.ellipsis),
                selected: v == selected,
                onSelected: (on) => onPick(on ? v : null),
              ),
          ],
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(Space.xl, 0, Space.xl, Space.xl),
        child: SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text('Filter alerts', style: context.text.titleLarge),
              _choices<String>(
                'Child',
                widget.children.keys.toList(),
                f.childId,
                (id) => widget.children[id] ?? 'Child',
                (v) => setState(() => f = f.copyWith(childId: v)),
              ),
              if (widget.categories.isNotEmpty) ...[
                const SizedBox(height: Space.lg),
                Text('Category', style: context.text.titleSmall),
                const SizedBox(height: Space.sm),
                Wrap(
                  spacing: Space.sm,
                  runSpacing: Space.sm,
                  children: [
                    for (final cat in widget.categories)
                      FilterChip(
                        label: Text(categoryName(cat)),
                        selected: f.categories.contains(cat),
                        onSelected: (on) => setState(() {
                          final next = {...f.categories};
                          on ? next.add(cat) : next.remove(cat);
                          f = f.copyWith(categories: next);
                        }),
                      ),
                  ],
                ),
              ],
              _choices<AlertStatus>('Review status', AlertStatus.values, f.status, (s) => s.label,
                  (v) => setState(() => f = f.copyWith(status: v))),
              _choices<String>('App', widget.apps, f.app, (s) => s,
                  (v) => setState(() => f = f.copyWith(app: v))),
              _choices<String>('Sender', widget.senders, f.sender, (s) => s,
                  (v) => setState(() => f = f.copyWith(sender: v))),
              const SizedBox(height: Space.md),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('Unread only'),
                value: f.unreadOnly,
                onChanged: (v) => setState(() => f = f.copyWith(unreadOnly: v)),
              ),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('Hide reviewed alerts'),
                subtitle: const Text('Resolved or marked "not bullying"'),
                value: f.hideReviewed,
                onChanged: (v) => setState(() => f = f.copyWith(hideReviewed: v)),
              ),
              const SizedBox(height: Space.lg),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton(
                      onPressed: () =>
                          Navigator.pop(context, AlertFilter(query: widget.initial.query)),
                      child: const Text('Reset'),
                    ),
                  ),
                  const SizedBox(width: Space.md),
                  Expanded(
                    child: FilledButton(
                      onPressed: () => Navigator.pop(context, f),
                      child: const Text('Apply'),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
