import 'package:flutter/material.dart';

import '../app_version.dart';
import '../services/api_service.dart';
import '../services/server_features.dart';
import '../theme/app_theme.dart';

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

  @override
  Widget build(BuildContext context) {
    final server = ServerFeatures.serverVersion;
    final model = !_checked
        ? 'Checking...'
        : _modelReady == null
            ? 'Can\'t reach the server'
            : (_modelReady! ? 'Ready' : 'Starting up');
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
          ],
        ),
      ),
    );
  }
}
