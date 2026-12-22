import 'package:flutter/material.dart';

import '../../models/family.dart';
import '../../services/api_service.dart';
import '../../services/app_toggles.dart';
import '../../services/server_features.dart';
import '../../theme/app_theme.dart';
import '../../widgets/common.dart';

/// Quick per-app on/off on the dashboard (the same `monitored_apps` setting as
/// Family settings). A switched-off app's messages never leave the child's
/// phone. Changes are optimistic and roll back if the server refuses.
class AppTogglesCard extends StatefulWidget {
  const AppTogglesCard({super.key, this.debugSettings});

  /// Tests only: start with these settings instead of loading them.
  @visibleForTesting
  final FamilySettings? debugSettings;

  @override
  State<AppTogglesCard> createState() => _AppTogglesCardState();
}

class _AppTogglesCardState extends State<AppTogglesCard> {
  FamilySettings? _settings;
  List<String> _monitored = const [];
  bool _expanded = false;
  String? _busyApp;

  @override
  void initState() {
    super.initState();
    final d = widget.debugSettings;
    if (d != null) {
      _settings = d;
      _monitored = d.monitoredApps;
      _expanded = true;
      return;
    }
    _load();
  }

  Future<void> _load() async {
    if (!ServerFeatures.has(ServerFeatures.familySettings)) return;
    try {
      final s = await ApiService.getSettings();
      if (!mounted) return;
      setState(() {
        _settings = s;
        _monitored = s.monitoredApps;
      });
    } on ApiException {
      // offline: the card stays hidden
    }
  }

  Future<void> _toggle(String app, bool on) async {
    final s = _settings;
    if (s == null || _busyApp != null) return;
    final next = toggleApp(monitored: _monitored, all: s.appNames, app: app, on: on);
    if (next == null) {
      showSnack(context, 'At least one app has to stay on.');
      return;
    }
    final before = _monitored;
    setState(() {
      _monitored = next;
      _busyApp = app;
    });
    try {
      final saved = await ApiService.updateSettings({'monitored_apps': next});
      if (!mounted) return;
      setState(() {
        _settings = saved;
        _monitored = saved.monitoredApps;
      });
      showSnack(context, on ? '$app is checked again.' : '$app is no longer checked.');
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() => _monitored = before);
      showSnack(context, e.message);
    } finally {
      if (mounted) setState(() => _busyApp = null);
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = _settings;
    if (s == null || s.appNames.isEmpty) return const SizedBox.shrink();
    final all = s.appNames;
    return Padding(
      padding: const EdgeInsets.fromLTRB(Space.lg, Space.lg, Space.lg, 0),
      child: Card(
        clipBehavior: Clip.antiAlias,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Semantics(
              expanded: _expanded,
              child: ListTile(
                leading: IconBadge(Icons.apps_outlined, color: context.colors.primary),
                title: const Text('Apps checked'),
                subtitle: Text(appsSummary(_monitored, all)),
                trailing: AnimatedRotation(
                  turns: _expanded ? 0.5 : 0,
                  duration: Motion.of(context, Motion.medium),
                  curve: Motion.curve,
                  child: Icon(Icons.expand_more, color: context.colors.onSurfaceVariant),
                ),
                onTap: () {
                  selectFeedback();
                  setState(() => _expanded = !_expanded);
                },
              ),
            ),
            AnimatedSize(
              duration: Motion.of(context, Motion.medium),
              curve: Motion.curve,
              alignment: Alignment.topCenter,
              child: !_expanded
                  ? const SizedBox(width: double.infinity)
                  : Padding(
                padding: const EdgeInsets.fromLTRB(Space.lg, 0, Space.lg, Space.lg),
                child: Wrap(
                  spacing: Space.sm,
                  runSpacing: Space.sm,
                  children: [
                    for (final app in all)
                      FilterChip(
                        avatar: _busyApp == app
                            ? const SizedBox.square(
                                dimension: 14,
                                child: CircularProgressIndicator(strokeWidth: 2),
                              )
                            : null,
                        showCheckmark: _busyApp != app,
                        label: Text(app),
                        tooltip: isAppOn(_monitored, app)
                            ? 'Stop checking $app'
                            : 'Check $app again',
                        selected: isAppOn(_monitored, app),
                        onSelected: _busyApp == null
                            ? (v) {
                                selectFeedback();
                                _toggle(app, v);
                              }
                            : null,
                      ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
