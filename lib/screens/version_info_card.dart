import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../app_version.dart';
import '../services/api_service.dart';
import '../services/diagnostics.dart';
import '../services/protection_channel.dart';
import '../services/server_features.dart';
import '../services/session.dart';
import '../theme/app_theme.dart';
import '../widgets/common.dart';

/// App version, server version (from the server's API description) and
/// whether the detection model is ready (GET /health). For About & privacy.
class VersionInfoCard extends StatefulWidget {
  const VersionInfoCard({super.key});

  @override
  State<VersionInfoCard> createState() => _VersionInfoCardState();
}

class _VersionInfoCardState extends State<VersionInfoCard> {
  bool? _modelReady; // null = unknown (offline / checking)
  bool _checked = false;

  @override
  void initState() {
    super.initState();
    _check();
  }

  Future<void> _check() async {
    try {
      final h = await ApiService.health();
      if (!mounted) return;
      setState(() {
        _modelReady = h['model_ready'] == true;
        _checked = true;
      });
    } on ApiException {
      if (mounted) setState(() => _checked = true);
    }
  }

  /// Versions and protection flags only: no messages, names, emails or keys.
  Future<void> _copy() async {
    final status = await ProtectionChannel.status();
    final linked = Session.role == 'child' ? await Session.familyId() != null : null;
    final text = buildDiagnostics(
      appVersion: appVersionLabel(),
      serverVersion: ServerFeatures.serverVersion,
      modelStatus: modelStatusLabel(checked: _checked, ready: _modelReady),
      role: Session.role,
      status: status,
      linked: linked,
      now: DateTime.now(),
    );
    await Clipboard.setData(ClipboardData(text: text));
    if (mounted) {
      showSnack(context, 'Diagnostics copied. They contain no messages, names or passwords.');
    }
  }

  @override
  Widget build(BuildContext context) {
    final server = ServerFeatures.serverVersion;
    final model = modelStatusLabel(checked: _checked, ready: _modelReady);
    return Padding(
      padding: const EdgeInsets.fromLTRB(Space.lg, Space.lg, Space.lg, 0),
      child: Card(
        child: Column(
          children: [
            ListTile(
              dense: true,
              leading: const Icon(Icons.phone_android),
              title: const Text('App version'),
              subtitle: Text(appVersionLabel()),
            ),
            ListTile(
              dense: true,
              leading: const Icon(Icons.dns_outlined),
              title: const Text('Server version'),
              subtitle: Text(server ?? 'Not known yet'),
            ),
            ListTile(
              dense: true,
              leading: const Icon(Icons.psychology_outlined),
              title: const Text('Detection model'),
              subtitle: Text(model),
            ),
            const Divider(height: 1),
            ListTile(
              dense: true,
              leading: const Icon(Icons.copy_all_outlined),
              title: const Text('Copy diagnostics'),
              subtitle: const Text('For a bug report: versions and protection status. '
                  'No messages, names or passwords.'),
              onTap: _copy,
            ),
          ],
        ),
      ),
    );
  }
}
