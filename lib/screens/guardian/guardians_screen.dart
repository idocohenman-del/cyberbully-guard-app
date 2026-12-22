import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../models/family.dart';
import '../../services/api_service.dart';
import '../../theme/app_theme.dart';
import '../../widgets/common.dart';

/// Both parents see the same alerts and both get the notifications.
/// The owner invites with a one-time code (48 h); the second guardian enters
/// it here. Either can leave; only the owner can remove the other.
class GuardiansScreen extends StatefulWidget {
  const GuardiansScreen({super.key});

  @override
  State<GuardiansScreen> createState() => _GuardiansScreenState();
}

class _GuardiansScreenState extends State<GuardiansScreen> {
  GuardiansInfo? _info;
  String? _error;
  bool _busy = false;
  String? _newCode;
  DateTime? _newCodeExpires;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _error = null);
    try {
      final info = await ApiService.getGuardians();
      if (mounted) setState(() => _info = info);
    } on ApiException catch (e) {
      if (mounted) setState(() => _error = e.message);
    }
  }

  Future<void> _invite() async {
    setState(() => _busy = true);
    try {
      final r = await ApiService.inviteGuardian();
      if (!mounted) return;
      setState(() {
        _newCode = r['code'] as String?;
        _newCodeExpires = parseServerTime(r['expires_at']);
      });
      await _load();
    } on ApiException catch (e) {
      if (mounted) showSnack(context, e.message);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _join() async {
    final code = await promptText(
      context,
      title: 'Join another guardian\'s family',
      body: 'Enter the code the other guardian created in their app. '
          'You will see the same children and alerts.',
      label: 'Guardian code',
      upperCase: true,
      maxLength: 16,
      confirmLabel: 'Join',
    );
    if (code == null || code.length < 6 || !mounted) return;
    setState(() => _busy = true);
    try {
      await ApiService.joinAsGuardian(code);
      if (!mounted) return;
      showSnack(context, 'You joined the family');
      await _load();
    } on ApiException catch (e) {
      if (mounted) showSnack(context, e.message);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _remove(Guardian g) async {
    final leaving = g.isMe;
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        icon: Icon(leaving ? Icons.logout : Icons.person_remove_outlined),
        title: Text(leaving ? 'Leave this family?' : 'Remove ${g.name.isEmpty ? g.email : g.name}?'),
        content: Text(leaving
            ? 'You will stop seeing alerts and getting notifications for these children.'
            : 'They will stop seeing alerts and getting notifications.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
          FilledButton.tonal(
              onPressed: () => Navigator.pop(ctx, true), child: Text(leaving ? 'Leave' : 'Remove')),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    try {
      await ApiService.removeGuardian(g.id);
      if (!mounted) return;
      if (leaving) {
        Navigator.pop(context);
        return;
      }
      await _load();
    } on ApiException catch (e) {
      if (mounted) showSnack(context, e.message);
    }
  }

  @override
  Widget build(BuildContext context) {
    final info = _info;
    return Scaffold(
      appBar: AppBar(title: const Text('Guardians')),
      body: ReadableWidth(child: StateSwitcher(
        stateKey: _error != null ? 'error' : (info == null ? 'loading' : 'list'),
        child: _error != null
          ? ErrorView(message: _error!, onRetry: _load)
          : info == null
              ? const LoadingView()
              : RefreshIndicator(
                  onRefresh: _load,
                  child: ListView(
                    padding: const EdgeInsets.only(bottom: Space.xxl),
                    children: [
                      const SectionHeader('IN THIS FAMILY'),
                      SettingsGroup(
                        children: [
                      for (final g in info.guardians)
                        ListTile(
                          contentPadding: const EdgeInsets.symmetric(
                              horizontal: Space.lg, vertical: Space.xs),
                          leading: InitialAvatar(
                            g.name.isEmpty ? g.email : g.name,
                            color: context.colors.onPrimaryContainer,
                            background: context.colors.primaryContainer,
                          ),
                          title: Text(g.name.isEmpty ? g.email : g.name),
                          subtitle: Text([
                            if (g.isOwner) 'Created the family',
                            if (g.isMe) 'You',
                            if (g.name.isNotEmpty) g.email,
                          ].join(' · ')),
                          trailing: (!g.isOwner && (g.isMe || info.iAmOwner))
                              ? IconButton(
                                  tooltip: g.isMe ? 'Leave family' : 'Remove guardian',
                                  icon: Icon(g.isMe ? Icons.logout : Icons.person_remove_outlined),
                                  onPressed: () => _remove(g),
                                )
                              : null,
                        ),
                        ],
                      ),
                      if (info.iAmOwner) ...[
                        const SectionHeader('INVITE A SECOND GUARDIAN'),
                        if (_newCode != null)
                          _CodeCard(code: _newCode!, expires: _newCodeExpires)
                        else if (info.invitePending)
                          ListTile(
                            leading: IconBadge(Icons.hourglass_top, color: context.brand.accent),
                            title: const Text('An invite is waiting to be used'),
                            subtitle: Text(info.inviteExpiresAt == null
                                ? 'Make a new code if you lost it'
                                : 'Expires ${_when(info.inviteExpiresAt!)}. Make a new code if you lost it.'),
                          ),
                        Padding(
                          padding: const EdgeInsets.all(Space.lg),
                          child: FilledButton.icon(
                            onPressed: _busy ? null : _invite,
                            icon: const Icon(Icons.person_add_alt_1),
                            label: Text(_newCode == null && !info.invitePending ? 'Create invite code' : 'Make a new code'),
                          ),
                        ),
                      ],
                      if (info.guardians.length == 1) ...[
                        const SectionHeader('HAVE A CODE?'),
                        Padding(
                          padding: const EdgeInsets.symmetric(horizontal: Space.lg),
                          child: OutlinedButton.icon(
                            onPressed: _busy ? null : _join,
                            icon: const Icon(Icons.vpn_key_outlined),
                            label: const Text('Join another guardian\'s family'),
                          ),
                        ),
                        Padding(
                          padding: const EdgeInsets.all(Space.lg),
                          child: Text(
                            'Only possible while your own family has no children yet.',
                            style: context.text.bodySmall?.copyWith(color: context.colors.onSurfaceVariant),
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
      )),
    );
  }

  static String _when(DateTime t) {
    final d = t.difference(DateTime.now());
    if (d.inHours >= 1) return 'in ${d.inHours} h';
    if (d.inMinutes >= 1) return 'in ${d.inMinutes} min';
    return 'soon';
  }
}

class _CodeCard extends StatelessWidget {
  const _CodeCard({required this.code, required this.expires});
  final String code;
  final DateTime? expires;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: Space.lg),
      child: FadeSlideIn(
        child: GradientHero(
          icon: Icons.supervisor_account_outlined,
          title: 'Guardian code',
          subtitle: 'Works once, for 48 hours. It is shown only now: the server keeps only a '
              'scrambled copy. The other guardian opens Settings > Guardians > Join.',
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
                    style: context.text.headlineSmall?.copyWith(
                        letterSpacing: 3, fontWeight: FontWeight.w800, color: Colors.white),
                  ),
                  ),
                ),
                IconButton(
                  tooltip: 'Copy',
                  style: IconButton.styleFrom(
                    backgroundColor: Colors.white,
                    foregroundColor: context.brand.heroStart,
                    minimumSize: const Size(48, 48),
                  ),
                  icon: const Icon(Icons.copy),
                  onPressed: () async {
                    tapFeedback();
                    await Clipboard.setData(ClipboardData(text: code));
                    if (context.mounted) showSnack(context, 'Code copied');
                  },
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
