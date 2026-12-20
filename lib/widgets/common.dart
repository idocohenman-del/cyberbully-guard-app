import 'package:flutter/material.dart';

import '../models/alert.dart';
import '../theme/app_theme.dart';

// ── Loading / empty / error states ───────────────────────────────────────────

class LoadingView extends StatelessWidget {
  const LoadingView({super.key, this.message});
  final String? message;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Semantics(
        label: message ?? 'Loading',
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const CircularProgressIndicator(),
            if (message != null) ...[
              const SizedBox(height: Space.lg),
              Text(message!, style: context.text.bodyMedium, textAlign: TextAlign.center),
            ],
          ],
        ),
      ),
    );
  }
}

/// Centered icon + title + body + optional action. Scrollable so it works
/// inside a RefreshIndicator (pull-to-refresh needs a scrollable child).
class MessageView extends StatelessWidget {
  const MessageView({
    super.key,
    required this.icon,
    required this.title,
    this.body,
    this.action,
    this.iconColor,
  });

  final IconData icon;
  final String title;
  final String? body;
  final Widget? action;
  final Color? iconColor;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, box) => SingleChildScrollView(
        physics: const AlwaysScrollableScrollPhysics(),
        child: ConstrainedBox(
          constraints: BoxConstraints(minHeight: box.maxHeight),
          child: Padding(
            padding: const EdgeInsets.all(Space.xl),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(icon, size: 64, color: iconColor ?? context.colors.outline),
                const SizedBox(height: Space.lg),
                Text(title, style: context.text.titleLarge, textAlign: TextAlign.center),
                if (body != null) ...[
                  const SizedBox(height: Space.sm),
                  Text(
                    body!,
                    style: context.text.bodyMedium
                        ?.copyWith(color: context.colors.onSurfaceVariant),
                    textAlign: TextAlign.center,
                  ),
                ],
                if (action != null) ...[const SizedBox(height: Space.xl), action!],
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class ErrorView extends StatelessWidget {
  const ErrorView({super.key, required this.message, required this.onRetry});
  final String message;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) => MessageView(
        icon: Icons.cloud_off_outlined,
        iconColor: context.colors.error,
        title: 'Something went wrong',
        body: message,
        action: SizedBox(
          width: 200,
          child: FilledButton.icon(
            onPressed: onRetry,
            icon: const Icon(Icons.refresh),
            label: const Text('Try again'),
          ),
        ),
      );
}

// ── Severity / category chips ────────────────────────────────────────────────

/// Filled pill: icon + label, never colour alone.
class SeverityChip extends StatelessWidget {
  const SeverityChip(this.severity, {super.key, this.repeated = false, this.dense = false});
  final Severity severity;
  final bool repeated;
  final bool dense;

  @override
  Widget build(BuildContext context) {
    final bg = context.severity.of(severity);
    final fg = context.severity.onFill(severity);
    final label = '${severity.label}${repeated ? ' · repeated' : ''}';
    return Semantics(
      label: '${severity.label} severity${repeated ? ', repeated sender' : ''}',
      excludeSemantics: true,
      child: Container(
        padding: EdgeInsets.symmetric(horizontal: dense ? Space.sm : Space.md, vertical: dense ? 2 : 6),
        decoration: BoxDecoration(color: bg, borderRadius: Radii.chip),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(severity.icon, size: dense ? 12 : 16, color: fg),
            const SizedBox(width: Space.xs),
            Text(
              label,
              style: (dense ? context.text.labelSmall : context.text.labelLarge)
                  ?.copyWith(color: fg, fontWeight: FontWeight.w700),
            ),
          ],
        ),
      ),
    );
  }
}

class CategoryChip extends StatelessWidget {
  const CategoryChip(this.category, {super.key, this.dense = false});
  final String category;
  final bool dense;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: EdgeInsets.symmetric(horizontal: dense ? Space.sm : Space.md, vertical: dense ? 2 : 6),
      decoration: BoxDecoration(
        color: context.colors.secondaryContainer,
        borderRadius: Radii.chip,
      ),
      child: Text(
        categoryName(category),
        style: (dense ? context.text.labelSmall : context.text.labelLarge)
            ?.copyWith(color: context.colors.onSecondaryContainer),
      ),
    );
  }
}

class SectionHeader extends StatelessWidget {
  const SectionHeader(this.title, {super.key, this.trailing});
  final String title;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(Space.lg, Space.xl, Space.lg, Space.sm),
      child: Row(
        children: [
          Expanded(
            child: Semantics(
              header: true,
              child: Text(
                title,
                style: context.text.titleSmall?.copyWith(
                  color: context.colors.onSurfaceVariant,
                  letterSpacing: 0.4,
                ),
              ),
            ),
          ),
          if (trailing != null) trailing!,
        ],
      ),
    );
  }
}

// ── Formatting helpers ───────────────────────────────────────────────────────

String relativeTime(DateTime t, {DateTime? now}) {
  final n = now ?? DateTime.now();
  final d = n.difference(t);
  if (d.isNegative || d.inSeconds < 60) return 'just now';
  if (d.inMinutes < 60) return '${d.inMinutes} min ago';
  if (d.inHours < 24) return '${d.inHours} h ago';
  if (d.inDays == 1) return 'yesterday';
  if (d.inDays < 7) return '${d.inDays} days ago';
  return '${t.day}/${t.month}/${t.year}';
}

void showSnack(BuildContext context, String message, {SnackBarAction? action}) {
  final m = ScaffoldMessenger.maybeOf(context);
  if (m == null) return;
  m
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(message), action: action));
}
