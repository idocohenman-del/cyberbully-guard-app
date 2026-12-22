import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../app_version.dart';
import '../services/api_service.dart';
import '../services/diagnostics.dart';
import '../services/native_actions.dart';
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
  Future<String> _diagnostics() async {
    final status = await ProtectionChannel.status();
    final linked = Session.role == 'child' ? await Session.familyId() != null : null;
    return buildDiagnostics(
      appVersion: appVersionLabel(),
      serverVersion: ServerFeatures.serverVersion,
      modelStatus: modelStatusLabel(checked: _checked, ready: _modelReady),
      role: Session.role,
      status: status,
      linked: linked,
      now: DateTime.now(),
    );
  }

  Future<void> _copy() async {
    final text = await _diagnostics();
    await Clipboard.setData(ClipboardData(text: text));
    if (mounted) {
      showSnack(context, 'Diagnostics copied. They contain no messages, names or passwords.');
    }
  }

  /// Android share sheet (mail, WhatsApp...) with the same text; the person
  /// picks who gets it. Falls back to copying.
  Future<void> _share() async {
    final text = await _diagnostics();
    final ok = await NativeActions.shareText(text, subject: 'CyberBully Guard diagnostics');
    if (!ok) await _copy();
  }

  @override
  Widget build(BuildContext context) {
    final server = ServerFeatures.serverVersion;
    final model = modelStatusLabel(checked: _checked, ready: _modelReady);
    final c = context.colors;
    final (Color modelColor, IconData modelIcon) = !_checked
        ? (c.outline, Icons.hourglass_empty)
        : _modelReady == true
            ? (context.severity.safe, Icons.check_circle_outline_rounded)
            : (context.severity.medium, Icons.info_outline);
    return Padding(
      padding: const EdgeInsets.fromLTRB(Space.lg, Space.lg, Space.lg, 0),
      child: Card(
        child: Column(
          children: [
            ListTile(
              leading: IconBadge(Icons.phone_android, color: c.primary),
              title: const Text('App version'),
              subtitle: Text(appVersionLabel()),
            ),
            const Divider(indent: 72),
            ListTile(
              leading: IconBadge(Icons.dns_outlined, color: context.brand.accent),
              title: const Text('Server version'),
              subtitle: Text(server ?? 'Not known yet'),
            ),
            const Divider(indent: 72),
            ListTile(
              leading: IconBadge(Icons.psychology_outlined, color: context.brand.child),
              title: const Text('Detection model'),
              // Status colour is never the only signal: the text says it too.
              subtitle: Row(
                children: [
                  Icon(modelIcon, size: 14, color: context.readable(modelColor)),
                  const SizedBox(width: Space.xs),
                  Expanded(child: Text(model)),
                ],
              ),
            ),
            const Divider(),
            ListTile(
              leading: IconBadge(Icons.copy_all_outlined, color: c.onSurfaceVariant),
              title: const Text('Copy diagnostics'),
              subtitle: const Text('For a bug report: versions and protection status. '
                  'No messages, names or passwords.'),
              trailing: Icon(Icons.content_copy_rounded, size: 18, color: c.onSurfaceVariant),
              onTap: () {
                tapFeedback();
                _copy();
              },
            ),
            ListTile(
              dense: true,
              leading: const Icon(Icons.share_outlined),
              title: const Text('Send to support'),
              subtitle: const Text('Share the same report by mail or chat. You choose who gets it.'),
              onTap: _share,
            ),
          ],
        ),
      ),
    );
  }
}
