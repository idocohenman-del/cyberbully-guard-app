import 'dart:convert';

import 'package:flutter/material.dart';

import '../../models/alert.dart' show categoryName;
import '../../models/family.dart';
import '../../services/api_service.dart';
import '../../theme/app_theme.dart';
import '../../widgets/common.dart';
import 'schedule_status_tile.dart';

/// Per-family rules: what counts as an alert, when pushes may arrive, which
/// apps are checked and how long data is kept. The server validates every
/// value; this screen edits a draft and sends only what changed.
class FamilySettingsScreen extends StatefulWidget {
  const FamilySettingsScreen({super.key});

  @override
  State<FamilySettingsScreen> createState() => _FamilySettingsScreenState();
}

class _FamilySettingsScreenState extends State<FamilySettingsScreen> {
  FamilySettings? _loaded;
  Map<String, dynamic> _draft = {};
  String? _error;
  bool _saving = false;

  static const _weekdays = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun']; // 0 = Monday
  static const _levels = ['off', 'low', 'normal', 'high'];

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _error = null);
    try {
      final s = await ApiService.getSettings();
      if (!mounted) return;
      setState(() {
        _loaded = s;
        _draft = _deepCopy(s.raw);
      });
    } on ApiException catch (e) {
      if (mounted) setState(() => _error = e.message);
    }
  }

  static Map<String, dynamic> _deepCopy(Map<String, dynamic> m) =>
      (jsonDecode(jsonEncode(m)) as Map).cast<String, dynamic>();

  Map<String, dynamic> get _changes {
    final base = _loaded?.raw ?? const {};
    return {
      for (final e in _draft.entries)
        if (jsonEncode(e.value) != jsonEncode(base[e.key])) e.key: e.value,
    };
  }

  /// The family's clock, for quiet/school hours and the daily summary. Without
  /// a timezone package we only know the offset; Israel's two offsets keep the
  /// DST-correct IANA zone, anywhere else uses the fixed offset.
  Map<String, dynamic> _clock() {
    final off = DateTime.now().timeZoneOffset.inMinutes;
    final stored = _loaded?.raw['utc_offset_minutes'];
    if (stored == off) return const {};
    return {
      'utc_offset_minutes': off,
      'timezone': (off == 120 || off == 180) ? 'Asia/Jerusalem' : null,
    };
  }

  Future<void> _save() async {
    final changes = {..._changes, ..._clock()};
    if (changes.isEmpty) {
      Navigator.pop(context);
      return;
    }
    setState(() => _saving = true);
    try {
      final s = await ApiService.updateSettings(changes);
      if (!mounted) return;
      setState(() {
        _loaded = s;
        _draft = _deepCopy(s.raw);
      });
      showSnack(context, 'Settings saved');
    } on ApiException catch (e) {
      if (mounted) showSnack(context, e.message);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  static int _within(int v, int lo, int hi) => v < lo ? lo : (v > hi ? hi : v);

  void _set(String key, Object? value) => setState(() => _draft[key] = value);

  void _setIn(String key, String sub, Object? value) => setState(() {
        final m = Map<String, dynamic>.from((_draft[key] as Map?) ?? const {});
        m[sub] = value;
        _draft[key] = m;
      });

  Future<void> _pickTime(String key, String sub) async {
    final cur = ((_draft[key] as Map?)?[sub] as String?) ?? '08:00';
    final parts = cur.split(':');
    final picked = await showTimePicker(
      context: context,
      initialTime: TimeOfDay(hour: int.tryParse(parts[0]) ?? 8, minute: int.tryParse(parts.last) ?? 0),
      builder: (ctx, child) => MediaQuery(
        data: MediaQuery.of(ctx).copyWith(alwaysUse24HourFormat: true),
        child: child!,
      ),
    );
    if (picked == null) return;
    String two(int v) => v.toString().padLeft(2, '0');
    _setIn(key, sub, '${two(picked.hour)}:${two(picked.minute)}');
  }

  @override
  Widget build(BuildContext context) {
    final dirty = _loaded != null && _changes.isNotEmpty;
    return PopScope(
      canPop: !dirty,
      onPopInvokedWithResult: (didPop, _) async {
        if (didPop) return;
        final leave = await showDialog<bool>(
          context: context,
          builder: (ctx) => AlertDialog(
            icon: const Icon(Icons.undo),
            title: const Text('Discard changes?'),
            actions: [
              TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Keep editing')),
              FilledButton.tonal(onPressed: () => Navigator.pop(ctx, true), child: const Text('Discard')),
            ],
          ),
        );
        if (leave == true && context.mounted) {
          setState(() => _draft = _deepCopy(_loaded!.raw));
          Navigator.pop(context);
        }
      },
      child: Scaffold(
        appBar: AppBar(
          title: const Text('Alerts & quiet times'),
          actions: [
            TextButton(
              onPressed: (_saving || !dirty) ? null : _save,
              child: _saving
                  ? const SizedBox.square(dimension: 18, child: CircularProgressIndicator(strokeWidth: 2))
                  : const Text('Save'),
            ),
          ],
        ),
        body: ReadableWidth(child: StateSwitcher(
          stateKey: _error != null ? 'error' : (_loaded == null ? 'loading' : 'form'),
          child: _error != null
              ? ErrorView(message: _error!, onRetry: _load)
              : _loaded == null
                  ? const LoadingView()
                  : _buildForm(context, _loaded!),
        )),
        // Unsaved changes: a bar slides up with a big Save button.
        bottomNavigationBar: AnimatedSlide(
          offset: dirty ? Offset.zero : const Offset(0, 1.2),
          duration: Motion.of(context, Motion.medium),
          curve: Motion.curve,
          child: AnimatedOpacity(
            opacity: dirty ? 1 : 0,
            duration: Motion.of(context, Motion.fast),
            child: IgnorePointer(
              ignoring: !dirty,
              child: SafeArea(
                top: false,
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(Space.lg, Space.sm, Space.lg, Space.md),
                  child: Material(
                    elevation: 3,
                    shadowColor: Colors.black26,
                    color: context.colors.inverseSurface,
                    borderRadius: Radii.card,
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(Space.lg, Space.sm, Space.sm, Space.sm),
                      child: Row(
                        children: [
                          Icon(Icons.edit_outlined, color: context.colors.onInverseSurface),
                          const SizedBox(width: Space.sm),
                          Expanded(
                            child: Text(
                              'Unsaved changes',
                              style: context.text.titleSmall
                                  ?.copyWith(color: context.colors.onInverseSurface),
                            ),
                          ),
                          FilledButton(
                            style: FilledButton.styleFrom(
                              minimumSize: const Size(96, 44),
                              backgroundColor: context.colors.inversePrimary,
                              foregroundColor: context.colors.onPrimaryContainer,
                            ),
                            onPressed: (_saving || !dirty)
                                ? null
                                : () {
                                    tapFeedback();
                                    _save();
                                  },
                            child: _saving
                                ? const SizedBox.square(
                                    dimension: 18,
                                    child: CircularProgressIndicator(strokeWidth: 2))
                                : const Text('Save'),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildForm(BuildContext context, FamilySettings s) {
    final c = context.colors;
    final qh = (_draft['quiet_hours'] as Map?)?.cast<String, dynamic>() ?? const {};
    final sh = (_draft['school_hours'] as Map?)?.cast<String, dynamic>() ?? const {};
    final sens = (_draft['sensitivity'] as Map?)?.cast<String, dynamic>() ?? const {};
    final apps = ((_draft['monitored_apps'] as List?) ?? const []).whereType<String>().toList();
    final urgentOnly = _draft['push_mode'] == 'urgent_only';
    final shDays = ((sh['days'] as List?) ?? const []).whereType<int>().toSet();
    final maxDays = s.maxRetentionDays;
    final retention = _within((_draft['retention_days'] as num?)?.toInt() ?? maxDays, 1, maxDays);

    return ListView(
      padding: const EdgeInsets.only(bottom: Space.xxl),
      children: [
        ScheduleStatusTile(quietHours: qh, schoolHours: sh, pushMode: urgentOnly ? 'urgent_only' : 'instant'),
        // ── Notifications ──────────────────────────────────────────────────
        const SectionHeader('NOTIFICATIONS'),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: Space.lg),
          child: AdaptiveSegments(
                child: SegmentedButton<String>(
            segments: const [
              ButtonSegment(value: 'instant', icon: Icon(Icons.notifications_active_outlined), label: Text('Every alert')),
              ButtonSegment(value: 'urgent_only', icon: Icon(Icons.priority_high), label: Text('Urgent only')),
            ],
            selected: {urgentOnly ? 'urgent_only' : 'instant'},
            showSelectedIcon: false,
            onSelectionChanged: (v) {
              selectFeedback();
              _set('push_mode', v.first);
            },
          ),
              ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(Space.lg, Space.sm, Space.lg, 0),
          child: Text(
            urgentOnly
                ? 'Only high-risk alerts (threats, sexual content, self-harm, a sender who keeps going) '
                    'notify you at once. Everything else is in the daily summary.'
                : 'Every alert notifies you, at most one per app every few minutes.',
            style: context.text.bodySmall?.copyWith(color: c.onSurfaceVariant),
          ),
        ),
        const SizedBox(height: Space.md),
        _Group(children: [
        SwitchListTile(
          secondary: IconBadge(Icons.summarize_outlined, color: c.primary),
          title: const Text('Daily summary'),
          subtitle: Text(urgentOnly ? 'Always on in urgent-only mode' : 'One notification a day instead of many'),
          value: urgentOnly || _draft['daily_digest'] == true,
          onChanged: urgentOnly ? null : (v) => _set('daily_digest', v),
        ),
        if (urgentOnly || _draft['daily_digest'] == true)
          _DropdownRow(
            leading: const SizedBox(width: 40),
            title: const Text('Summary time'),
            dropdown: DropdownButton<int>(
              value: _within((_draft['digest_hour'] as num?)?.toInt() ?? 19, 0, 23),
              items: [
                for (var h = 0; h < 24; h++)
                  DropdownMenuItem(value: h, child: Text('${h.toString().padLeft(2, '0')}:00')),
              ],
              onChanged: (v) => _set('digest_hour', v),
            ),
          ),
        if (_draft.containsKey('catchup_push'))
          SwitchListTile(
            secondary: IconBadge(Icons.wb_twilight_outlined, color: context.brand.accent),
            title: const Text('Catch-up when quiet time ends'),
            subtitle: const Text('One notification summing up what waited during quiet or school hours'),
            value: _draft['catchup_push'] != false,
            onChanged: (v) => _set('catchup_push', v),
          ),
        if (_draft.containsKey('health_alerts'))
          SwitchListTile(
            secondary: IconBadge(Icons.health_and_safety_outlined, color: context.brand.child),
            title: const Text('Tell me if protection stops'),
            subtitle: const Text('If notification access is turned off or a phone stops checking in'),
            value: _draft['health_alerts'] != false,
            onChanged: (v) => _set('health_alerts', v),
          ),
        ]),

        // ── Quiet hours ────────────────────────────────────────────────────
        const SectionHeader('QUIET HOURS'),
        _Group(children: [
        SwitchListTile(
          secondary: IconBadge(Icons.bedtime_outlined, color: c.primary),
          title: const Text('Quiet hours'),
          subtitle: const Text('No notifications at night. Urgent alerts still come through.'),
          value: qh['enabled'] == true,
          onChanged: (v) => _setIn('quiet_hours', 'enabled', v),
        ),
        if (qh['enabled'] == true)
          _TimeRange(
            start: qh['start'] as String? ?? '22:00',
            end: qh['end'] as String? ?? '07:00',
            onStart: () => _pickTime('quiet_hours', 'start'),
            onEnd: () => _pickTime('quiet_hours', 'end'),
          ),
        ]),

        // ── School hours ───────────────────────────────────────────────────
        if (s.hasSchoolHours) ...[
          const SectionHeader('SCHOOL HOURS'),
          _Group(children: [
          SwitchListTile(
            secondary: IconBadge(Icons.school_outlined, color: context.brand.child),
            title: const Text('School hours'),
            subtitle: const Text('Insights and summaries show what happens during school'),
            value: sh['enabled'] == true,
            onChanged: (v) => _setIn('school_hours', 'enabled', v),
          ),
          if (sh['enabled'] == true) ...[
            Padding(
              padding: const EdgeInsets.fromLTRB(Space.lg, 0, Space.lg, Space.sm),
              child: Wrap(
                spacing: Space.sm,
                runSpacing: Space.xs,
                children: [
                  for (var d = 0; d < 7; d++)
                    FilterChip(
                      label: Text(_weekdays[d]),
                      selected: shDays.contains(d),
                      onSelected: (on) {
                        selectFeedback();
                        final next = {...shDays};
                        on ? next.add(d) : next.remove(d);
                        if (next.isEmpty) return; // at least one day
                        _setIn('school_hours', 'days', (next.toList()..sort()));
                      },
                    ),
                ],
              ),
            ),
            _TimeRange(
              start: sh['start'] as String? ?? '08:00',
              end: sh['end'] as String? ?? '14:00',
              onStart: () => _pickTime('school_hours', 'start'),
              onEnd: () => _pickTime('school_hours', 'end'),
            ),
            SwitchListTile(
              secondary: const SizedBox(width: 40),
              title: const Text('Hold alerts until school ends'),
              subtitle: const Text('Non-urgent alerts wait for one catch-up after school. '
                  'Urgent ones always arrive at once.'),
              value: sh['hold_pushes'] == true,
              onChanged: (v) => _setIn('school_hours', 'hold_pushes', v),
            ),
          ],
          ]),
        ],

        // ── Sensitivity ────────────────────────────────────────────────────
        const SectionHeader('SENSITIVITY'),
        Padding(
          padding: const EdgeInsets.fromLTRB(Space.lg, 0, Space.lg, Space.sm),
          child: Text(
            'Low: only when the model is very sure. High: also borderline messages '
            '(shown in the app, never as a notification). Threats and self-harm can\'t be turned off.',
            style: context.text.bodySmall?.copyWith(color: c.onSurfaceVariant),
          ),
        ),
        _Group(children: [
        for (final cat in s.categories.where((x) => x != 'bullying'))
          _DropdownRow(
            leading: IconBadge(CategoryStyle.icon(cat), color: CategoryStyle.hue(cat), size: 36),
            title: Text(categoryName(cat)),
            dropdown: DropdownButton<String>(
              value: _levels.contains(sens[cat]) ? sens[cat] as String : 'normal',
              items: [
                for (final lv in _levels)
                  if (lv != 'off' || !s.cannotBeOff.contains(cat))
                    DropdownMenuItem(value: lv, child: Text(lv[0].toUpperCase() + lv.substring(1))),
              ],
              onChanged: (v) => setState(() {
                final m = Map<String, dynamic>.from(sens);
                m[cat] = v;
                _draft['sensitivity'] = m;
              }),
            ),
          ),
        ]),

        // ── Apps ───────────────────────────────────────────────────────────
        const SectionHeader('APPS TO CHECK'),
        _Group(children: [
        SwitchListTile(
          secondary: IconBadge(Icons.apps, color: c.primary),
          title: const Text('All supported chat apps'),
          subtitle: const Text('Switched-off apps are never read: their messages stay on the phone'),
          value: apps.isEmpty,
          onChanged: (all) => _set('monitored_apps', all ? <String>[] : List<String>.from(s.appNames)),
        ),
        if (apps.isNotEmpty)
          Padding(
            padding: const EdgeInsets.fromLTRB(Space.lg, 0, Space.lg, Space.md),
            child: Wrap(
              spacing: Space.sm,
              runSpacing: Space.xs,
              children: [
                for (final name in {...s.appNames, ...apps})
                  FilterChip(
                    label: Text(name),
                    selected: apps.any((a) => a.toLowerCase() == name.toLowerCase()),
                    onSelected: (on) {
                      selectFeedback();
                      final next = [...apps]..removeWhere((a) => a.toLowerCase() == name.toLowerCase());
                      if (on) next.add(name);
                      if (next.isEmpty) return; // "none" is not a choice; use "all" or pick some
                      _set('monitored_apps', next);
                    },
                  ),
              ],
            ),
          ),
        ]),

        // ── Check-ins and data ─────────────────────────────────────────────
        const SectionHeader('CHECK-INS & DATA'),
        _Group(children: [
        SwitchListTile(
          secondary: IconBadge(Icons.waving_hand_outlined, color: context.brand.child),
          title: const Text('Check-ins'),
          subtitle: const Text('Send your child a gentle "how are you?"'),
          value: _draft['checkins_enabled'] != false,
          onChanged: (v) => _set('checkins_enabled', v),
        ),
        ListTile(
          leading: IconBadge(Icons.auto_delete_outlined, color: c.onSurfaceVariant),
          title: const Text('Keep alerts for'),
          subtitle: Slider(
            value: retention.toDouble(),
            min: 1,
            max: maxDays.toDouble(),
            divisions: maxDays > 1 ? maxDays - 1 : null,
            label: '$retention days',
            onChanged: (v) => _set('retention_days', v.round()),
          ),
          trailing: Text('$retention d', style: context.text.labelLarge),
        ),
        ]),
        Padding(
          padding: const EdgeInsets.fromLTRB(Space.lg, Space.sm, Space.lg, 0),
          child: Text(
            'Older alerts, messages and check-ins are deleted automatically. '
            'The server never keeps them longer than $maxDays days.',
            style: context.text.bodySmall?.copyWith(color: c.onSurfaceVariant),
          ),
        ),
      ],
    );
  }
}

class _TimeRange extends StatelessWidget {
  const _TimeRange({required this.start, required this.end, required this.onStart, required this.onEnd});
  final String start;
  final String end;
  final VoidCallback onStart;
  final VoidCallback onEnd;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(Space.lg, 0, Space.lg, Space.md),
      child: Row(
        children: [
          Expanded(
            child: OutlinedButton.icon(
              onPressed: onStart,
              style: OutlinedButton.styleFrom(
                padding: const EdgeInsets.symmetric(horizontal: Space.md),
              ),
              icon: const Icon(Icons.schedule, size: 18),
              label: Text('From $start'),
            ),
          ),
          const SizedBox(width: Space.md),
          Expanded(
            child: OutlinedButton.icon(
              onPressed: onEnd,
              style: OutlinedButton.styleFrom(
                padding: const EdgeInsets.symmetric(horizontal: Space.md),
              ),
              icon: const Icon(Icons.schedule, size: 18),
              label: Text('To $end'),
            ),
          ),
        ],
      ),
    );
  }
}

/// A settings section: rows inside one rounded card. Rows that appear or
/// disappear (e.g. the time range under a switch) animate the card's height.
class _Group extends StatelessWidget {
  const _Group({required this.children});
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: Space.lg),
      child: Card(
        child: AnimatedSize(
          duration: Motion.of(context, Motion.medium),
          curve: Motion.curve,
          alignment: Alignment.topCenter,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: children,
          ),
        ),
      ),
    );
  }
}

/// Title + dropdown row. Unlike ListTile.trailing, the dropdown can never
/// take the whole width: with large text the title wraps and, if needed,
/// the dropdown moves under it.
class _DropdownRow extends StatelessWidget {
  const _DropdownRow({required this.leading, required this.title, required this.dropdown});
  final Widget leading;
  final Widget title;
  final Widget dropdown;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(Space.lg, Space.xs, Space.md, Space.xs),
      child: Row(
        children: [
          leading,
          const SizedBox(width: Space.lg),
          Expanded(
            child: Wrap(
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: Space.sm,
              children: [
                DefaultTextStyle.merge(style: context.text.titleSmall, child: title),
                dropdown,
              ],
            ),
          ),
        ],
      ),
    );
  }
}
