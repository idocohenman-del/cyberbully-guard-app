import 'package:flutter/material.dart';

import 'package:firebase_messaging/firebase_messaging.dart';

import '../services/api_service.dart';
import '../services/app_settings.dart';
import '../services/protection_channel.dart';
import '../services/server_features.dart';
import '../services/session.dart';
import '../theme/app_theme.dart';
import '../widgets/common.dart';
import 'child/battery_setup_screen.dart';
import 'guardian/devices_screen.dart';
import 'guardian/family_settings_screen.dart';
import 'guardian/guardians_screen.dart';

class SettingsScreen extends StatelessWidget {
  const SettingsScreen({super.key});

  Future<void> _signOut(BuildContext context) async {
    final child = !Session.isGuardian;
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        icon: child ? const Icon(Icons.shield_outlined) : null,
        title: Text(child ? 'Stop protection on this phone?' : 'Sign out?'),
        content: Text(child
            ? 'Signing out unpairs this phone. CyberBully Guard stops checking messages here, '
                'and anything still waiting to be sent is dropped.\n\n'
                'Your guardian will see that protection is off. To turn it back on, sign in again '
                'on this phone.'
            : 'You will stop receiving alerts on this phone until you sign in again.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
          child
              ? FilledButton(
                  style: FilledButton.styleFrom(backgroundColor: Theme.of(ctx).colorScheme.error),
                  onPressed: () => Navigator.pop(ctx, true),
                  child: const Text('Sign out and stop'))
              : FilledButton.tonal(
                  onPressed: () => Navigator.pop(ctx, true), child: const Text('Sign out')),
        ],
      ),
    );
    if (ok != true) return;
    String? fcm;
    if (!child) {
      try {
        fcm = await FirebaseMessaging.instance.getToken();
      } catch (_) {}
    }
    // Ends this phone's session (and on a child's phone, its device token) on
    // the server. Best effort: signing out locally never waits on the network.
    await ApiService.signOutOnServer(fcmToken: fcm)
        .timeout(const Duration(seconds: 8), onTimeout: () {});
    if (child) await ProtectionChannel.clear();
    await Session.logout(); // main.dart navigates to login
  }

  Future<void> _signOutEverywhere(BuildContext context) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        icon: const Icon(Icons.phonelink_erase_outlined),
        title: const Text('Sign out on every phone?'),
        content: const Text('Use this if a phone was lost or someone else knows your password. '
            'Every phone signed in to this account is signed out, including this one.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Sign out everywhere')),
        ],
      ),
    );
    if (ok != true || !context.mounted) return;
    try {
      await ApiService.logoutEverywhere();
    } on ApiException catch (e) {
      if (context.mounted) showSnack(context, e.message);
      return;
    }
    if (!Session.isGuardian) await ProtectionChannel.clear();
    await Session.logout();
  }

  Future<void> _deleteAccount(BuildContext context) async {
    final pw = await promptText(
      context,
      icon: Icons.warning_amber_rounded,
      destructive: true,
      title: 'Delete your account?',
      body: Session.isGuardian
          ? 'Your account is deleted permanently. If another guardian shares your family, '
              'they keep it; otherwise the family, its alerts and check-ins are deleted too.'
          : 'Your account, your alerts and check-ins are deleted permanently. '
              'Protection on this phone stops.',
      label: 'Your password',
      obscure: true,
      confirmLabel: 'Delete forever',
    );
    if (pw == null || pw.isEmpty || !context.mounted) return;
    try {
      await ApiService.deleteAccount(pw);
    } on ApiException catch (e) {
      if (context.mounted) showSnack(context, e.statusCode == 401 ? 'Wrong password.' : e.message);
      return;
    }
    if (!Session.isGuardian) await ProtectionChannel.clear();
    await Session.logout();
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
            if (ServerFeatures.has(ServerFeatures.familySettings) ||
                ServerFeatures.has(ServerFeatures.guardians) ||
                ServerFeatures.has(ServerFeatures.devices)) ...[
              const SectionHeader('FAMILY'),
              if (ServerFeatures.has(ServerFeatures.familySettings))
                ListTile(
                  leading: const Icon(Icons.tune),
                  title: const Text('Alerts & quiet times'),
                  subtitle: const Text('Sensitivity, quiet hours, school hours, summaries, apps'),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () => Navigator.push(context,
                      MaterialPageRoute(builder: (_) => const FamilySettingsScreen())),
                ),
              if (ServerFeatures.has(ServerFeatures.guardians))
                ListTile(
                  leading: const Icon(Icons.supervisor_account_outlined),
                  title: const Text('Guardians'),
                  subtitle: const Text('Invite a second parent or join a family'),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () => Navigator.push(
                      context, MaterialPageRoute(builder: (_) => const GuardiansScreen())),
                ),
              if (ServerFeatures.has(ServerFeatures.devices))
                ListTile(
                  leading: const Icon(Icons.phone_android),
                  title: const Text('Children\'s phones'),
                  subtitle: const Text('Protection status, remove a lost phone'),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () => Navigator.push(
                      context, MaterialPageRoute(builder: (_) => const DevicesScreen())),
                ),
            ],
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
          if (ServerFeatures.has(ServerFeatures.refreshToken)) ...[
            ListTile(
              leading: const Icon(Icons.phonelink_erase_outlined),
              title: const Text('Sign out on every phone'),
              onTap: () => _signOutEverywhere(context),
            ),
            ListTile(
              leading: Icon(Icons.delete_forever_outlined, color: context.colors.error),
              title: const Text('Delete account'),
              onTap: () => _deleteAccount(context),
            ),
          ],
          const SizedBox(height: Space.xl),
        ],
      ),
    );
  }
}
