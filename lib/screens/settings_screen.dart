import 'package:flutter/material.dart';

import 'package:firebase_messaging/firebase_messaging.dart';

import '../services/api_service.dart';
import '../services/app_settings.dart';
import '../services/protection_channel.dart';
import '../services/server_features.dart';
import '../services/session.dart';
import '../theme/app_theme.dart';
import '../widgets/common.dart';
import 'about_privacy_screen.dart';
import 'account/export_screen.dart';
import 'child/battery_setup_screen.dart';
import 'guardian/devices_screen.dart';
import 'guardian/family_settings_screen.dart';
import 'guardian/guardians_screen.dart';
import 'guardian/help_history_screen.dart';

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
    final brand = context.brand;
    final c = context.colors;
    var i = 0; // entrance stagger order
    return Scaffold(
      appBar: AppBar(title: const Text('Settings')),
      body: ReadableWidth(child: ListView(
        padding: const EdgeInsets.only(bottom: Space.xxl),
        children: [
          FadeSlideIn(
            index: i++,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(Space.lg, Space.sm, Space.lg, 0),
              child: GradientHero(
                icon: guardian ? Icons.shield_rounded : Icons.verified_user_rounded,
                title: guardian ? 'Guardian account' : 'This phone is protected',
                subtitle: guardian
                    ? 'Alerts, family and privacy settings'
                    : 'Protection settings for this phone',
                gradient: guardian ? brand.heroGradient : brand.calmGradient,
              ),
            ),
          ),
          const SectionHeader('APPEARANCE'),
          FadeSlideIn(
            index: i++,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: Space.lg),
              child: ValueListenableBuilder<ThemeMode>(
                valueListenable: AppSettings.themeMode,
                builder: (_, mode, _) => AdaptiveSegments(
                child: SegmentedButton<ThemeMode>(
                  showSelectedIcon: false,
                  style: ButtonStyle(
                    minimumSize: const WidgetStatePropertyAll(Size(0, 48)),
                    shape: WidgetStatePropertyAll(
                      RoundedRectangleBorder(borderRadius: Radii.field),
                    ),
                  ),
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
                  onSelectionChanged: (s) {
                    selectFeedback();
                    AppSettings.setThemeMode(s.first);
                  },
                ),
              ),
              ),
            ),
          ),
          if (guardian) ...[
            const SectionHeader('PRIVACY'),
            FadeSlideIn(
              index: i++,
              child: SettingsGroup(
                children: [
                  ValueListenableBuilder<bool>(
                    valueListenable: AppSettings.hidePreviews,
                    builder: (_, hide, _) => SwitchListTile(
                      contentPadding:
                          const EdgeInsets.symmetric(horizontal: Space.lg, vertical: Space.xs),
                      secondary: IconBadge(Icons.visibility_off_outlined, color: c.primary),
                      title: const Text('Hide message previews'),
                      subtitle: const Text('Show message text only when you open an alert'),
                      value: hide,
                      onChanged: (v) {
                        selectFeedback();
                        AppSettings.setHidePreviews(v);
                      },
                    ),
                  ),
                ],
              ),
            ),
            if (ServerFeatures.has(ServerFeatures.familySettings) ||
                ServerFeatures.has(ServerFeatures.guardians) ||
                ServerFeatures.has(ServerFeatures.devices)) ...[
              const SectionHeader('FAMILY'),
              FadeSlideIn(
                index: i++,
                child: SettingsGroup(
                  children: [
                    if (ServerFeatures.has(ServerFeatures.familySettings))
                      SettingsTile(
                        icon: Icons.tune,
                        color: c.primary,
                        title: 'Alerts & quiet times',
                        subtitle: 'Sensitivity, quiet hours, school hours, summaries, apps',
                        onTap: () => Navigator.push(context,
                            MaterialPageRoute(builder: (_) => const FamilySettingsScreen())),
                      ),
                    if (ServerFeatures.has(ServerFeatures.guardians))
                      SettingsTile(
                        icon: Icons.supervisor_account_outlined,
                        color: brand.accent,
                        title: 'Guardians',
                        subtitle: 'Invite a second guardian or join a family',
                        onTap: () => Navigator.push(
                            context, MaterialPageRoute(builder: (_) => const GuardiansScreen())),
                      ),
                    if (ServerFeatures.has(ServerFeatures.checkins)) SettingsTile(icon: Icons.volunteer_activism_outlined, color: brand.child, title: 'Help requests', subtitle: 'Every time your child asked for help', onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const HelpHistoryScreen()))),
                    if (ServerFeatures.has(ServerFeatures.devices))
                      SettingsTile(
                        icon: Icons.phone_android,
                        color: brand.child,
                        title: 'Children\'s phones',
                        subtitle: 'Protection status, remove a lost phone',
                        onTap: () => Navigator.push(
                            context, MaterialPageRoute(builder: (_) => const DevicesScreen())),
                      ),
                  ],
                ),
              ),
            ],
          ] else ...[
            const SectionHeader('PROTECTION'),
            FadeSlideIn(
              index: i++,
              child: SettingsGroup(
                children: [
                  SettingsTile(
                    icon: Icons.notifications_active_outlined,
                    color: brand.child,
                    title: 'Notification access',
                    subtitle: 'Lets the app read message notifications',
                    external: true,
                    onTap: ProtectionChannel.openNotificationAccessSettings,
                  ),
                  SettingsTile(
                    icon: Icons.battery_saver_outlined,
                    color: brand.accent,
                    title: 'Battery & background',
                    subtitle: 'Keep protection reliable with little battery use',
                    onTap: () => Navigator.push(
                      context,
                      MaterialPageRoute(builder: (_) => const BatterySetupScreen()),
                    ),
                  ),
                ],
              ),
            ),
          ],
          const SectionHeader('ABOUT'),
          FadeSlideIn(
            index: i++,
            child: SettingsGroup(
              children: [
                SettingsTile(icon: Icons.shield_outlined, color: c.secondary, title: 'About & privacy', subtitle: 'What is collected, kept and for how long', onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const AboutPrivacyScreen()))),
                SettingsTile(
                  icon: Icons.privacy_tip_outlined,
                  color: c.secondary,
                  title: 'How your data is handled',
                  onTap: () => showDialog<void>(
                    context: context,
                    builder: (ctx) => AlertDialog(
                      icon: const Icon(Icons.privacy_tip_outlined),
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
              ],
            ),
          ),
          const SectionHeader('ACCOUNT'),
          FadeSlideIn(
            index: i++,
            child: SettingsGroup(
              children: [
                if (ServerFeatures.has('GET /auth/export')) SettingsTile(icon: Icons.download_outlined, color: c.secondary, title: 'Download my data', onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const ExportScreen()))),
                SettingsTile(
                  icon: Icons.logout,
                  title: 'Sign out',
                  destructive: true,
                  onTap: () => _signOut(context),
                ),
                if (ServerFeatures.has(ServerFeatures.refreshToken)) ...[
                  SettingsTile(
                    icon: Icons.phonelink_erase_outlined,
                    color: c.onSurfaceVariant,
                    title: 'Sign out on every phone',
                    onTap: () => _signOutEverywhere(context),
                  ),
                  SettingsTile(
                    icon: Icons.delete_forever_outlined,
                    title: 'Delete account',
                    destructive: true,
                    onTap: () => _deleteAccount(context),
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(height: Space.xl),
        ],
      )),
    );
  }
}
