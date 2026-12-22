import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../config.dart';
import '../services/api_service.dart';
import '../theme/app_theme.dart';
import '../widgets/common.dart';
import 'login_screen.dart' show completeSignIn;

class RegisterScreen extends StatefulWidget {
  const RegisterScreen({super.key});

  @override
  State<RegisterScreen> createState() => _RegisterScreenState();
}

class _RegisterScreenState extends State<RegisterScreen> {
  final _formKey = GlobalKey<FormState>();
  final _firstCtrl = TextEditingController();
  final _lastCtrl = TextEditingController();
  final _emailCtrl = TextEditingController();
  final _passCtrl = TextEditingController();
  final _idCtrl = TextEditingController();

  String _role = 'guardian';
  bool _loading = false;
  bool _obscure = true;
  String? _error;

  @override
  void dispose() {
    _firstCtrl.dispose();
    _lastCtrl.dispose();
    _emailCtrl.dispose();
    _passCtrl.dispose();
    _idCtrl.dispose();
    super.dispose();
  }

  Future<void> _register() async {
    if (!_formKey.currentState!.validate()) return;
    FocusScope.of(context).unfocus();
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final data = await ApiService.register(
        email: _emailCtrl.text.trim(),
        password: _passCtrl.text,
        role: _role,
        firstName: _firstCtrl.text.trim(),
        lastName: _lastCtrl.text.trim(),
        idNumber: _idCtrl.text.trim(),
      );
      if (!mounted) return;
      await completeSignIn(context, data);
    } on ApiException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  String? _required(String? v) => (v == null || v.trim().isEmpty) ? 'Required' : null;

  @override
  Widget build(BuildContext context) {
    final isGuardian = _role == 'guardian';
    final c = context.colors;
    return Scaffold(
      appBar: AppBar(title: const Text('Create account')),
      body: ReadableWidth(child: SafeArea(
        top: false,
        child: Center(
          child: SingleChildScrollView(
            keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
            padding: const EdgeInsets.fromLTRB(Space.lg, Space.sm, Space.lg, Space.xl),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 480),
              child: Form(
                key: _formKey,
                child: AutofillGroup(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      if (kDevMode) ...[
                        TonalBanner(
                          icon: Icons.developer_mode_outlined,
                          text: 'DEV MODE: ID verification is relaxed',
                          color: c.tertiaryContainer,
                          onColor: c.onTertiaryContainer,
                        ),
                        const SizedBox(height: Space.lg),
                      ],
                      FadeSlideIn(
                        child: AnimatedSwitcher(
                          duration: Motion.of(context, Motion.medium),
                          child: GradientHero(
                            key: ValueKey<bool>(isGuardian),
                            icon: Icons.person_add_alt_1_rounded,
                            title: 'Create your account',
                            subtitle: 'It takes about a minute. Your details stay private.',
                            // Indigo for guardians, calm teal for a child's phone.
                            gradient: isGuardian
                                ? context.brand.heroGradient
                                : context.brand.calmGradient,
                          ),
                        ),
                      ),
                      const SizedBox(height: Space.xl),
                      FadeSlideIn(
                        child: Padding(
                          padding: const EdgeInsets.symmetric(horizontal: Space.xs),
                          child: Text('Who is this account for?', style: context.text.titleLarge),
                        ),
                      ),
                      const SizedBox(height: Space.md),
                      FadeSlideIn(
                        index: 1,
                        child: IntrinsicHeight(
                          child: Row(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              Expanded(
                                child: _RoleCard(
                                  selected: isGuardian,
                                  title: 'Guardian',
                                  subtitle: 'Parent or caregiver',
                                  icon: Icons.shield_outlined,
                                  onTap: () => setState(() => _role = 'guardian'),
                                ),
                              ),
                              const SizedBox(width: Space.md),
                              Expanded(
                                child: _RoleCard(
                                  selected: !isGuardian,
                                  title: 'Child',
                                  subtitle: 'This phone is protected',
                                  icon: Icons.child_care,
                                  forChild: true,
                                  onTap: () => setState(() => _role = 'child'),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                      const SizedBox(height: Space.md),
                      // What happens next for the chosen role (cross-fades).
                      AnimatedSwitcher(
                        duration: Motion.of(context, Motion.medium),
                        switchInCurve: Motion.curve,
                        child: TonalBanner(
                          key: ValueKey<bool>(isGuardian),
                          icon: isGuardian ? Icons.shield_outlined : Icons.child_care,
                          text: isGuardian
                              ? 'Next you add your child and get an invite code to share with them.'
                              : 'Your guardian adds you first. Then you join with their invite code.',
                          color: isGuardian ? c.primaryContainer : context.brand.childContainer,
                          onColor: isGuardian ? c.onPrimaryContainer : c.onSurface,
                        ),
                      ),
                      const SizedBox(height: Space.xl),
                      FadeSlideIn(
                        index: 2,
                        child: _FormSection(
                          icon: Icons.person_outline_rounded,
                          title: 'About you',
                          children: [
                            Row(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Expanded(
                                  child: TextFormField(
                                    controller: _firstCtrl,
                                    decoration: const InputDecoration(labelText: 'First name'),
                                    textCapitalization: TextCapitalization.words,
                                    textInputAction: TextInputAction.next,
                                    autofillHints: const [AutofillHints.givenName],
                                    validator: _required,
                                  ),
                                ),
                                const SizedBox(width: Space.md),
                                Expanded(
                                  child: TextFormField(
                                    controller: _lastCtrl,
                                    decoration: const InputDecoration(labelText: 'Last name'),
                                    textCapitalization: TextCapitalization.words,
                                    textInputAction: TextInputAction.next,
                                    autofillHints: const [AutofillHints.familyName],
                                    validator: _required,
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: Space.md),
                      FadeSlideIn(
                        index: 3,
                        child: _FormSection(
                          icon: Icons.vpn_key_outlined,
                          title: 'Sign-in details',
                          children: [
                            TextFormField(
                              controller: _emailCtrl,
                              decoration: const InputDecoration(
                                labelText: 'Email',
                                prefixIcon: Icon(Icons.email_outlined),
                              ),
                              keyboardType: TextInputType.emailAddress,
                              textInputAction: TextInputAction.next,
                              autofillHints: const [AutofillHints.email],
                              validator: (v) {
                                final s = v?.trim() ?? '';
                                if (s.isEmpty) return 'Required';
                                final at = s.indexOf('@');
                                if (at < 1 || !s.substring(at + 1).contains('.')) {
                                  return 'Enter a valid email';
                                }
                                return null;
                              },
                            ),
                            const SizedBox(height: Space.lg),
                            TextFormField(
                              controller: _passCtrl,
                              obscureText: _obscure,
                              textInputAction: TextInputAction.next,
                              autofillHints: const [AutofillHints.newPassword],
                              decoration: InputDecoration(
                                labelText: 'Password',
                                helperText: 'At least 8 characters',
                                prefixIcon: const Icon(Icons.lock_outline),
                                suffixIcon: IconButton(
                                  tooltip: _obscure ? 'Show password' : 'Hide password',
                                  icon: Icon(_obscure
                                      ? Icons.visibility_outlined
                                      : Icons.visibility_off_outlined),
                                  onPressed: () => setState(() => _obscure = !_obscure),
                                ),
                              ),
                              validator: (v) =>
                                  (v == null || v.length < 8) ? 'Use at least 8 characters' : null,
                            ),
                            const SizedBox(height: Space.sm),
                            _PasswordMeter(controller: _passCtrl),
                          ],
                        ),
                      ),
                      const SizedBox(height: Space.md),
                      FadeSlideIn(
                        index: 4,
                        child: _FormSection(
                          icon: Icons.verified_outlined,
                          title: 'Verification',
                          children: [
                            TextFormField(
                              controller: _idCtrl,
                              keyboardType: TextInputType.number,
                              inputFormatters: [
                                FilteringTextInputFormatter.digitsOnly,
                                LengthLimitingTextInputFormatter(12),
                              ],
                              decoration: InputDecoration(
                                labelText: 'Your ID number',
                                helperText: isGuardian
                                    ? 'Used to verify you are the guardian'
                                    : 'Must match what your guardian entered for you',
                                helperMaxLines: 2,
                                prefixIcon: const Icon(Icons.badge_outlined),
                              ),
                              validator: (v) => (v == null || v.trim().length < 5)
                                  ? 'Enter the full ID number'
                                  : null,
                            ),
                          ],
                        ),
                      ),
                      AnimatedSize(
                        duration: Motion.of(context, Motion.medium),
                        curve: Motion.curve,
                        child: _error == null
                            ? const SizedBox(width: double.infinity)
                            : Padding(
                                padding: const EdgeInsets.only(top: Space.lg),
                                child: TonalBanner(
                                  icon: Icons.error_outline,
                                  text: _error!,
                                  color: c.errorContainer,
                                  onColor: c.onErrorContainer,
                                ),
                              ),
                      ),
                      const SizedBox(height: Space.xl),
                      FilledButton(
                        style: isGuardian
                            ? null
                            : FilledButton.styleFrom(backgroundColor: context.brand.child),
                        onPressed: _loading
                            ? null
                            : () {
                                tapFeedback();
                                _register();
                              },
                        child: AnimatedSwitcher(
                          duration: Motion.of(context, const Duration(milliseconds: 180)),
                          child: _loading
                              ? const SizedBox.square(
                                  key: ValueKey('loading'),
                                  dimension: 22,
                                  child: CircularProgressIndicator(strokeWidth: 2.5),
                                )
                              : const Text('Create account', key: ValueKey('idle')),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      )),
    );
  }
}

/// Titled group of form fields inside a card.
class _FormSection extends StatelessWidget {
  const _FormSection({required this.icon, required this.title, required this.children});
  final IconData icon;
  final String title;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(Space.lg),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Icon(icon, size: 18, color: context.colors.primary),
                const SizedBox(width: Space.sm),
                Expanded(
                  child: Semantics(
                    header: true,
                    child: Text(title, style: context.text.titleSmall),
                  ),
                ),
              ],
            ),
            const SizedBox(height: Space.md),
            ...children,
          ],
        ),
      ),
    );
  }
}

/// Simple visual hint of password strength. Rebuilds only itself.
class _PasswordMeter extends StatelessWidget {
  const _PasswordMeter({required this.controller});
  final TextEditingController controller;

  static int _score(String p) {
    if (p.isEmpty) return 0;
    var s = 0;
    if (p.length >= 8) s++;
    if (p.length >= 12) s++;
    if (RegExp(r'[A-Z]').hasMatch(p) && RegExp(r'[a-z]').hasMatch(p)) s++;
    if (RegExp(r'[0-9]').hasMatch(p) && RegExp(r'[^A-Za-z0-9]').hasMatch(p)) s++;
    return s < 1 ? 1 : (s > 4 ? 4 : s);
  }

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<TextEditingValue>(
      valueListenable: controller,
      builder: (context, v, _) {
        final score = _score(v.text);
        if (score == 0) return const SizedBox.shrink();
        final sev = context.severity;
        final colors = [sev.high, sev.medium, sev.low, sev.safe];
        final labels = ['Too short', 'Okay', 'Good', 'Strong'];
        final color = v.text.length < 8 ? sev.high : colors[score - 1];
        final label = v.text.length < 8 ? labels[0] : labels[score - 1];
        return Semantics(
          label: 'Password strength: $label',
          excludeSemantics: true,
          child: Row(
            children: [
              for (var i = 0; i < 4; i++) ...[
                Expanded(
                  child: AnimatedContainer(
                    duration: Motion.of(context, Motion.fast),
                    height: 4,
                    decoration: BoxDecoration(
                      color: i < score ? color : context.colors.surfaceContainerHighest,
                      borderRadius: Radii.chip,
                    ),
                  ),
                ),
                const SizedBox(width: Space.xs),
              ],
              const SizedBox(width: Space.xs),
              SizedBox(
                width: 64,
                child: Text(
                  label,
                  textAlign: TextAlign.end,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: context.text.labelSmall?.copyWith(color: context.colors.onSurfaceVariant),
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}

class _RoleCard extends StatelessWidget {
  const _RoleCard({
    required this.selected,
    required this.title,
    required this.subtitle,
    required this.icon,
    required this.onTap,
    this.forChild = false,
  });

  /// The child card uses the calm teal of the child side of the app.
  final bool forChild;
  final bool selected;
  final String title;
  final String subtitle;
  final IconData icon;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final accent = forChild ? context.brand.child : c.primary;
    final container = forChild ? context.brand.childContainer : c.primaryContainer;
    return Semantics(
      button: true,
      selected: selected,
      label: '$title account. $subtitle',
      excludeSemantics: true,
      child: PressScale(
        child: Material(
          color: Colors.transparent,
          child: InkWell(
            onTap: () {
              selectFeedback();
              onTap();
            },
            borderRadius: Radii.card,
            child: AnimatedContainer(
              duration: Motion.of(context, Motion.medium),
              curve: Motion.curve,
              padding: const EdgeInsets.fromLTRB(Space.lg, Space.lg, Space.lg, Space.lg),
              decoration: BoxDecoration(
                color: selected ? container : c.surfaceContainerLow,
                border: Border.all(
                  color: selected ? accent : c.outlineVariant,
                  width: selected ? 2 : 1,
                ),
                borderRadius: Radii.card,
              ),
              child: Stack(
                children: [
                  SizedBox(
                    width: double.infinity,
                    child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      IconBadge(
                        icon,
                        color: selected ? accent : c.onSurfaceVariant,
                        size: 44,
                      ),
                      const SizedBox(height: Space.md),
                      Text(title, style: context.text.titleMedium),
                      const SizedBox(height: Space.xxs),
                      Text(subtitle,
                          style: context.text.bodySmall?.copyWith(color: c.onSurfaceVariant)),
                    ],
                  ),
                  ),
                  PositionedDirectional(
                    top: 0,
                    end: 0,
                    child: AnimatedScale(
                      scale: selected ? 1 : 0,
                      duration: Motion.of(context, Motion.medium),
                      curve: Curves.easeOutBack,
                      child: Icon(Icons.check_circle_rounded, color: accent, size: 22),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
