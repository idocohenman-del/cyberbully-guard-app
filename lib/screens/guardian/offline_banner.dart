import 'package:flutter/material.dart';

import '../../services/offline_cache.dart';
import '../../theme/app_theme.dart';
import 'alerts_controller.dart';

/// Slim banner while the guardian sees the offline copy (no connection or
/// the server is waking up). Tapping "Retry" reloads.
class OfflineBanner extends StatelessWidget {
  const OfflineBanner({super.key, required this.controller});
  final AlertsController controller;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: controller,
      builder: (context, _) {
        final at = controller.offlineSavedAt;
        if (at == null) return const SizedBox.shrink();
        final c = context.colors;
        return Padding(
          padding: const EdgeInsets.fromLTRB(Space.lg, Space.md, Space.lg, 0),
          child: Material(
            color: c.surfaceContainerHighest,
            borderRadius: Radii.card,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: Space.md, vertical: Space.sm),
              child: Row(
                children: [
                  Icon(Icons.cloud_off_outlined, color: c.onSurfaceVariant, size: 20),
                  const SizedBox(width: Space.md),
                  Expanded(
                    child: Text(
                      'Offline. Showing what was saved ${savedAgo(at)}.',
                      style: context.text.bodyMedium,
                    ),
                  ),
                  TextButton(
                    onPressed: controller.loading ? null : controller.refresh,
                    child: const Text('Retry'),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}
