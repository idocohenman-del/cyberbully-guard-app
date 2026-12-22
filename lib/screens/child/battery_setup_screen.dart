import 'package:flutter/material.dart';

import '../../services/protection_channel.dart';
import '../../theme/app_theme.dart';
import '../../widgets/common.dart';

/// Explains, before asking, why the app wants to be excluded from battery
/// optimisation, then shows the system dialog. Shown once during setup and
/// reachable from Settings.
class BatterySetupScreen extends StatefulWidget {
  const BatterySetupScreen({super.key});

  @override
  State<BatterySetupScreen> createState() => _BatterySetupScreenState();
}

class _BatterySetupScreenState extends State<BatterySetupScreen> with WidgetsBindingObserver {
  bool _exempt = false;
  bool _checking = true;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _check();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _check();
  }

  Future<void> _check() async {
    final s = await ProtectionChannel.status();
    if (mounted) {
      setState(() {
        _exempt = s.batteryExempt;
        _checking = false;
      });
    }
  }

  Future<void> _allow() async {
    final shown = await ProtectionChannel.requestBatteryExemption();
    if (!shown) await ProtectionChannel.openBatterySettings();
    // Result is picked up in didChangeAppLifecycleState when we come back.
  }

  @override
  Widget build(BuildContext context) {
    final brand = context.brand;
    final c = context.colors;
    return Scaffold(
      appBar: AppBar(title: const Text('Battery & background')),
      body: ReadableWidth(child: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(Space.xl),
          children: [
            Center(
              child: StatusOrb(
                icon: _exempt ? Icons.battery_full_rounded : Icons.battery_saver_rounded,
                color: _exempt ? brand.child : brand.accent,
                pulse: !_exempt,
                size: 136,
              ),
            ),
            const SizedBox(height: Space.xl),
            AnimatedSwitcher(
              duration: Motion.of(context, Motion.medium),
              child: Text(
                _exempt ? 'All set' : 'Keep protection running smoothly',
                key: ValueKey<bool>(_exempt),
                style: context.text.headlineSmall,
                textAlign: TextAlign.center,
              ),
            ),
            const SizedBox(height: Space.md),
            Text(
              _exempt
                  ? 'CyberBully Guard can send alerts even when your phone is resting. '
                      'You can change this any time in system settings.'
                  : 'When your phone rests, Android pauses internet for most apps. '
                      'Allowing CyberBully Guard to run in the background means a '
                      'worrying message reaches your guardian right away, not hours later.',
              style: context.text.bodyLarge?.copyWith(color: c.onSurfaceVariant),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: Space.xl),
            Card(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(Space.lg, Space.lg, Space.lg, 0),
                child: Column(
                  children: const [
            _Point(
              icon: Icons.bolt_outlined,
              title: 'Tiny battery cost',
              body: 'The app does nothing until a chat app shows a notification. '
                  'No timers, no location, no constant connection. Typically well '
                  'under 1% of battery a day.',
            ),
            _Point(
              icon: Icons.filter_alt_outlined,
              title: 'Only chat apps',
              body: 'Banking, email, login codes and other apps are ignored on the phone itself.',
            ),
            _Point(
              icon: Icons.lock_outline,
              title: 'Nothing on your lock screen',
              body: 'Message text is never shown in notifications.',
            ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: Space.lg),
            // How it goes, as a 1-2-3 stepper that completes once allowed.
            Card(
              child: Padding(
                padding: const EdgeInsets.all(Space.lg),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    StepProgress(done: _exempt ? 3 : 0, total: 3, color: brand.child),
                    const SizedBox(height: Space.lg),
                    StepList(
                      color: brand.child,
                      current: _exempt ? 3 : 0,
                      steps: const [
                        'Tap "Allow in background" below.',
                        'Android asks you to confirm: choose "Allow".',
                        'Come back here. This screen updates by itself.',
                      ],
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: Space.xl),
            if (!_checking && !_exempt) ...[
              FilledButton(
                style: FilledButton.styleFrom(backgroundColor: brand.child),
                onPressed: () {
                  tapFeedback();
                  _allow();
                },
                child: const Text('Allow in background'),
              ),
              const SizedBox(height: Space.sm),
              Text(
                'Android will ask you to confirm. Choose "Allow".',
                style: context.text.bodySmall?.copyWith(color: c.onSurfaceVariant),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: Space.md),
              TextButton(
                onPressed: () => Navigator.pop(context),
                child: const Text('Not now'),
              ),
            ] else if (_exempt)
              FilledButton(
                style: FilledButton.styleFrom(backgroundColor: brand.child),
                onPressed: () => Navigator.pop(context),
                child: const Text('Done'),
              ),
          ],
        ),
      )),
    );
  }
}

class _Point extends StatelessWidget {
  const _Point({required this.icon, required this.title, required this.body});
  final IconData icon;
  final String title;
  final String body;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: Space.lg),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          IconBadge(icon, color: context.brand.child, size: 36),
          const SizedBox(width: Space.md),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title, style: context.text.titleSmall),
                const SizedBox(height: Space.xxs),
                Text(body, style: context.text.bodyMedium),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
