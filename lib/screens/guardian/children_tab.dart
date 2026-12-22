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
    if (loading && inviteCode == null) return const LoadingView();
    if (error != null && inviteCode == null) {
      return ErrorView(message: error!, onRetry: onRefresh);
    }
    return RefreshIndicator(
      onRefresh: onRefresh,
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.only(bottom: 120),
        children: [
          if (inviteCode != null) _InviteCard(code: inviteCode!),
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
          const _HowItWorks(),
          if (linked.isNotEmpty) ...[
            const SectionHeader('LINKED CHILDREN'),
            for (final c in linked)
              _LinkedTile(
                child: c,
                onChanged: onRefresh,
                onCheckin: onCheckin == null ? null : () => onCheckin!(c.id),
              ),
          ],
          if (registered.isNotEmpty) ...[
            const SectionHeader('REGISTERED PROFILES'),
            for (final r in registered) _RegisteredTile(rc: r, onChanged: onRefresh),
          ],
          if (linked.isEmpty && registered.isEmpty)
            const Padding(
              padding: EdgeInsets.only(top: Space.xl),
              child: SizedBox(
                height: 220,
                child: MessageView(
                  icon: Icons.people_outline,
                  title: 'No children yet',
                  body: 'Tap "Add child" to register your child, then share the invite code.',
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _InviteCard extends StatelessWidget {
  const _InviteCard({required this.code});
  final String code;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Padding(
      padding: const EdgeInsets.all(Space.lg),
      child: Card(
        color: c.primaryContainer,
        child: Padding(
          padding: const EdgeInsets.all(Space.lg),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('Family invite code',
                  style: context.text.labelLarge?.copyWith(color: c.onPrimaryContainer)),
              const SizedBox(height: Space.sm),
              Row(
                children: [
                  Expanded(
                    child: SelectableText(
                      code,
                      style: context.text.headlineMedium?.copyWith(
                        letterSpacing: 6,
                        fontWeight: FontWeight.w700,
                        color: c.onPrimaryContainer,
                      ),
                    ),
                  ),
                  IconButton.filledTonal(
                    tooltip: 'Copy invite code',
                    icon: const Icon(Icons.copy),
                    onPressed: () {
                      Clipboard.setData(ClipboardData(text: code));
                      showSnack(context, 'Invite code copied');
                    },
                  ),
                  const SizedBox(width: Space.xs),
                  IconButton.filledTonal(
                    tooltip: 'Share invite code',
                    icon: const Icon(Icons.share_outlined),
                    onPressed: () => NativeActions.shareText(inviteShareText(code),
                        subject: 'CyberBully Guard invite code'),
                  ),
                ],
              ),
              const SizedBox(height: Space.xs),
              Text(
                'Your child enters this code in the app on their phone.',
                style: context.text.bodySmall?.copyWith(color: c.onPrimaryContainer),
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

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: Space.lg),
      child: Card(
        child: ExpansionTile(
          shape: const Border(),
          leading: const Icon(Icons.help_outline),
          title: const Text('How linking works'),
          childrenPadding: const EdgeInsets.fromLTRB(Space.lg, 0, Space.lg, Space.lg),
          expandedCrossAxisAlignment: CrossAxisAlignment.start,
          children: const [
            Text('1. Add a child profile with their name and ID number.'),
            SizedBox(height: Space.xs),
            Text('2. On the child\'s phone, create a Child account with the same details.'),
            SizedBox(height: Space.xs),
            Text('3. The child enters the invite code above and turns on protection.'),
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
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: Space.lg, vertical: Space.xs),
      child: Card(
        child: ListTile(
          leading: CircleAvatar(
            backgroundColor: context.brand.childContainer,
            child: Text(
              child.name.isEmpty ? '?' : child.name[0].toUpperCase(),
              style: TextStyle(color: context.brand.child, fontWeight: FontWeight.w700),
            ),
          ),
          title: Text(child.name.isEmpty ? 'Child' : child.name),
          subtitle: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(child.protection.state != 'unknown'
                  ? child.protection.label
                  : child.lastSeen == null
                      ? 'Linked'
                      : 'Phone checked in ${relativeTime(child.lastSeen!)}'),
              for (final r in child.protection.reasons.take(2))
                if (child.protection.state != 'on')
                  Text(r, style: context.text.bodySmall),
            ],
          ),
          isThreeLine: child.protection.state != 'on' && child.protection.reasons.isNotEmpty,
          trailing: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (onCheckin != null)
                IconButton(
                  icon: const Icon(Icons.waving_hand_outlined),
                  tooltip: 'Send a check-in',
                  onPressed: onCheckin,
                ),
              IconButton(
                icon: const Icon(Icons.person_remove_outlined),
                tooltip: 'Remove from family',
                onPressed: () => _remove(context),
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
          leading: CircleAvatar(
            backgroundColor: linked ? context.brand.childContainer : c.surfaceContainerHighest,
            child: Icon(
              linked ? Icons.check_circle : Icons.hourglass_top,
              color: linked ? context.brand.child : c.onSurfaceVariant,
              size: 20,
            ),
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
                decoration: const InputDecoration(labelText: 'First name'),
                textCapitalization: TextCapitalization.words,
                validator: req,
              ),
              const SizedBox(height: Space.md),
              TextFormField(
                controller: _last,
                decoration: const InputDecoration(labelText: 'Last name'),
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
                decoration: const InputDecoration(labelText: "Child's ID number"),
                validator: (v) => (v == null || v.trim().length < 5) ? 'Enter the full ID' : null,
              ),
              if (_error != null) ...[
                const SizedBox(height: Space.md),
                Text(_error!, style: TextStyle(color: context.colors.error)),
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
          onPressed: _saving ? null : _save,
          child: _saving
              ? const SizedBox.square(dimension: 18, child: CircularProgressIndicator(strokeWidth: 2))
              : const Text('Add'),
        ),
      ],
    );
  }
}
