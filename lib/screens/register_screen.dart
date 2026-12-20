import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../config.dart';
import '../services/api_service.dart';
import '../theme/app_theme.dart';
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
    return Scaffold(
      appBar: AppBar(title: const Text('Create account')),
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(Space.xl),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 480),
              child: Form(
                key: _formKey,
                child: AutofillGroup(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      if (kDevMode) ...[
                        Container(
                          padding: const EdgeInsets.all(Space.md),
                          decoration: BoxDecoration(
                            color: context.colors.tertiaryContainer,
                            borderRadius: Radii.card,
                          ),
                          child: Text('DEV MODE: ID verification is relaxed',
                              style: TextStyle(color: context.colors.onTertiaryContainer)),
                        ),
                        const SizedBox(height: Space.lg),
                      ],
                      Text('Who is this account for?', style: context.text.titleMedium),
                      const SizedBox(height: Space.md),
                      Row(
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
                              onTap: () => setState(() => _role = 'child'),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: Space.xl),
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
                      const SizedBox(height: Space.lg),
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
                      const SizedBox(height: Space.lg),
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
                          prefixIcon: const Icon(Icons.badge_outlined),
                        ),
                        validator: (v) => (v == null || v.trim().length < 5)
                            ? 'Enter the full ID number'
                            : null,
                      ),
                      if (_error != null) ...[
                        const SizedBox(height: Space.lg),
                        Semantics(
                          liveRegion: true,
                          child: Container(
                            padding: const EdgeInsets.all(Space.md),
                            decoration: BoxDecoration(
                              color: context.colors.errorContainer,
                              borderRadius: Radii.card,
                            ),
                            child: Text(_error!,
                                style: TextStyle(color: context.colors.onErrorContainer)),
                          ),
                        ),
                      ],
                      const SizedBox(height: Space.xl),
                      FilledButton(
                        onPressed: _loading ? null : _register,
                        child: _loading
                            ? const SizedBox.square(
                                dimension: 20,
                                child: CircularProgressIndicator(strokeWidth: 2),
                              )
                            : const Text('Create account'),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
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
  });

  final bool selected;
  final String title;
  final String subtitle;
  final IconData icon;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Semantics(
      button: true,
      selected: selected,
      label: '$title account. $subtitle',
      excludeSemantics: true,
      child: InkWell(
        onTap: onTap,
        borderRadius: Radii.card,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 180),
          padding: const EdgeInsets.all(Space.lg),
          decoration: BoxDecoration(
            color: selected ? c.primaryContainer : c.surfaceContainerLow,
            border: Border.all(
              color: selected ? c.primary : c.outlineVariant,
              width: selected ? 2 : 1,
            ),
            borderRadius: Radii.card,
          ),
          child: Column(
            children: [
              Icon(icon, size: 28, color: selected ? c.primary : c.onSurfaceVariant),
              const SizedBox(height: Space.xs),
              Text(title, style: context.text.titleSmall),
              Text(subtitle,
                  style: context.text.bodySmall?.copyWith(color: c.onSurfaceVariant),
                  textAlign: TextAlign.center),
            ],
          ),
        ),
      ),
    );
  }
}
