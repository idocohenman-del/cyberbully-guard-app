import 'package:flutter/material.dart';

import '../services/app_settings.dart';
import '../services/protection_channel.dart';
import '../services/session.dart';
import '../theme/app_theme.dart';
import '../widgets/common.dart';
import 'child/battery_setup_screen.dart';

class SettingsScreen extends StatelessWidget {
  const SettingsScreen({super.key});

  Future<void> _signOut(BuildContext context) async {
    final child = !Session.isGuardian;
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Sign out?'),
        content: Text(child
            ? 'Protection on this phone stops until you sign in again. '
                'Your guardian will be able to see that it is off.'
            : 'You will stop receiving alerts on this phone until you sign in again.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
          FilledButton.tonal(
              onPressed: () => Navigator.pop(ctx, true), child: const Text('Sign out')),
        ],
      ),
    );
    if (ok != true) return;
    if (child) await ProtectionChannel.clear();
    await Session.logout(); // main.dart navigates to login
  }

  @override
  Widget build(BuildContext context) {
    final guardian = Session.isGuardian;
    return Scaffold(
      appBar: AppBar(title: const Text('Settings')),
      body: ListView(
        children: [
          const SectionHeader('APPEARANCE'),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: Space.lg),
            child: ValueListenableBuilder<ThemeMode>(
              valueListenable: AppSettings.themeMode,
              builder: (_, mode, __) => SegmentedButton<ThemeMode>(
                segments: const [
                  ButtonSegment(
                      value: ThemeMode.system,
                      icon: Icon(Icons.brightness_auto_outlined),
                      label: Text('System')),
                  ButtonSegment(
                      value: ThemeMode.light,
                      icon: Icon(Icons.light_mode_outlined),
                      label: Text('Light')),
                  ButtonSegment(
                      value: ThemeMode.dark,
                      icon: Icon(Icons.dark_mode_outlined),
                      label: Text('Dark')),
                ],
                selected: {mode},
                onSelectionChanged: (s) => AppSettings.setThemeMode(s.first),
              ),
            ),
          ),
          if (guardian) ...[
            const SectionHeader('PRIVACY'),
            ValueListenableBuilder<bool>(
              valueListenable: AppSettings.hidePreviews,
              builder: (_, hide, __) => SwitchListTile(
                secondary: const Icon(Icons.visibility_off_outlined),
                title: const Text('Hide message previews'),
                subtitle: const Text('Show message text only when you open an alert'),
                value: hide,
                onChanged: AppSettings.setHidePreviews,
              ),
            ),
          ] else ...[
            const SectionHeader('PROTECTION'),
            ListTile(
              leading: const Icon(Icons.notifications_active_outlined),
              title: const Text('Notification access'),
              subtitle: const Text('Lets the app read message notifications'),
              trailing: const Icon(Icons.open_in_new, size: 18),
              onTap: ProtectionChannel.openNotificationAccessSettings,
            ),
            ListTile(
              leading: const Icon(Icons.battery_saver_outlined),
              title: const Text('Battery & background'),
              subtitle: const Text('Keep protection reliable with little battery use'),
              trailing: const Icon(Icons.chevron_right),
              onTap: () => Navigator.push(
                context,
                MaterialPageRoute(builder: (_) => const BatterySetupScreen()),
              ),
            ),
          ],
          const SectionHeader('ABOUT'),
          ListTile(
            leading: const Icon(Icons.privacy_tip_outlined),
            title: const Text('How your data is handled'),
            onTap: () => showDialog<void>(
              context: context,
              builder: (ctx) => AlertDialog(
                title: const Text('Privacy'),
                content: const SingleChildScrollView(
                  child: Text(
                    '• Only messaging and social apps are read. Banking, email, '
                    'login codes and other apps never leave the phone.\n\n'
                    '• Each message is checked by the server. Safe messages are '
                    'not stored.\n\n'
                    '• Only messages flagged as hurtful are kept, shortened, '
                    'for up to 30 days. Guardians can delete them at any time.\n\n'
                    '• Message text is never shown in phone notifications or on '
                    'the lock screen.',
                  ),
                ),
                actions: [
                  TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('OK')),
                ],
              ),
            ),
          ),
          const Divider(height: Space.xl),
          ListTile(
            leading: Icon(Icons.logout, color: context.colors.error),
            title: Text('Sign out', style: TextStyle(color: context.colors.error)),
            onTap: () => _signOut(context),
          ),
          const SizedBox(height: Space.xl),
        ],
      ),
    );
  }
}
