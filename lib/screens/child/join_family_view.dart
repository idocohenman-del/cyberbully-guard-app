import 'package:flutter/material.dart';

import '../../services/api_service.dart';
import '../../services/child_onboarding.dart';
import '../../theme/app_theme.dart';
import '../../widgets/common.dart';

/// Shown on a child's phone until the account is in a family. Explains what
/// the guardian has to do first, takes the invite code, and turns the
/// server's refusals into plain words. Protection is only set up after
/// [onJoined] (see ChildHome).
class JoinFamilyView extends StatefulWidget {
  const JoinFamilyView({super.key, required this.onJoined, this.onSignOut, this.notice});

  /// Called with the family id after POST /family/join succeeded.
  final Future<void> Function(String familyId) onJoined;

  /// "Wrong account?" link.
  final VoidCallback? onSignOut;

  /// Why the child is here again (e.g. the guardian removed them), shown on top.
  final String? notice;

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
                child: StatusOrb(icon: Icons.family_restroom, color: brand.child, size: 136),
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
              if (widget.notice != null) ...[
                const SizedBox(height: Space.lg),
                FadeSlideIn(
                  child: _ProblemCard(
                    problem: JoinProblem('You\'re not connected any more', widget.notice!),
                    notice: true,
                  ),
                ),
              ],
              const SizedBox(height: Space.xl),
              FadeSlideIn(
                index: 1,
                child: _GuardianSteps(highlight: problem?.askGuardian ?? false),
              ),
              const SizedBox(height: Space.xl),
              TextField(
                controller: _ctrl,
                textCapitalization: TextCapitalization.characters,
                textAlign: TextAlign.center,
                autocorrect: false,
                enableSuggestions: false,
                style: context.text.headlineSmall?.copyWith(
                  letterSpacing: 6,
                  fontWeight: FontWeight.w800,
                ),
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
              AnimatedSize(
                duration: Motion.of(context, Motion.medium),
                curve: Motion.curve,
                child: problem == null
                    ? const SizedBox(width: double.infinity)
                    : Padding(
                        padding: const EdgeInsets.only(top: Space.md),
                        child: FadeSlideIn(child: _ProblemCard(problem: problem)),
                      ),
              ),
              const SizedBox(height: Space.lg),
              FilledButton(
                style: FilledButton.styleFrom(backgroundColor: brand.child),
                onPressed: _joining
                    ? null
                    : () {
                        tapFeedback();
                        _join();
                      },
                child: AnimatedSwitcher(
                  duration: Motion.of(context, const Duration(milliseconds: 180)),
                  child: _joining
                      ? const SizedBox.square(
                          key: ValueKey('loading'),
                          dimension: 22,
                          child: CircularProgressIndicator(strokeWidth: 2.5))
                      : const Text('Connect', key: ValueKey('idle')),
                ),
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
    Widget step(int n, String text) => Padding(
          padding: const EdgeInsets.symmetric(vertical: Space.xs),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: 26,
                height: 26,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  gradient: context.brand.calmGradient,
                ),
                child: Text('$n',
                    style: context.text.labelMedium
                        ?.copyWith(color: Colors.white, fontWeight: FontWeight.w800)),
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
                IconBadge(Icons.checklist, color: context.brand.child, size: 32),
                const SizedBox(width: Space.md),
                Expanded(
                  child: Text('What your guardian does first', style: context.text.titleSmall),
                ),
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

/// Error (red) or notice (calm, e.g. "family link ended") card. Same shape
/// for both so the join screen reads as one design.
class _ProblemCard extends StatelessWidget {
  const _ProblemCard({required this.problem, this.notice = false});
  final JoinProblem problem;
  final bool notice;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final brand = context.brand;
    final bg = notice ? brand.accentContainer : c.errorContainer;
    final fg = notice ? c.onSurface : c.onErrorContainer;
    final tint = notice ? brand.accent : c.error;
    return Semantics(
      liveRegion: true,
      child: Container(
        decoration: BoxDecoration(
          color: bg,
          borderRadius: Radii.card,
          border: Border.all(color: tint.withValues(alpha: 0.35)),
        ),
        padding: const EdgeInsets.all(Space.lg),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            IconBadge(
              notice ? Icons.link_off_rounded : Icons.info_outline,
              color: tint,
              size: 36,
            ),
            const SizedBox(width: Space.md),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(problem.title, style: context.text.titleSmall?.copyWith(color: fg)),
                  const SizedBox(height: Space.xs),
                  Text(problem.body, style: context.text.bodyMedium?.copyWith(color: fg)),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
