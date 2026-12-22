import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/material.dart';

import '../services/api_service.dart';
import '../services/child_protection.dart';
import '../services/server_features.dart';
import '../theme/app_theme.dart';
import 'child_home.dart';
import 'guardian_home.dart';
import 'register_screen.dart';

/// Shared by login and register: finish setting up after a successful sign-in.
Future<void> completeSignIn(BuildContext context, Map<String, dynamic> data) async {
  final role = data['role'] as String;
  await ServerFeatures.load(force: true);
  if (role == 'guardian') {
    try {
      final fcm = await FirebaseMessaging.instance.getToken();
      if (fcm != null) await ApiService.updateFcmToken(fcm);
    } catch (_) {
      // Push is best-effort; the dashboard still works without it.
    }
  } else {
    // Only a child who is already in a family gets this phone paired (device
    // token for the native sender). Otherwise ChildHome shows "Join your family".
    final link = await ChildProtection.checkLinked();
    if (link == LinkState.linked) await ChildProtection.syncNative(forcePair: true);
  }
  if (!context.mounted) return;
  Navigator.of(context).pushAndRemoveUntil(
    MaterialPageRoute(builder: (_) => role == 'guardian' ? const GuardianHome() : const ChildHome()),
    (_) => false,
  );
}

class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key, this.sessionExpired = false});

  /// Shows a "please sign in again" note when we got here from a 401.
  final bool sessionExpired;

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  final _formKey = GlobalKey<FormState>();
  final _emailCtrl = TextEditingController();
  final _passwordCtrl = TextEditingController();
  bool _loading = false;
  bool _obscure = true;
  String? _error;

  @override
  void dispose() {
    _emailCtrl.dispose();
    _passwordCtrl.dispose();
    super.dispose();
  }

  Future<void> _login() async {
    if (!_formKey.currentState!.validate()) return;
    FocusScope.of(context).unfocus();
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final data = await ApiService.login(
        email: _emailCtrl.text.trim(),
        password: _passwordCtrl.text,
      );
      if (!mounted) return;
      await completeSignIn(context, data);
    } on ApiException catch (e) {
      if (mounted) {
        setState(() => _error =
            e.statusCode == 401 || e.statusCode == 400 ? 'Wrong email or password.' : e.message);
      }
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final brand = context.brand;
    return Scaffold(
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(Space.xl),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 440),
              child: Form(
                key: _formKey,
                child: AutofillGroup(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      const SizedBox(height: Space.xl),
                      Center(
                        child: Container(
                          padding: const EdgeInsets.all(Space.lg + 2),
                          decoration: BoxDecoration(
                            color: context.colors.primaryContainer,
                            shape: BoxShape.circle,
                          ),
                          child: Icon(Icons.shield_rounded, size: 48, color: brand.guardian),
                        ),
                      ),
                      const SizedBox(height: Space.lg),
                      Text('CyberBully Guard',
                          style: context.text.headlineSmall, textAlign: TextAlign.center),
                      const SizedBox(height: Space.xs),
                      Text(
                        'Helping families keep online chats kind',
                        style: context.text.bodyMedium
                            ?.copyWith(color: context.colors.onSurfaceVariant),
                        textAlign: TextAlign.center,
                      ),
                      const SizedBox(height: Space.xxl),
                      if (widget.sessionExpired) ...[
                        _Banner(
                          icon: Icons.lock_clock_outlined,
                          text: 'Your session expired. Please sign in again.',
                          color: context.colors.secondaryContainer,
                          onColor: context.colors.onSecondaryContainer,
                        ),
                        const SizedBox(height: Space.lg),
                      ],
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
                          if (s.isEmpty) return 'Enter your email';
                          if (!s.contains('@')) return 'That doesn\'t look like an email';
                          return null;
                        },
                      ),
                      const SizedBox(height: Space.lg),
                      TextFormField(
                        controller: _passwordCtrl,
                        obscureText: _obscure,
                        textInputAction: TextInputAction.done,
                        autofillHints: const [AutofillHints.password],
                        onFieldSubmitted: (_) => _login(),
                        decoration: InputDecoration(
                          labelText: 'Password',
                          prefixIcon: const Icon(Icons.lock_outline),
                          suffixIcon: IconButton(
                            tooltip: _obscure ? 'Show password' : 'Hide password',
                            icon: Icon(_obscure
                                ? Icons.visibility_outlined
                                : Icons.visibility_off_outlined),
                            onPressed: () => setState(() => _obscure = !_obscure),
                          ),
                        ),
                        validator: (v) => (v == null || v.isEmpty) ? 'Enter your password' : null,
                      ),
                      if (_error != null) ...[
                        const SizedBox(height: Space.md),
                        _Banner(
                          icon: Icons.error_outline,
                          text: _error!,
                          color: context.colors.errorContainer,
                          onColor: context.colors.onErrorContainer,
                        ),
                      ],
                      const SizedBox(height: Space.xl),
                      FilledButton(
                        onPressed: _loading ? null : _login,
                        child: _loading
                            ? const SizedBox.square(
                                dimension: 20,
                                child: CircularProgressIndicator(strokeWidth: 2),
                              )
                            : const Text('Sign in'),
                      ),
                      const SizedBox(height: Space.sm),
                      TextButton(
                        onPressed: _loading
                            ? null
                            : () => Navigator.push(
                                  context,
                                  MaterialPageRoute(builder: (_) => const RegisterScreen()),
                                ),
                        child: const Text("Don't have an account? Create one"),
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

class _Banner extends StatelessWidget {
  const _Banner({
    required this.icon,
    required this.text,
    required this.color,
    required this.onColor,
  });

  final IconData icon;
  final String text;
  final Color color;
  final Color onColor;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      liveRegion: true,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: Space.md, vertical: Space.md),
        decoration: BoxDecoration(color: color, borderRadius: Radii.card),
        child: Row(
          children: [
            Icon(icon, color: onColor, size: 18),
            const SizedBox(width: Space.sm),
            Expanded(child: Text(text, style: TextStyle(color: onColor))),
          ],
        ),
      ),
    );
  }
}
