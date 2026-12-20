import 'package:flutter/material.dart';

import '../../services/protection_channel.dart';
import '../../theme/app_theme.dart';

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
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(Space.xl),
          children: [
            Center(
              child: Container(
                padding: const EdgeInsets.all(Space.xl),
                decoration: BoxDecoration(color: brand.childContainer, shape: BoxShape.circle),
                child: Icon(
                  _exempt ? Icons.battery_full_rounded : Icons.battery_saver_rounded,
                  size: 56,
                  color: brand.child,
                ),
              ),
            ),
            const SizedBox(height: Space.xl),
            Text(
              _exempt ? 'All set' : 'Keep protection running smoothly',
              style: context.text.headlineSmall,
              textAlign: TextAlign.center,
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
            const _Point(
              icon: Icons.bolt_outlined,
              title: 'Tiny battery cost',
              body: 'The app does nothing until a chat app shows a notification. '
                  'No timers, no location, no constant connection. Typically well '
                  'under 1% of battery a day.',
            ),
            const _Point(
              icon: Icons.filter_alt_outlined,
              title: 'Only chat apps',
              body: 'Banking, email, login codes and other apps are ignored on the phone itself.',
            ),
            const _Point(
              icon: Icons.lock_outline,
              title: 'Nothing on your lock screen',
              body: 'Message text is never shown in notifications.',
            ),
            const SizedBox(height: Space.xl),
            if (!_checking && !_exempt) ...[
              FilledButton(
                style: FilledButton.styleFrom(backgroundColor: brand.child),
                onPressed: _allow,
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
      ),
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
          Icon(icon, color: context.brand.child),
          const SizedBox(width: Space.md),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title, style: context.text.titleSmall),
                const SizedBox(height: 2),
                Text(body, style: context.text.bodyMedium),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
