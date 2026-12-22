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
        if (!ctrl.loadedOnce && ctrl.loading) {
          return const StateSwitcher(
            stateKey: 'loading',
            child: LoadingView(message: 'Loading alerts'),
          );
        }
        if (!ctrl.loadedOnce && ctrl.error != null) {
          return StateSwitcher(
            stateKey: 'error',
            child: ErrorView(message: ctrl.error!.message, onRetry: ctrl.refresh),
          );
        }
        final items = ctrl.visible;
        return StateSwitcher(
          stateKey: 'content',
          child: Column(
            children: [
              AlertsSearchBar(controller: ctrl),
              _FilterBar(
                filter: ctrl.filter,
                onChanged: ctrl.setFilter,
                onMore: () => _openFilterSheet(context),
              ),
              AnimatedSize(
                duration: Motion.of(context, Motion.medium),
                curve: Motion.curve,
                child: (ctrl.error != null && ctrl.loadedOnce)
                    ? Padding(
                        padding: const EdgeInsets.fromLTRB(Space.lg, 0, Space.lg, Space.sm),
                        child: TonalBanner(
                          icon: Icons.cloud_off_outlined,
                          text: ctrl.error!.message,
                          color: context.colors.errorContainer,
                          onColor: context.colors.onErrorContainer,
                          action: TextButton(onPressed: ctrl.refresh, child: const Text('Retry')),
                        ),
                      )
                    : const SizedBox(width: double.infinity),
              ),
              Expanded(
                child: RefreshIndicator(
                  onRefresh: ctrl.refresh,
                  child: StateSwitcher(
                    stateKey: items.isEmpty ? 'empty-${ctrl.filter.isEmpty}' : 'list',
                    child: items.isEmpty
                        ? (ctrl.filter.isEmpty
                            ? MessageView(
                                icon: Icons.verified_user_outlined,
                                iconColor: context.brand.success,
                                badgeIcon: Icons.favorite_rounded,
                                title: 'No alerts',
                                body: 'Nothing hurtful has been detected. '
                                    'Pull down to check again.',
                              )
                            : MessageView(
                                icon: Icons.filter_alt_off_outlined,
                                badgeIcon: Icons.search_rounded,
                                title: 'No alerts match these filters',
                                action: OutlinedButton.icon(
                                  onPressed: () => ctrl.setFilter(const AlertFilter()),
                                  icon: const Icon(Icons.close_rounded),
                                  label: const Text('Clear filters'),
                                ),
                              ))
                        : ListView.builder(
                            // New filter -> fresh list, so items stagger in again.
                            key: ObjectKey(ctrl.filter),
                            controller: _scroll,
                            physics: const AlwaysScrollableScrollPhysics(),
                            padding: const EdgeInsets.only(top: Space.xs, bottom: 96),
                            itemCount: items.length + 1,
                            // Rows keep their state (and don't re-animate) when
                            // an alert above them is deleted or changes.
                            findChildIndexCallback: (key) {
                              if (key is! ValueKey<String>) return null;
                              final i = items.indexWhere((a) => a.id == key.value);
                              return i < 0 ? null : i;
                            },
                            itemBuilder: (_, i) {
                              if (i == items.length) return _footer(context);
                              final a = items[i];
                              return FadeSlideIn(
                                key: ValueKey<String>(a.id),
                                index: i,
                                child: AlertTile(alert: a, onTap: () => widget.onOpen(a)),
                              );
                            },
                          ),
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _footer(BuildContext context) {
    if (ctrl.loadingMore) {
      return const Padding(
        padding: EdgeInsets.all(Space.lg),
        child: Center(
          child: SizedBox.square(dimension: 24, child: CircularProgressIndicator(strokeWidth: 2.5)),
        ),
      );
    }
    if (ctrl.hasMore) {
      return Padding(
        padding: const EdgeInsets.all(Space.sm),
        child: Center(
          child: TextButton.icon(
            onPressed: ctrl.loadMore,
            icon: const Icon(Icons.expand_more_rounded),
            label: const Text('Load more'),
          ),
        ),
      );
    }
    return Padding(
      padding: const EdgeInsets.all(Space.xl),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(Icons.schedule_rounded, size: 16, color: context.colors.onSurfaceVariant),
          const SizedBox(width: Space.xs + 2),
          Flexible(
            child: Text(
              'Alerts are kept for 30 days.',
              textAlign: TextAlign.center,
              style: context.text.bodySmall?.copyWith(color: context.colors.onSurfaceVariant),
            ),
          ),
        ],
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
            selectFeedback();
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

    // Sized by its content (not a fixed height) so large text never clips.
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      padding: const EdgeInsets.symmetric(horizontal: Space.lg, vertical: Space.sm),
      child: Row(
        children: [
          Padding(
            padding: const EdgeInsets.only(right: Space.sm),
            child: FilterChip(
              label: const Text('Unread'),
              selected: filter.unreadOnly,
              avatar: const Icon(Icons.mark_email_unread_outlined, size: 16),
              onSelected: (v) {
                selectFeedback();
                onChanged(filter.copyWith(unreadOnly: v));
              },
            ),
          ),
          sev(Severity.high),
          sev(Severity.medium),
          sev(Severity.low),
          ActionChip(
            avatar: Badge(
              isLabelVisible: extra > 0,
              smallSize: 8,
              child: const Icon(Icons.tune, size: 18),
            ),
            label: Text(extra > 0 ? 'More filters ($extra)' : 'More filters'),
            onPressed: () {
              tapFeedback();
              onMore();
            },
          ),
          if (!filter.isEmpty) ...[
            const SizedBox(width: Space.sm),
            ActionChip(
              avatar: const Icon(Icons.close_rounded, size: 18),
              label: const Text('Clear'),
              onPressed: () {
                selectFeedback();
                onChanged(const AlertFilter());
              },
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
        _SheetLabel(title),
        const SizedBox(height: Space.sm),
        Wrap(
          spacing: Space.sm,
          runSpacing: Space.sm,
          children: [
            ChoiceChip(
              label: const Text('Any'),
              selected: selected == null,
              onSelected: (_) {
                selectFeedback();
                onPick(null);
              },
            ),
            for (final v in values)
              ChoiceChip(
                label: Text(label(v), overflow: TextOverflow.ellipsis),
                selected: v == selected,
                onSelected: (on) {
                  selectFeedback();
                  onPick(on ? v : null);
                },
              ),
          ],
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final count = f.activeCount - (f.query.trim().isEmpty ? 0 : 1);
    final b = Theme.of(context).brightness;
    return SafeArea(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(Space.xl, 0, Space.xl, Space.sm),
            child: Row(
              children: [
                IconBadge(Icons.tune_rounded, color: context.colors.primary),
                const SizedBox(width: Space.md),
                Expanded(child: Text('Filter alerts', style: context.text.titleLarge)),
              ],
            ),
          ),
          Flexible(
            child: SingleChildScrollView(
              padding: const EdgeInsets.symmetric(horizontal: Space.xl),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
              _choices<String>(
                'Child',
                widget.children.keys.toList(),
                f.childId,
                (id) => widget.children[id] ?? 'Child',
                (v) => setState(() => f = f.copyWith(childId: v)),
              ),
              if (widget.categories.isNotEmpty) ...[
                const SizedBox(height: Space.lg),
                const _SheetLabel('Category'),
                const SizedBox(height: Space.sm),
                Wrap(
                  spacing: Space.sm,
                  runSpacing: Space.sm,
                  children: [
                    for (final cat in widget.categories)
                      FilterChip(
                        avatar: Icon(CategoryStyle.icon(cat),
                            size: 16, color: CategoryStyle.foreground(cat, b)),
                        showCheckmark: false,
                        label: Text(categoryName(cat)),
                        selected: f.categories.contains(cat),
                        selectedColor: CategoryStyle.background(cat, b),
                        onSelected: (on) => setState(() {
                          selectFeedback();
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
              const SizedBox(height: Space.lg),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                secondary: IconBadge(Icons.mark_email_unread_outlined,
                    color: context.colors.primary, size: 36),
                title: const Text('Unread only'),
                value: f.unreadOnly,
                onChanged: (v) => setState(() => f = f.copyWith(unreadOnly: v)),
              ),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                secondary: IconBadge(Icons.task_alt, color: context.brand.success, size: 36),
                title: const Text('Hide reviewed alerts'),
                subtitle: const Text('Resolved or marked "not bullying"'),
                value: f.hideReviewed,
                onChanged: (v) => setState(() => f = f.copyWith(hideReviewed: v)),
              ),
                  const SizedBox(height: Space.md),
                ],
              ),
            ),
          ),
          // Actions stay visible while the options scroll.
          const Divider(),
          Padding(
            padding: const EdgeInsets.fromLTRB(Space.xl, Space.md, Space.xl, Space.lg),
            child: Row(
              children: [
                Expanded(
                  child: OutlinedButton(
                    onPressed: () {
                      selectFeedback();
                      Navigator.pop(context, AlertFilter(query: widget.initial.query));
                    },
                    child: const Text('Reset'),
                  ),
                ),
                const SizedBox(width: Space.md),
                Expanded(
                  child: FilledButton(
                    onPressed: () {
                      tapFeedback();
                      Navigator.pop(context, f);
                    },
                    child: Text(count > 0 ? 'Apply ($count)' : 'Apply'),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _SheetLabel extends StatelessWidget {
  const _SheetLabel(this.text);
  final String text;

  @override
  Widget build(BuildContext context) => Semantics(
        header: true,
        child: Text(
          text,
          style: context.text.labelLarge?.copyWith(
            color: context.colors.onSurfaceVariant,
            fontWeight: FontWeight.w700,
            letterSpacing: 0.3,
          ),
        ),
      );
}
