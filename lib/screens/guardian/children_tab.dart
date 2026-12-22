import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../services/api_service.dart';
import '../../services/guardian_onboarding.dart';
import '../../services/native_actions.dart';
import '../../theme/app_theme.dart';
import '../../widgets/common.dart';
import 'dashboard_tab.dart' show ChildSummary;

class ChildrenTab extends StatelessWidget {
  const ChildrenTab({
    super.key,
    required this.inviteCode,
    required this.linked,
    required this.registered,
    required this.loading,
    required this.error,
    required this.onRefresh,
    this.onCheckin,
    this.onRotateInvite,
  });

  /// Send a check-in to this child (null = the server has no check-ins).
  final void Function(String childId)? onCheckin;

  /// New invite code (null = not supported). Children already linked stay.
  final Future<void> Function()? onRotateInvite;

  final String? inviteCode;
  final List<ChildSummary> linked;
  final List<Map<String, dynamic>> registered;
  final bool loading;
  final String? error;
  final Future<void> Function() onRefresh;

  @override
  Widget build(BuildContext context) {
    if (loading && inviteCode == null) {
      return const StateSwitcher(stateKey: 'loading', child: LoadingView());
    }
    if (error != null && inviteCode == null) {
      return StateSwitcher(
        stateKey: 'error',
        child: ErrorView(message: error!, onRetry: onRefresh),
      );
    }
    var i = 0; // entrance stagger order
    return StateSwitcher(stateKey: 'content', child: RefreshIndicator(
      onRefresh: onRefresh,
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.only(bottom: 120),
        children: [
          if (inviteCode != null)
            FadeSlideIn(index: i++, child: _InviteCard(code: inviteCode!)),
          if (inviteCode != null && onRotateInvite != null)
            Align(
              alignment: AlignmentDirectional.centerEnd,
              child: Padding(
                padding: const EdgeInsets.only(right: Space.lg),
                child: TextButton.icon(
                  onPressed: () async {
                    final ok = await showDialog<bool>(
                      context: context,
                      builder: (ctx) => AlertDialog(
                        icon: const Icon(Icons.autorenew),
                        title: const Text('Make a new invite code?'),
                        content: const Text('The old code stops working. Children already linked stay linked.'),
                        actions: [
                          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
                          FilledButton.tonal(onPressed: () => Navigator.pop(ctx, true), child: const Text('New code')),
                        ],
                      ),
                    );
                    if (ok == true) await onRotateInvite!();
                  },
                  icon: const Icon(Icons.autorenew, size: 18),
                  label: const Text('New code'),
                ),
              ),
            ),
          FadeSlideIn(index: i++, child: const _HowItWorks()),
          if (linked.isNotEmpty) ...[
            const SectionHeader('LINKED CHILDREN'),
            for (final c in linked)
              FadeSlideIn(
                index: i++,
                child: _LinkedTile(
                  child: c,
                  onChanged: onRefresh,
                  onCheckin: onCheckin == null ? null : () => onCheckin!(c.id),
                ),
              ),
          ],
          if (registered.isNotEmpty) ...[
            const SectionHeader('REGISTERED PROFILES'),
            for (final r in registered)
              FadeSlideIn(index: i++, child: _RegisteredTile(rc: r, onChanged: onRefresh)),
          ],
          if (linked.isEmpty && registered.isEmpty)
            const Padding(
              padding: EdgeInsets.only(top: Space.xl),
              child: SizedBox(
                height: 360,
                child: MessageView(
                  icon: Icons.family_restroom,
                  badgeIcon: Icons.person_add_alt_1_rounded,
                  title: 'No children yet',
                  body: 'Tap "Add child" to register your child, then share the invite code.',
                ),
              ),
            ),
        ],
      ),
    ));
  }
}

class _InviteCard extends StatelessWidget {
  const _InviteCard({required this.code});
  final String code;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(Space.lg, Space.sm, Space.lg, Space.sm),
      child: GradientHero(
        icon: Icons.vpn_key_outlined,
        title: 'Family invite code',
        subtitle: 'Your child enters this code in the app on their phone.',
        footer: Container(
          padding: const EdgeInsets.fromLTRB(Space.lg, Space.sm, Space.sm, Space.sm),
          decoration: BoxDecoration(
            color: Colors.white.withValues(alpha: 0.14),
            borderRadius: Radii.field,
            border: Border.all(color: Colors.white.withValues(alpha: 0.24)),
          ),
          child: Row(
            children: [
              Expanded(
                child: FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: AlignmentDirectional.centerStart,
                    child: Text(
                  code,
                  maxLines: 1,
                  style: context.text.headlineMedium?.copyWith(
                    letterSpacing: 6,
                    fontWeight: FontWeight.w800,
                    color: Colors.white,
                  ),
                ),
                  ),
              ),
              IconButton(
                tooltip: 'Copy invite code',
                style: IconButton.styleFrom(
                  backgroundColor: Colors.white,
                  foregroundColor: context.brand.heroStart,
                  minimumSize: const Size(48, 48),
                ),
                icon: const Icon(Icons.copy),
                onPressed: () {
                  tapFeedback();
                  Clipboard.setData(ClipboardData(text: code));
                  showSnack(context, 'Invite code copied');
                },
              ),
              const SizedBox(width: Space.xs),
              IconButton(
                tooltip: 'Share invite code',
                style: IconButton.styleFrom(
                  backgroundColor: Colors.white,
                  foregroundColor: context.brand.heroStart,
                  minimumSize: const Size(48, 48),
                ),
                icon: const Icon(Icons.share_outlined),
                onPressed: () {
                  tapFeedback();
                  NativeActions.shareText(inviteShareText(code),
                      subject: 'CyberBully Guard invite code');
                },
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _HowItWorks extends StatelessWidget {
  const _HowItWorks();

  static const _steps = [
    'Add a child profile with their name and ID number.',
    'On the child\'s phone, create a Child account with the same details.',
    'The child enters the invite code above and turns on protection.',
  ];

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: Space.lg),
      child: Card(
        child: ExpansionTile(
          shape: const Border(),
          leading: IconBadge(Icons.help_outline, color: c.primary),
          title: const Text('How linking works'),
          childrenPadding: const EdgeInsets.fromLTRB(Space.lg, 0, Space.lg, Space.lg),
          expandedCrossAxisAlignment: CrossAxisAlignment.start,
          children: [
            for (var i = 0; i < _steps.length; i++)
              Padding(
                padding: const EdgeInsets.only(top: Space.sm),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Container(
                      width: 26,
                      height: 26,
                      alignment: Alignment.center,
                      decoration: BoxDecoration(color: c.primaryContainer, shape: BoxShape.circle),
                      child: Text(
                        '${i + 1}',
                        style: context.text.labelMedium?.copyWith(
                          color: c.onPrimaryContainer,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ),
                    const SizedBox(width: Space.md),
                    Expanded(
                      child: Padding(
                        padding: const EdgeInsets.only(top: 3),
                        child: Text(_steps[i]),
                      ),
                    ),
                  ],
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _LinkedTile extends StatelessWidget {
  const _LinkedTile({required this.child, required this.onChanged, this.onCheckin});
  final ChildSummary child;
  final Future<void> Function() onChanged;
  final VoidCallback? onCheckin;

  Future<void> _remove(BuildContext context) async {
    final name = child.name.isEmpty ? 'this child' : child.name;
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        icon: const Icon(Icons.person_remove_outlined),
        title: Text('Remove $name?'),
        content: const Text(
            'Their phone stops sending to your family. They can re-join with the invite code.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
          FilledButton.tonal(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Remove'),
          ),
        ],
      ),
    );
    if (ok != true || !context.mounted) return;
    try {
      await ApiService.removeChild(child.id);
      await onChanged();
    } on ApiException catch (e) {
      if (context.mounted) showSnack(context, e.message);
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final dot = switch (child.protection.state) {
      'on' => context.severity.safe,
      'attention' => context.severity.low,
      'off' || 'silent' => context.severity.medium,
      _ => c.outline,
    };
    final status = child.protection.state != 'unknown'
        ? child.protection.label
        : child.lastSeen == null
            ? 'Linked'
            : 'Phone checked in ${relativeTime(child.lastSeen!)}';
    // Name + status on top, actions as labelled buttons below: reads well
    // at large text sizes (no squeezed icon-only trailing area).
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: Space.lg, vertical: Space.xs),
      child: Card(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(Space.lg, Space.lg, Space.sm, Space.xs),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  InitialAvatar(child.name, radius: 22),
                  const SizedBox(width: Space.md),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(child.name.isEmpty ? 'Child' : child.name,
                            style: context.text.titleMedium),
                        const SizedBox(height: Space.xxs),
                        Row(
                          children: [
                            Container(
                              width: 8,
                              height: 8,
                              decoration: BoxDecoration(shape: BoxShape.circle, color: dot),
                            ),
                            const SizedBox(width: Space.xs + 2),
                            Flexible(
                              child: Text(status,
                                  style: context.text.bodyMedium
                                      ?.copyWith(color: c.onSurfaceVariant)),
                            ),
                          ],
                        ),
                        if (child.protection.state != 'on')
                          for (final r in child.protection.reasons.take(2))
                            Padding(
                              padding: const EdgeInsets.only(top: 2),
                              child: Text(r, style: context.text.bodySmall),
                            ),
                      ],
                    ),
                  ),
                ],
              ),
              SizedBox(
                width: double.infinity,
                child: Wrap(
                alignment: WrapAlignment.end,
                spacing: Space.xs,
                children: [
                  if (onCheckin != null)
                    TextButton.icon(
                      icon: const Icon(Icons.waving_hand_outlined, size: 18),
                      label: const Text('Check in'),
                      onPressed: () {
                        tapFeedback();
                        onCheckin!();
                      },
                    ),
                  TextButton.icon(
                    style: TextButton.styleFrom(foregroundColor: c.onSurfaceVariant),
                    icon: const Icon(Icons.person_remove_outlined, size: 18),
                    label: const Text('Remove'),
                    onPressed: () => _remove(context),
                  ),
                ],
              ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _RegisteredTile extends StatelessWidget {
  const _RegisteredTile({required this.rc, required this.onChanged});
  final Map<String, dynamic> rc;
  final Future<void> Function() onChanged;

  Future<void> _remove(BuildContext context, String name) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        icon: const Icon(Icons.delete_outline),
        title: Text('Delete $name\'s profile?'),
        content: const Text('You can add it again later.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
          FilledButton.tonal(
              onPressed: () => Navigator.pop(ctx, true), child: const Text('Delete')),
        ],
      ),
    );
    if (ok != true || !context.mounted) return;
    try {
      await ApiService.removeRegisteredChild(rc['id'] as String);
      await onChanged();
    } on ApiException catch (e) {
      if (context.mounted) showSnack(context, e.message);
    }
  }

  @override
  Widget build(BuildContext context) {
    final name = '${rc['first_name'] ?? ''} ${rc['last_name'] ?? ''}'.trim();
    final linked = rc['linked'] == true;
    final idMasked = rc['id_number'] as String? ?? '';
    final c = context.colors;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: Space.lg, vertical: Space.xs),
      child: Card(
        child: ListTile(
          leading: IconBadge(
            linked ? Icons.check_circle : Icons.hourglass_top,
            color: linked ? context.brand.child : c.onSurfaceVariant,
          ),
          title: Text(name.isEmpty ? 'Profile' : name),
          subtitle: Text(linked ? 'Joined' : 'Waiting to join · ID $idMasked'),
          trailing: IconButton(
            icon: const Icon(Icons.delete_outline),
            tooltip: 'Delete profile',
            onPressed: () => _remove(context, name.isEmpty ? 'this' : name),
          ),
        ),
      ),
    );
  }
}

/// Dialog for registering a child profile. Returns true if one was added.
Future<bool> showAddChildDialog(BuildContext context) async {
  final added = await showDialog<bool>(
    context: context,
    builder: (_) => const _AddChildDialog(),
  );
  return added == true;
}

class _AddChildDialog extends StatefulWidget {
  const _AddChildDialog();

  @override
  State<_AddChildDialog> createState() => _AddChildDialogState();
}

class _AddChildDialogState extends State<_AddChildDialog> {
  final _form = GlobalKey<FormState>();
  final _first = TextEditingController();
  final _last = TextEditingController();
  final _id = TextEditingController();
  bool _saving = false;
  String? _error;

  @override
  void dispose() {
    _first.dispose();
    _last.dispose();
    _id.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (!_form.currentState!.validate()) return;
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      await ApiService.addRegisteredChild(
        firstName: _first.text.trim(),
        lastName: _last.text.trim(),
        idNumber: _id.text.trim(),
      );
      if (mounted) Navigator.pop(context, true);
    } on ApiException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    String? req(String? v) => (v == null || v.trim().isEmpty) ? 'Required' : null;
    return AlertDialog(
      icon: Icon(Icons.person_add_alt_1_rounded, color: context.brand.child),
      title: const Text('Add child profile'),
      content: SingleChildScrollView(
        child: Form(
          key: _form,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                'These details must match what your child enters when they create their account.',
                style: context.text.bodySmall?.copyWith(color: context.colors.onSurfaceVariant),
              ),
              const SizedBox(height: Space.lg),
              TextFormField(
                controller: _first,
                decoration: const InputDecoration(
                  labelText: 'First name',
                  prefixIcon: Icon(Icons.person_outline_rounded),
                ),
                textInputAction: TextInputAction.next,
                textCapitalization: TextCapitalization.words,
                validator: req,
              ),
              const SizedBox(height: Space.md),
              TextFormField(
                controller: _last,
                decoration: const InputDecoration(
                  labelText: 'Last name',
                  prefixIcon: Icon(Icons.people_outline),
                ),
                textInputAction: TextInputAction.next,
                textCapitalization: TextCapitalization.words,
                validator: req,
              ),
              const SizedBox(height: Space.md),
              TextFormField(
                controller: _id,
                keyboardType: TextInputType.number,
                inputFormatters: [
                  FilteringTextInputFormatter.digitsOnly,
                  LengthLimitingTextInputFormatter(12),
                ],
                decoration: const InputDecoration(
                  labelText: "Child's ID number",
                  prefixIcon: Icon(Icons.badge_outlined),
                ),
                onFieldSubmitted: (_) {
                  if (!_saving) _save();
                },
                validator: (v) => (v == null || v.trim().length < 5) ? 'Enter the full ID' : null,
              ),
              if (_error != null) ...[
                const SizedBox(height: Space.md),
                TonalBanner(
                  icon: Icons.error_outline,
                  text: _error!,
                  color: context.colors.errorContainer,
                  onColor: context.colors.onErrorContainer,
                ),
              ],
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: _saving ? null : () => Navigator.pop(context, false),
          child: const Text('Cancel'),
        ),
        FilledButton(
          style: FilledButton.styleFrom(minimumSize: const Size(88, 40)),
          onPressed: _saving
              ? null
              : () {
                  tapFeedback();
                  _save();
                },
          child: AnimatedSwitcher(
            duration: const Duration(milliseconds: 180),
            child: _saving
                ? const SizedBox.square(
                    key: ValueKey('saving'),
                    dimension: 18,
                    child: CircularProgressIndicator(strokeWidth: 2))
                : const Text('Add', key: ValueKey('idle')),
          ),
        ),
      ],
    );
  }
}
