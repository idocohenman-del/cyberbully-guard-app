import 'package:flutter/material.dart';

import '../../services/offline_cache.dart';
import '../../theme/app_theme.dart';
import '../../widgets/common.dart';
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
        final c = context.colors;
        return AnimatedSize(
          duration: Motion.of(context, Motion.medium),
          curve: Motion.curve,
          child: at == null
              ? const SizedBox(width: double.infinity)
              : Padding(
          padding: const EdgeInsets.fromLTRB(Space.lg, Space.md, Space.lg, 0),
          child: Material(
            color: c.surfaceContainerHigh,
            borderRadius: Radii.field,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(Space.md, Space.xs, Space.xs, Space.xs),
              child: Row(
                children: [
                  IconBadge(Icons.cloud_off_outlined, color: c.onSurfaceVariant, size: 32),
                  const SizedBox(width: Space.md),
                  Expanded(
                    child: Text(
                      'Offline. Showing what was saved ${savedAgo(at)}.',
                      style: context.text.bodyMedium,
                    ),
                  ),
                  TextButton.icon(
                    onPressed: controller.loading
                        ? null
                        : () {
                            tapFeedback();
                            controller.refresh();
                          },
                    icon: const Icon(Icons.refresh_rounded, size: 18),
                    label: const Text('Retry'),
                  ),
                ],
              ),
            ),
          ),
        ),
        );
      },
    );
  }
}
