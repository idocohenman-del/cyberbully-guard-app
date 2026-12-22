import 'package:flutter/material.dart';

import '../../services/api_service.dart';
import '../../services/child_onboarding.dart';
import '../../theme/app_theme.dart';

/// Shown on a child's phone until the account is in a family. Explains what
/// the guardian has to do first, takes the invite code, and turns the
/// server's refusals into plain words. Protection is only set up after
/// [onJoined] (see ChildHome).
class JoinFamilyView extends StatefulWidget {
  const JoinFamilyView({super.key, required this.onJoined, this.onSignOut});

  /// Called with the family id after POST /family/join succeeded.
  final Future<void> Function(String familyId) onJoined;

  /// "Wrong account?" link.
  final VoidCallback? onSignOut;

  @override
  State<JoinFamilyView> createState() => _JoinFamilyViewState();
}

class _JoinFamilyViewState extends State<JoinFamilyView> {
  final _ctrl = TextEditingController();
  bool _joining = false;
  String? _fieldError;
  JoinProblem? _problem;

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  Future<void> _join() async {
    final code = normalizeInviteCode(_ctrl.text);
    final hint = inviteCodeProblem(code);
    if (hint != null) {
      setState(() {
        _fieldError = hint;
        _problem = null;
      });
      return;
    }
    FocusScope.of(context).unfocus();
    setState(() {
      _joining = true;
      _fieldError = null;
      _problem = null;
    });
    try {
      final data = await ApiService.joinFamily(code);
      final fid = data['family_id'];
      if (fid is! String || fid.isEmpty) {
        throw const ApiException('The server sent an unexpected answer. Try again.');
      }
      await widget.onJoined(fid);
    } on ApiException catch (e) {
      if (mounted) {
        setState(() => _problem = explainJoinError(
            statusCode: e.statusCode, message: e.message, network: e.isNetwork));
      }
    } finally {
      if (mounted) setState(() => _joining = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final brand = context.brand;
    final c = context.colors;
    final problem = _problem;
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(Space.xl),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 440),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Center(
                child: Container(
                  padding: const EdgeInsets.all(Space.xl),
                  decoration: BoxDecoration(color: brand.childContainer, shape: BoxShape.circle),
                  child: Icon(Icons.family_restroom, size: 56, color: brand.child),
                ),
              ),
              const SizedBox(height: Space.xl),
              Text('Join your family',
                  style: context.text.headlineSmall, textAlign: TextAlign.center),
              const SizedBox(height: Space.sm),
              Text(
                'Protection starts once your account is connected to your guardian.',
                textAlign: TextAlign.center,
                style: context.text.bodyLarge?.copyWith(color: c.onSurfaceVariant),
              ),
              const SizedBox(height: Space.xl),
              _GuardianSteps(highlight: problem?.askGuardian ?? false),
              const SizedBox(height: Space.xl),
              TextField(
                controller: _ctrl,
                textCapitalization: TextCapitalization.characters,
                textAlign: TextAlign.center,
                autocorrect: false,
                enableSuggestions: false,
                style: context.text.titleLarge?.copyWith(letterSpacing: 4),
                maxLength: 20,
                decoration: InputDecoration(
                  labelText: 'Invite code',
                  hintText: 'AB12CD34',
                  counterText: '',
                  errorText: _fieldError,
                  prefixIcon: const Icon(Icons.vpn_key_outlined),
                ),
                onChanged: (_) {
                  if (_fieldError != null || _problem != null) {
                    setState(() {
                      _fieldError = null;
                      _problem = null;
                    });
                  }
                },
                onSubmitted: (_) => _join(),
              ),
              if (problem != null) ...[
                const SizedBox(height: Space.md),
                _ProblemCard(problem: problem),
              ],
              const SizedBox(height: Space.lg),
              FilledButton(
                style: FilledButton.styleFrom(backgroundColor: brand.child),
                onPressed: _joining ? null : _join,
                child: _joining
                    ? const SizedBox.square(
                        dimension: 20, child: CircularProgressIndicator(strokeWidth: 2))
                    : const Text('Connect'),
              ),
              if (widget.onSignOut != null) ...[
                const SizedBox(height: Space.sm),
                TextButton(
                  onPressed: _joining ? null : widget.onSignOut,
                  child: const Text('Wrong account? Sign out'),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _GuardianSteps extends StatelessWidget {
  const _GuardianSteps({required this.highlight});
  final bool highlight;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    Widget step(int n, String text) => Padding(
          padding: const EdgeInsets.symmetric(vertical: Space.xs),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              CircleAvatar(
                radius: 12,
                backgroundColor: context.brand.child,
                child: Text('$n',
                    style: context.text.labelMedium?.copyWith(color: Colors.white)),
              ),
              const SizedBox(width: Space.md),
              Expanded(child: Text(text, style: context.text.bodyMedium)),
            ],
          ),
        );
    return Card(
      color: highlight ? context.brand.childContainer : null,
      child: Padding(
        padding: const EdgeInsets.all(Space.lg),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(Icons.checklist_rounded, color: c.onSurfaceVariant, size: 20),
                const SizedBox(width: Space.sm),
                Text('What your guardian does first', style: context.text.titleSmall),
              ],
            ),
            const SizedBox(height: Space.sm),
            step(1, 'Signs up in CyberBully Guard as a guardian.'),
            step(2, 'Opens Children and taps "Add child": your first name, last name and the '
                'same ID number you signed up with.'),
            step(3, 'Gives you the invite code shown there (8 letters and numbers).'),
          ],
        ),
      ),
    );
  }
}

class _ProblemCard extends StatelessWidget {
  const _ProblemCard({required this.problem});
  final JoinProblem problem;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Semantics(
      liveRegion: true,
      child: Card(
        color: c.errorContainer,
        child: Padding(
          padding: const EdgeInsets.all(Space.lg),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(Icons.info_outline, color: c.onErrorContainer),
              const SizedBox(width: Space.md),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(problem.title,
                        style: context.text.titleSmall?.copyWith(color: c.onErrorContainer)),
                    const SizedBox(height: Space.xs),
                    Text(problem.body,
                        style: context.text.bodyMedium?.copyWith(color: c.onErrorContainer)),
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
