import 'dart:async';

import 'package:flutter/material.dart';

import '../../theme/app_theme.dart';
import '../../widgets/common.dart';
import 'alerts_controller.dart';

/// Search field above the alert list plus a "Mark all read" action for
/// whatever the current filters show. Search runs on the phone over the
/// alerts already loaded (nothing is sent to the server).
class AlertsSearchBar extends StatefulWidget {
  const AlertsSearchBar({super.key, required this.controller});
  final AlertsController controller;

  @override
  State<AlertsSearchBar> createState() => _AlertsSearchBarState();
}

class _AlertsSearchBarState extends State<AlertsSearchBar> {
  late final TextEditingController _text =
      TextEditingController(text: widget.controller.filter.query);
  Timer? _debounce;
  bool _marking = false;

  AlertsController get ctrl => widget.controller;

  @override
  void initState() {
    super.initState();
    ctrl.addListener(_syncFromFilter);
  }

  @override
  void dispose() {
    ctrl.removeListener(_syncFromFilter);
    _debounce?.cancel();
    _text.dispose();
    super.dispose();
  }

  /// Filters cleared elsewhere ("Clear" chip): empty the field too.
  void _syncFromFilter() {
    final q = ctrl.filter.query;
    if (q != _text.text && (_debounce == null || !_debounce!.isActive)) {
      _text.text = q;
    }
    if (mounted) setState(() {});
  }

  void _onChanged(String v) {
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 250), () {
      ctrl.setFilter(ctrl.filter.copyWith(query: v));
    });
    setState(() {});
  }

  void _clear() {
    _debounce?.cancel();
    _text.clear();
    ctrl.setFilter(ctrl.filter.copyWith(query: ''));
  }

  Future<void> _markAll() async {
    final n = ctrl.visibleUnread;
    if (n == 0) return;
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        icon: const Icon(Icons.done_all),
        title: Text('Mark $n alert${n == 1 ? '' : 's'} as read?'),
        content: Text(ctrl.filter.isEmpty
            ? 'Every unread alert is marked as read. Their review status doesn\'t change.'
            : 'Only the unread alerts that match your filters are marked as read.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Mark read')),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    setState(() => _marking = true);
    final done = await ctrl.markAllRead(); // failures are rolled back per alert
    if (!mounted) return;
    setState(() => _marking = false);
    showSnack(
        context,
        done == n
            ? 'Marked $done as read.'
            : 'Marked $done of $n as read. Check your connection and try again.',
        action: done > 0
            ? SnackBarAction(label: 'Undo', onPressed: () => ctrl.undoMarkAllRead())
            : null);
  }

  @override
  Widget build(BuildContext context) {
    final unread = ctrl.visibleUnread;
    return Padding(
      padding: const EdgeInsets.fromLTRB(Space.lg, Space.sm, Space.md, 0),
      child: Row(
        children: [
          Expanded(
            child: TextField(
              controller: _text,
              onChanged: _onChanged,
              textInputAction: TextInputAction.search,
              decoration: InputDecoration(
                isDense: true,
                hintText: 'Search messages, senders, apps',
                prefixIcon: const Icon(Icons.search_rounded),
                filled: true,
                fillColor: context.colors.surfaceContainerHigh,
                contentPadding:
                    const EdgeInsets.symmetric(horizontal: Space.lg, vertical: Space.md),
                border: OutlineInputBorder(
                  borderRadius: Radii.chip,
                  borderSide: BorderSide.none,
                ),
                enabledBorder: OutlineInputBorder(
                  borderRadius: Radii.chip,
                  borderSide: BorderSide.none,
                ),
                focusedBorder: OutlineInputBorder(
                  borderRadius: Radii.chip,
                  borderSide: BorderSide(color: context.colors.primary, width: 1.5),
                ),
                suffixIcon: AnimatedSwitcher(
                  duration: Motion.of(context, Motion.fast),
                  child: _text.text.isEmpty
                      ? const SizedBox.shrink(key: ValueKey('empty'))
                      : IconButton(
                          key: const ValueKey('clear'),
                          tooltip: 'Clear search',
                          icon: const Icon(Icons.close),
                          onPressed: () {
                            selectFeedback();
                            _clear();
                          },
                        ),
                ),
              ),
            ),
          ),
          const SizedBox(width: Space.sm),
          _marking
              ? SizedBox.square(
                  dimension: 40,
                  child: Padding(
                    padding: const EdgeInsets.all(Space.sm),
                    child: CircularProgressIndicator(strokeWidth: 2, value: ctrl.bulkProgress),
                  ),
                )
              : IconButton.filledTonal(
                  tooltip: unread == 0 ? 'Nothing unread' : 'Mark $unread as read',
                  onPressed: unread == 0 ? null : _markAll,
                  icon: Badge(
                    isLabelVisible: unread > 0,
                    label: Text(unread > 99 ? '99+' : '$unread'),
                    child: const Icon(Icons.done_all),
                  ),
                ),
        ],
      ),
    );
  }
}
