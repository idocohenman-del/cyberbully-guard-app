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
      body: RefreshIndicator(
        onRefresh: _load,
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.only(bottom: Space.xxl),
          children: [
            if (widget.childId == null && names.length > 1)
              SizedBox(
                height: 56,
                child: ListView(
                  scrollDirection: Axis.horizontal,
                  padding: const EdgeInsets.symmetric(horizontal: Space.md, vertical: Space.sm),
                  children: [
                    Padding(
                      padding: const EdgeInsets.only(right: Space.sm),
                      child: ChoiceChip(
                        label: const Text('Everyone'),
                        selected: _childId == null,
                        onSelected: (_) => setState(() => _childId = null),
                      ),
                    ),
                    for (final e in names.entries)
                      Padding(
                        padding: const EdgeInsets.only(right: Space.sm),
                        child: ChoiceChip(
                          label: Text(e.value),
                          selected: _childId == e.key,
                          onSelected: (_) => setState(() => _childId = e.key),
                        ),
                      ),
                  ],
                ),
              ),
            const SectionHeader('PHONES NOW'),
            if (_error != null)
              ListTile(
                leading: Icon(Icons.cloud_off_outlined, color: context.colors.error),
                title: Text(_error!),
                trailing: TextButton(onPressed: _load, child: const Text('Retry')),
              )
            else if (_devices == null)
              const Padding(padding: EdgeInsets.all(Space.xl), child: LoadingView())
            else if (devices.isEmpty)
              const ListTile(
                leading: Icon(Icons.phonelink_off),
                title: Text('No paired phone'),
                subtitle: Text('The child signs in on their phone and joins the family.'),
              )
            else
              for (final d in devices) _DeviceTile(d: d, showChild: _childId == null),
            const SectionHeader('CHANGES'),
            if (events.isEmpty)
              const ListTile(
                leading: Icon(Icons.history),
                title: Text('No changes recorded yet'),
                subtitle: Text('Each time you open the app it notes whether protection was on. '
                    'Changes appear here.'),
              )
            else
              for (var i = 0; i < events.length; i++)
                _EventTile(
                  e: events[i],
                  name: _childId == null ? (names[events[i].childId] ?? 'Child') : null,
                  last: i == events.length - 1,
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
      ),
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
      leading: Icon(icon, color: color),
      title: Text(showChild ? '${d.childName} · ${d.name}' : d.name),
      subtitle: Text([
        d.protection.label,
        if (d.protection.reasons.isNotEmpty) d.protection.reasons.first,
        seen == null ? 'Hasn\'t checked in yet' : 'Checked in ${relativeTime(seen)}',
      ].join('\n')),
      isThreeLine: true,
    );
  }
}

class _EventTile extends StatelessWidget {
  const _EventTile({required this.e, required this.name, required this.last});
  final ProtectionEvent e;
  final String? name;
  final bool last;

  @override
  Widget build(BuildContext context) {
    final (icon, color, label) = _stateLook(context, e.state);
    final when = DateFormat('EEE d MMM, HH:mm').format(e.at);
    return IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SizedBox(
            width: 56,
            child: Column(
              children: [
                const SizedBox(height: Space.md),
                Icon(icon, color: color, size: 22),
                if (!last)
                  Expanded(
                    child: Container(width: 2, color: context.colors.outlineVariant),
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
                  Text(name == null ? label : '$name: $label', style: context.text.bodyLarge),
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
