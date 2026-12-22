import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../models/family.dart';
import '../../services/api_service.dart';
import '../../services/protection_history.dart';
import '../../services/server_features.dart';
import '../../theme/app_theme.dart';
import '../../widgets/common.dart';

/// Protection health over time for one child (or all, when [childId] is
/// null): the phones right now (GET /family/devices), then each change of
/// state this app has seen, newest first. States only, no messages.
class ProtectionTimelineScreen extends StatefulWidget {
  const ProtectionTimelineScreen({super.key, this.childId, this.childName});
  final String? childId;
  final String? childName;

  @override
  State<ProtectionTimelineScreen> createState() => _ProtectionTimelineScreenState();
}

class _ProtectionTimelineScreenState extends State<ProtectionTimelineScreen> {
  List<ChildDevice>? _devices;
  List<ProtectionEvent> _history = const [];
  String? _error;
  String? _childId;

  @override
  void initState() {
    super.initState();
    _childId = widget.childId;
    _load();
  }

  Future<void> _load() async {
    setState(() => _error = null);
    final h = await ProtectionHistory.load();
    if (mounted) setState(() => _history = h);
    if (!ServerFeatures.has(ServerFeatures.devices)) {
      if (mounted) setState(() => _devices = const []);
      return;
    }
    try {
      final d = await ApiService.getDevices();
      if (mounted) setState(() => _devices = d);
    } on ApiException catch (e) {
      if (mounted) setState(() => _error = e.message);
    }
  }

  /// child id -> name, from the phones list (so the screen works on its own).
  Map<String, String> get _names => {
        for (final d in _devices ?? const <ChildDevice>[]) d.childId: d.childName,
        if (widget.childId != null) widget.childId!: widget.childName ?? 'Child',
      };

  @override
  Widget build(BuildContext context) {
    final names = _names;
    final devices = (_devices ?? const <ChildDevice>[])
        .where((d) => _childId == null || d.childId == _childId)
        .toList();
    final events = (_childId == null
            ? _history.reversed.toList()
            : ProtectionHistory.forChild(_history, _childId!))
        .toList();
    final title = _childId == null
        ? 'Protection history'
        : '${names[_childId] ?? widget.childName ?? 'Child'}: protection';

    return Scaffold(
      appBar: AppBar(title: Text(title)),
      body: ReadableWidth(child: RefreshIndicator(
        onRefresh: _load,
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.only(bottom: Space.xxl),
          children: [
            if (widget.childId == null && names.length > 1)
              SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.symmetric(horizontal: Space.lg, vertical: Space.sm),
                child: Row(
                  children: [
                    Padding(
                      padding: const EdgeInsets.only(right: Space.sm),
                      child: ChoiceChip(
                        label: const Text('Everyone'),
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
                          label: Text(e.value),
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
            const SectionHeader('PHONES NOW'),
            if (_error != null)
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: Space.lg),
                child: TonalBanner(
                  icon: Icons.cloud_off_outlined,
                  text: _error!,
                  color: context.colors.errorContainer,
                  onColor: context.colors.onErrorContainer,
                  action: TextButton(onPressed: _load, child: const Text('Retry')),
                ),
              )
            else if (_devices == null)
              const Shimmer(child: Column(children: [SkeletonCard(), SkeletonCard()]))
            else if (devices.isEmpty)
              SettingsGroup(
                children: [
                  ListTile(
                    leading: IconBadge(Icons.phonelink_off, color: context.colors.onSurfaceVariant),
                    title: const Text('No paired phone'),
                    subtitle: const Text('The child signs in on their phone and joins the family.'),
                  ),
                ],
              )
            else
              FadeSlideIn(
                child: SettingsGroup(
                  children: [
                    for (final d in devices) _DeviceTile(d: d, showChild: _childId == null),
                  ],
                ),
              ),
            const SectionHeader('CHANGES'),
            if (events.isEmpty)
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: Space.lg),
                child: Card(
                  child: Padding(
                    padding: const EdgeInsets.all(Space.xl),
                    child: FadeSlideIn(
                      child: Column(
                        children: [
                          EmptyArt(
                            icon: Icons.timeline,
                            badgeIcon: Icons.verified_user_outlined,
                            color: context.brand.child,
                            size: 112,
                          ),
                          const SizedBox(height: Space.lg),
                          Text('No changes recorded yet',
                              style: context.text.titleMedium, textAlign: TextAlign.center),
                          const SizedBox(height: Space.xs),
                          Text(
                            'Each time you open the app it notes whether protection was on. '
                            'Changes appear here.',
                            textAlign: TextAlign.center,
                            style: context.text.bodyMedium
                                ?.copyWith(color: context.colors.onSurfaceVariant),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              )
            else
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: Space.lg),
                child: Card(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: Space.sm),
                    child: Column(
                      children: [
                        for (var i = 0; i < events.length; i++)
                          FadeSlideIn(
                            index: i,
                            child: _EventTile(
                              e: events[i],
                              name: _childId == null
                                  ? (names[events[i].childId] ?? 'Child')
                                  : null,
                              first: i == 0,
                              last: i == events.length - 1,
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
              ),
            Padding(
              padding: const EdgeInsets.all(Space.lg),
              child: Text(
                'History is kept on this phone for 30 days and only shows what this app saw '
                'when it was opened.',
                textAlign: TextAlign.center,
                style: context.text.bodySmall?.copyWith(color: context.colors.onSurfaceVariant),
              ),
            ),
          ],
        ),
      )),
    );
  }
}

(IconData, Color, String) _stateLook(BuildContext context, String state) => switch (state) {
      'on' => (Icons.verified_user, context.severity.safe, 'Protected'),
      'attention' => (Icons.info_outline, context.severity.low, 'Protected, could be better'),
      'off' => (Icons.shield_outlined, context.severity.high, 'Protection off'),
      'silent' => (Icons.portable_wifi_off, context.severity.medium, 'Not checking in'),
      _ => (Icons.help_outline, context.colors.outline, 'Waiting for the phone'),
    };

class _DeviceTile extends StatelessWidget {
  const _DeviceTile({required this.d, required this.showChild});
  final ChildDevice d;
  final bool showChild;

  @override
  Widget build(BuildContext context) {
    final (icon, color, _) = _stateLook(context, d.protection.state);
    final seen = d.lastHeartbeatAt;
    return ListTile(
      contentPadding: const EdgeInsets.symmetric(horizontal: Space.lg, vertical: Space.xs),
      leading: IconBadge(icon, color: color),
      title: Text(showChild ? '${d.childName} · ${d.name}' : d.name),
      subtitle: Text([
        d.protection.label,
        if (d.protection.reasons.isNotEmpty) d.protection.reasons.first,
        '${seen == null ? 'Hasn\'t checked in yet' : 'Checked in ${relativeTime(seen)}'}'
            '${d.androidLabel == null ? '' : ' · ${d.androidLabel}'}',
      ].join('\n')),
      isThreeLine: true,
    );
  }
}

class _EventTile extends StatelessWidget {
  const _EventTile({required this.e, required this.name, required this.last, this.first = false});
  final ProtectionEvent e;
  final String? name;
  final bool last;
  final bool first;

  @override
  Widget build(BuildContext context) {
    final (icon, color, label) = _stateLook(context, e.state);
    final when = DateFormat('EEE d MMM, HH:mm').format(e.at);
    return IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SizedBox(
            width: 64,
            child: Column(
              children: [
                Container(
                  width: 2,
                  height: Space.md,
                  color: first ? Colors.transparent : context.colors.outlineVariant,
                ),
                Container(
                  width: 32,
                  height: 32,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: color.withValues(alpha: context.isDark ? 0.22 : 0.14),
                    border: Border.all(color: color.withValues(alpha: 0.5), width: 1.5),
                  ),
                  child: Icon(icon, color: context.readable(color), size: 18),
                ),
                Expanded(
                  child: Container(
                    width: 2,
                    color: last ? Colors.transparent : context.colors.outlineVariant,
                  ),
                ),
              ],
            ),
          ),
          Expanded(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(0, Space.md, Space.lg, Space.md),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(name == null ? label : '$name: $label', style: context.text.titleSmall),
                  const SizedBox(height: Space.xxs),
                  Text(when,
                      style: context.text.bodySmall
                          ?.copyWith(color: context.colors.onSurfaceVariant)),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
