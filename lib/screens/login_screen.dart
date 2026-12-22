import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../services/api_service.dart';
import '../services/child_protection.dart';
import '../services/server_features.dart';
import '../theme/app_theme.dart';
import '../widgets/common.dart';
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
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.light,
      child: Scaffold(
        body: LayoutBuilder(
          builder: (context, box) => SingleChildScrollView(
            keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
            child: ConstrainedBox(
              constraints: BoxConstraints(minHeight: box.maxHeight),
              child: Column(
                children: [
                  const AuthHeader(
                    title: 'CyberBully Guard',
                    subtitle: 'Helping families keep online chats kind',
                    footer: Wrap(
                      alignment: WrapAlignment.center,
                      spacing: Space.sm,
                      runSpacing: Space.sm,
                      children: [
                        HeroPill(icon: Icons.notifications_active_outlined, label: 'Only hurtful messages'),
                        HeroPill(icon: Icons.lock_outline, label: 'Private by design'),
                        HeroPill(icon: Icons.family_restroom, label: 'Made for families'),
                      ],
                    ),
                  ),
                  Transform.translate(
                    offset: const Offset(0, -40),
                    child: Center(
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 440),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(horizontal: Space.lg),
                          child: FadeSlideIn(
                            index: 1,
                            child: _formCard(context),
                          ),
                        ),
                      ),
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(Space.xl, 0, Space.xl, Space.xl),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(Icons.lock_outline_rounded,
                            size: 14, color: context.colors.onSurfaceVariant),
                        const SizedBox(width: Space.xs),
                        Flexible(
                          child: Text(
                            'Your family\'s data stays private',
                            textAlign: TextAlign.center,
                            style: context.text.bodySmall
                                ?.copyWith(color: context.colors.onSurfaceVariant),
                          ),
                        ),
                      ],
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

  Widget _formCard(BuildContext context) {
    return DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: Radii.card,
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: context.isDark ? 0.30 : 0.08),
            blurRadius: 30,
            offset: const Offset(0, 12),
          ),
        ],
      ),
      child: Card(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(Space.xl, Space.xl, Space.xl, Space.lg),
        child: Form(
          key: _formKey,
          child: AutofillGroup(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text('Welcome back', style: context.text.titleLarge),
                const SizedBox(height: Space.xs),
                Text(
                  'Sign in to continue',
                  style: context.text.bodyMedium?.copyWith(color: context.colors.onSurfaceVariant),
                ),
                const SizedBox(height: Space.xl),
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
                      icon: AnimatedSwitcher(
                        duration: Motion.of(context, const Duration(milliseconds: 150)),
                        child: Icon(
                          _obscure ? Icons.visibility_outlined : Icons.visibility_off_outlined,
                          key: ValueKey<bool>(_obscure),
                        ),
                      ),
                      onPressed: () => setState(() => _obscure = !_obscure),
                    ),
                  ),
                  validator: (v) => (v == null || v.isEmpty) ? 'Enter your password' : null,
                ),
                AnimatedSize(
                  duration: Motion.of(context, Motion.medium),
                  curve: Motion.curve,
                  child: _error == null
                      ? const SizedBox(width: double.infinity)
                      : Padding(
                          padding: const EdgeInsets.only(top: Space.md),
                          child: _Banner(
                            icon: Icons.error_outline,
                            text: _error!,
                            color: context.colors.errorContainer,
                            onColor: context.colors.onErrorContainer,
                          ),
                        ),
                ),
                const SizedBox(height: Space.xl),
                FilledButton(
                  onPressed: _loading
                      ? null
                      : () {
                          tapFeedback();
                          _login();
                        },
                  child: AnimatedSwitcher(
                    duration: Motion.of(context, const Duration(milliseconds: 180)),
                    child: _loading
                        ? const SizedBox.square(
                            key: ValueKey('loading'),
                            dimension: 22,
                            child: CircularProgressIndicator(strokeWidth: 2.5),
                          )
                        : const Row(
                            key: ValueKey('idle'),
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text('Sign in'),
                              SizedBox(width: Space.sm),
                              Icon(Icons.arrow_forward_rounded, size: 20),
                            ],
                          ),
                  ),
                ),
                const SizedBox(height: Space.md),
                Row(
                  children: [
                    const Expanded(child: Divider()),
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: Space.md),
                      child: Text('New here?',
                          style: context.text.labelMedium
                              ?.copyWith(color: context.colors.onSurfaceVariant)),
                    ),
                    const Expanded(child: Divider()),
                  ],
                ),
                const SizedBox(height: Space.md),
                OutlinedButton(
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
  Widget build(BuildContext context) =>
      TonalBanner(icon: icon, text: text, color: color, onColor: onColor);
}
