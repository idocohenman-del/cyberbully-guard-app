import 'package:flutter/material.dart';

import '../../models/family.dart';
import '../../services/api_service.dart';
import '../../theme/app_theme.dart';
import '../../widgets/common.dart';
import 'protection_timeline_screen.dart';

/// Every child phone paired with the family, with its protection health
/// (from the phone's 6-hourly check-in) and a way to remove a lost phone.
class DevicesScreen extends StatefulWidget {
  const DevicesScreen({super.key});

  @override
  State<DevicesScreen> createState() => _DevicesScreenState();
}

class _DevicesScreenState extends State<DevicesScreen> {
  List<ChildDevice>? _devices;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _error = null);
    try {
      final d = await ApiService.getDevices();
      if (mounted) setState(() => _devices = d);
    } on ApiException catch (e) {
      if (mounted) setState(() => _error = e.message);
    }
  }

  Future<void> _revoke(ChildDevice d) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        icon: const Icon(Icons.phonelink_erase_outlined),
        title: Text('Remove ${d.childName}\'s ${d.name}?'),
        content: const Text('Use this for a lost, sold or replaced phone. It stops sending at once. '
            'To protect a new phone, your child signs in on it again.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
          FilledButton.tonal(onPressed: () => Navigator.pop(ctx, true), child: const Text('Remove')),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    try {
      await ApiService.revokeDevice(d.id);
      if (!mounted) return;
      showSnack(context, 'Phone removed');
      await _load();
    } on ApiException catch (e) {
      if (mounted) showSnack(context, e.message);
    }
  }

  @override
  Widget build(BuildContext context) {
    final list = _devices;
    return Scaffold(
      appBar: AppBar(title: const Text('Children\'s phones'), actions: [IconButton(tooltip: 'Protection history', icon: const Icon(Icons.history), onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const ProtectionTimelineScreen())))]),
      body: _error != null
          ? ErrorView(message: _error!, onRetry: _load)
          : list == null
              ? const LoadingView()
              : RefreshIndicator(
                  onRefresh: _load,
                  child: list.isEmpty
                      ? const MessageView(
                          icon: Icons.phone_android,
                          title: 'No phones yet',
                          body: 'A phone appears here once your child signs in on it and joins the family.',
                        )
                      : ListView(
                          padding: const EdgeInsets.all(Space.lg),
                          children: [
                            for (final d in list) _DeviceCard(device: d, onRevoke: () => _revoke(d)),
                            const SizedBox(height: Space.lg),
                            Text(
                              'Phones report only on/off health: notification access, battery '
                              'setting and how many messages wait for internet. Never messages.',
                              style: context.text.bodySmall
                                  ?.copyWith(color: context.colors.onSurfaceVariant),
                            ),
                          ],
                        ),
                ),
    );
  }
}

class ProtectionBadge extends StatelessWidget {
  const ProtectionBadge(this.protection, {super.key});
  final Protection protection;

  @override
  Widget build(BuildContext context) {
    final (IconData icon, Color color) = switch (protection.state) {
      'on' => (Icons.verified_user, context.brand.success),
      'attention' => (Icons.shield_outlined, context.severity.medium),
      'off' || 'silent' => (Icons.gpp_maybe_outlined, context.colors.error),
      _ => (Icons.hourglass_empty, context.colors.onSurfaceVariant),
    };
    return Semantics(
      label: protection.label,
      excludeSemantics: true,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 18, color: color),
          const SizedBox(width: Space.xs),
          Text(protection.label, style: context.text.labelLarge?.copyWith(color: color)),
        ],
      ),
    );
  }
}

class _DeviceCard extends StatelessWidget {
  const _DeviceCard({required this.device, required this.onRevoke});
  final ChildDevice device;
  final VoidCallback onRevoke;

  @override
  Widget build(BuildContext context) {
    final d = device;
    final c = context.colors;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(Space.lg),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(Icons.phone_android, color: context.brand.child),
                const SizedBox(width: Space.sm),
                Expanded(
                  child: Text('${d.childName} · ${d.name}', style: context.text.titleMedium),
                ),
                IconButton(
                  tooltip: 'Remove this phone',
                  icon: const Icon(Icons.phonelink_erase_outlined),
                  onPressed: onRevoke,
                ),
              ],
            ),
            ProtectionBadge(d.protection),
            for (final r in d.protection.reasons)
              Padding(
                padding: const EdgeInsets.only(top: Space.xs),
                child: Text('• $r', style: context.text.bodySmall),
              ),
            const SizedBox(height: Space.sm),
            Text(
              [
                if (d.lastHeartbeatAt != null) 'Checked in ${relativeTime(d.lastHeartbeatAt!)}',
                if (d.createdAt != null && d.paired) 'Paired ${relativeTime(d.createdAt!)}',
                if (!d.paired) 'Older app version: update it for uninterrupted protection',
                if (d.appVersion != null) 'App ${d.appVersion}',
              ].join(' · '),
              style: context.text.bodySmall?.copyWith(color: c.onSurfaceVariant),
            ),
          ],
        ),
      ),
    );
  }
}
