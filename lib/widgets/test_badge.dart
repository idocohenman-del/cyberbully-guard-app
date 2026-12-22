import 'package:flutter/material.dart';

import '../theme/app_theme.dart';

/// Pill shown instead of the severity on alerts from the child's
/// "Test protection" button.
class TestBadge extends StatelessWidget {
  const TestBadge({super.key});

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Semantics(
      label: 'Test alert',
      excludeSemantics: true,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: Space.sm, vertical: Space.xxs),
        decoration: BoxDecoration(color: c.tertiaryContainer, borderRadius: Radii.chip),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.science_outlined, size: 14, color: c.onTertiaryContainer),
            const SizedBox(width: Space.xs),
            Text('TEST',
                style: context.text.labelSmall
                    ?.copyWith(color: c.onTertiaryContainer, fontWeight: FontWeight.w700)),
          ],
        ),
      ),
    );
  }
}
