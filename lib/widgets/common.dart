import 'package:flutter/material.dart';

import '../models/alert.dart';
import '../theme/app_theme.dart';
import 'ui.dart';

export 'ui.dart';

// ── Loading / empty / error states ───────────────────────────────────────────

/// Full-area loading state: a shimmering skeleton of the content to come
/// (feels faster than a bare spinner). [layout] picks the skeleton shape.
class LoadingView extends StatelessWidget {
  const LoadingView({super.key, this.message, this.layout = SkeletonLayout.list});
  final String? message;
  final SkeletonLayout layout;

  @override
  Widget build(BuildContext context) => SkeletonView(layout: layout, message: message);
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
    final tint = iconColor ?? context.colors.primary;
    return LayoutBuilder(
      builder: (context, box) => SingleChildScrollView(
        physics: const AlwaysScrollableScrollPhysics(),
        child: ConstrainedBox(
          constraints: BoxConstraints(minHeight: box.hasBoundedHeight ? box.maxHeight : 0),
          child: Padding(
            padding: const EdgeInsets.all(Space.xl),
            child: FadeSlideIn(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  // Soft double halo around the icon.
                  Container(
                    width: 120,
                    height: 120,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: tint.withValues(alpha: context.isDark ? 0.10 : 0.07),
                    ),
                    alignment: Alignment.center,
                    child: Container(
                      width: 84,
                      height: 84,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: tint.withValues(alpha: context.isDark ? 0.18 : 0.13),
                      ),
                      child: Icon(icon, size: 40, color: tint),
                    ),
                  ),
                  const SizedBox(height: Space.xl),
                  ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 360),
                    child: Column(
                      children: [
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
                      ],
                    ),
                  ),
                  if (action != null) ...[const SizedBox(height: Space.xl), action!],
                ],
              ),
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
    final b = Theme.of(context).brightness;
    final fg = CategoryStyle.foreground(category, b);
    return Container(
      padding: EdgeInsets.symmetric(horizontal: dense ? Space.sm : Space.md, vertical: dense ? 2 : 6),
      decoration: BoxDecoration(
        color: CategoryStyle.background(category, b),
        borderRadius: Radii.chip,
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(CategoryStyle.icon(category), size: dense ? 12 : 16, color: fg),
          const SizedBox(width: Space.xs),
          Flexible(
            child: Text(
              categoryName(category),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: (dense ? context.text.labelSmall : context.text.labelLarge)
                  ?.copyWith(color: fg, fontWeight: FontWeight.w700),
            ),
          ),
        ],
      ),
    );
  }
}

class SectionHeader extends StatelessWidget {
  const SectionHeader(this.title, {super.key, this.trailing});
  final String title;
  final Widget? trailing;

  /// Callers pass "LAST 7 DAYS"; show it as "Last 7 days" (calmer to read).
  static String _pretty(String t) {
    if (t.isEmpty || t != t.toUpperCase()) return t;
    final lower = t.toLowerCase();
    return '${lower[0].toUpperCase()}${lower.substring(1)}';
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(Space.lg + Space.xxs, Space.xl, Space.sm, Space.sm),
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 40),
        child: Row(
          children: [
            Expanded(
              child: Semantics(
                header: true,
                child: Text(
                  _pretty(title),
                  style: context.text.titleMedium?.copyWith(
                    fontWeight: FontWeight.w800,
                    letterSpacing: -0.1,
                  ),
                ),
              ),
            ),
            if (trailing != null) trailing!,
          ],
        ),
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

// ── Text prompt dialog ───────────────────────────────────────────────────────

/// Asks for one line of text. Returns null on cancel. The dialog owns its
/// controller, so nothing is disposed while the closing animation still runs.
Future<String?> promptText(
  BuildContext context, {
  required String title,
  String? body,
  required String label,
  String confirmLabel = 'OK',
  bool obscure = false,
  bool destructive = false,
  bool upperCase = false,
  int maxLength = 128,
  IconData? icon,
}) =>
    showDialog<String>(
      context: context,
      builder: (_) => _PromptDialog(
        title: title,
        body: body,
        label: label,
        confirmLabel: confirmLabel,
        obscure: obscure,
        destructive: destructive,
        upperCase: upperCase,
        maxLength: maxLength,
        icon: icon,
      ),
    );

class _PromptDialog extends StatefulWidget {
  const _PromptDialog({
    required this.title,
    required this.body,
    required this.label,
    required this.confirmLabel,
    required this.obscure,
    required this.destructive,
    required this.upperCase,
    required this.maxLength,
    required this.icon,
  });

  final String title;
  final String? body;
  final String label;
  final String confirmLabel;
  final bool obscure;
  final bool destructive;
  final bool upperCase;
  final int maxLength;
  final IconData? icon;

  @override
  State<_PromptDialog> createState() => _PromptDialogState();
}

class _PromptDialogState extends State<_PromptDialog> {
  final _ctrl = TextEditingController();

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = Theme.of(context).colorScheme;
    return AlertDialog(
      icon: widget.icon == null
          ? null
          : Icon(widget.icon, color: widget.destructive ? c.error : null),
      title: Text(widget.title),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (widget.body != null) ...[Text(widget.body!), const SizedBox(height: Space.lg)],
          TextField(
            controller: _ctrl,
            autofocus: true,
            obscureText: widget.obscure,
            maxLength: widget.maxLength,
            textCapitalization:
                widget.upperCase ? TextCapitalization.characters : TextCapitalization.none,
            decoration: InputDecoration(labelText: widget.label, counterText: ''),
            onSubmitted: (v) => Navigator.pop(context, v.trim()),
          ),
        ],
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancel')),
        FilledButton(
          style: widget.destructive
              ? FilledButton.styleFrom(backgroundColor: c.error, foregroundColor: c.onError)
              : null,
          onPressed: () => Navigator.pop(context, widget.obscure ? _ctrl.text : _ctrl.text.trim()),
          child: Text(widget.confirmLabel),
        ),
      ],
    );
  }
}
