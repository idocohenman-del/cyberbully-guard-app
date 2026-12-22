import 'dart:async';

import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../models/family.dart';
import '../services/api_service.dart';
import '../services/child_onboarding.dart' show kUnlinkedNotice;
import '../services/child_protection.dart';
import '../services/protection_channel.dart';
import '../services/server_features.dart';
import '../services/session.dart';
import '../theme/app_theme.dart';
import '../widgets/common.dart';
import 'child/battery_setup_screen.dart';
import 'child/join_family_view.dart';
import 'child/notification_access_sheet.dart';
import 'child/support_screen.dart';
import 'child/test_protection_screen.dart';
import 'settings_screen.dart';

/// The child's screen. Goal: calm and clear. It says whether protection is
/// on, what (if anything) needs fixing, and offers a way to ask for help.
/// It never shows message text or a running count of "bad" messages.
class ChildHome extends StatefulWidget {
  const ChildHome({super.key});

  @override
  State<ChildHome> createState() => _ChildHomeState();
}

class _ChildHomeState extends State<ChildHome> with WidgetsBindingObserver {
  bool? _linked; // null = still checking
  String? _linkError; // couldn't ask the server and nothing cached
  bool _syncStarted = false;
  String? _unlinkedNotice; // shown on the join screen after being removed
  ProtectionStatus _status = ProtectionStatus.unknown;
  bool _recentFlag = false; // a message was flagged while the app was open
  bool _askedBattery = false;

  StreamSubscription<bool>? _verdictSub;
  StreamSubscription<void>? _statusSub;
  StreamSubscription<RemoteMessage>? _pushSub;
  List<PendingCheckIn> _pending = const [];

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _verdictSub = ProtectionChannel.onVerdict.listen((flagged) {
      if (flagged && mounted) setState(() => _recentFlag = true);
    });
    _statusSub = ProtectionChannel.onStatusChanged.listen((_) => _refreshStatus());
    // A guardian's check-in arrived while the app is open: show it (no polling).
    try {
      _pushSub = FirebaseMessaging.onMessage.listen((_) => _loadPending());
    } catch (_) {
      // Firebase isn't initialised (widget tests): no live check-in pushes.
    }
    _init();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _verdictSub?.cancel();
    _statusSub?.cancel();
    _pushSub?.cancel();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    // Back from system settings (permission / battery): re-check. No polling.
    if (state == AppLifecycleState.resumed) {
      _refreshStatus();
      _loadPending();
    }
  }

  Future<void> _init() async {
    // A cached family id = linked last time: show protection right away and
    // let the server confirm. Nothing is paired before the child is linked.
    if (await Session.familyId() != null) {
      if (mounted) setState(() => _linked = true);
      _startProtection();
    }
    await _refreshStatus();
    await _checkLinked();
  }

  /// Pair this phone if needed (device token) and hand the native sender its
  /// token, app filter and the optional endpoints the server has. Idempotent.
  void _startProtection({bool forcePair = false}) {
    if (_syncStarted && !forcePair) return;
    _syncStarted = true;
    unawaited(ChildProtection.syncNative(forcePair: forcePair).then((_) async {
      await _refreshStatus();
      await _loadPending();
    }));
  }

  Future<void> _checkLinked() async {
    if (_checkingLink) return;
    if (mounted && _linkError != null) setState(() => _linkError = null);
    _checkingLink = true;
    final state =
        await ChildProtection.checkLinked().whenComplete(() => _checkingLink = false);
    if (!mounted) return;
    switch (state) {
      case LinkState.linked:
        setState(() => _linked = true);
        _afterLinked();
        if (_status.notLinked) _syncStarted = false; // stale native flag: configure again
        _startProtection();
        unawaited(_loadPending());
      case LinkState.notLinked:
        // Never joined, or the guardian removed this child: protection was
        // stopped by checkLinked(). Show the join screen.
        _syncStarted = false;
        setState(() {
          if (_linked == true) _unlinkedNotice = kUnlinkedNotice; // was linked a moment ago
          _linked = false;
          _pending = const [];
        });
        await _refreshStatus();
      case LinkState.unknown:
        // Offline: keep the cached answer. With none, say so and offer a retry.
        if (_linked == null) {
          setState(() => _linkError =
              'Couldn\'t reach the server to check your family. Check your internet and try again.');
        }
    }
  }

  Future<void> _onJoined(String familyId) async {
    await Session.setFamilyId(familyId);
    if (!mounted) return;
    setState(() => _linked = true);
    showSnack(context, 'Connected to your family. Protection is starting.');
    _afterLinked();
    // Now that the phone belongs to a family it can be paired (afresh).
    _startProtection(forcePair: true);
  }

  Future<void> _signOutFromJoin() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        icon: const Icon(Icons.logout),
        title: const Text('Sign out?'),
        content: const Text('You can sign in with another account afterwards.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
          FilledButton.tonal(
              onPressed: () => Navigator.pop(ctx, true), child: const Text('Sign out')),
        ],
      ),
    );
    if (ok != true) return;
    await ApiService.signOutOnServer().timeout(const Duration(seconds: 8), onTimeout: () {});
    await ProtectionChannel.clear();
    await Session.logout(); // main.dart navigates to login
  }

  bool _checkingLink = false;

  Future<void> _refreshStatus() async {
    final s = await ProtectionChannel.status();
    if (!mounted) return;
    setState(() => _status = s);
    // The native sender got "not linked" (400): the guardian may have removed
    // this child. Ask the server instead of showing "protected".
    if (s.notLinked && _linked == true && !_checkingLink) unawaited(_checkLinked());
  }

  Future<void> _loadPending() async {
    if (_linked != true || !ServerFeatures.has(ServerFeatures.checkinsPending)) return;
    try {
      final p = await ApiService.pendingCheckins();
      if (mounted) setState(() => _pending = p);
    } on ApiException {
      // Offline: try again next time the app opens.
    }
  }

  Future<void> _reply(PendingCheckIn c, String response) async {
    try {
      final notified = await ApiService.replyCheckin(c.id, response);
      if (!mounted) return;
      setState(() => _pending = _pending.where((p) => p.id != c.id).toList());
      showSnack(
        context,
        switch (response) {
          'ok' => 'Sent. ${c.from} will be glad to hear it.',
          'talk' => 'Sent. ${c.from} knows you\'d like to talk.',
          _ => notified > 0
              ? '${c.from} has been told. You did the right thing.'
              : 'Sent, but ${c.from}\'s phone may not get a notification. Call them or tell an adult you trust.',
        },
      );
    } on ApiException catch (e) {
      if (mounted) showSnack(context, e.message);
    }
  }

  Future<void> _sayOk() async {
    try {
      await ApiService.sendOkSignal();
      if (mounted) showSnack(context, 'Your guardian will see that you\'re OK.');
    } on ApiException catch (e) {
      if (mounted) showSnack(context, e.message);
    }
  }

  /// One-time nudges once the child is in a family.
  void _afterLinked() => unawaited(_requestNotificationPermission());

  /// Needed on Android 13+ for the native "please sign in again" notice.
  Future<void> _requestNotificationPermission() async {
    try {
      await FirebaseMessaging.instance.requestPermission();
    } catch (_) {}
  }

  Future<void> _enableAccess() async {
    await showNotificationAccessSheet(context);
    _askedBattery = false;
    await _refreshStatus();
  }

  Future<void> _openTest() async {
    await Navigator.push(
        context, MaterialPageRoute(builder: (_) => const TestProtectionScreen()));
    await _refreshStatus();
  }

  void _openSupport() => Navigator.push(
        context,
        MaterialPageRoute(
            builder: (_) => SupportScreen(onAskGuardian: _canAskHelp ? _askForHelp : null)),
      );

  static const _kBatteryPromptShown = 'battery_prompt_shown';

  /// Shows the battery explanation automatically once per install; after
  /// that it stays reachable from the checklist and Settings.
  Future<void> _maybeOfferBattery() async {
    if (_askedBattery || _status.batteryExempt || !_status.notificationAccess) return;
    _askedBattery = true;
    final prefs = await SharedPreferences.getInstance();
    if (prefs.getBool(_kBatteryPromptShown) ?? false) return;
    await prefs.setBool(_kBatteryPromptShown, true);
    if (!mounted) return;
    await Navigator.push(context, MaterialPageRoute(builder: (_) => const BatterySetupScreen()));
    await _refreshStatus();
  }

  /// Keeps anything queued natively: it is sent once the new token arrives.
  Future<void> _signInAgain() async {
    if (Session.token != null) {
      await Session.expire(); // main.dart shows the login screen
    } else {
      await Session.logout();
    }
  }

  @override
  Widget build(BuildContext context) {
    // Right after access is granted, explain the battery setting once.
    if (_linked == true && _status.notificationAccess && !_status.batteryExempt && !_askedBattery) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _maybeOfferBattery();
      });
    }

    return Scaffold(
      appBar: AppBar(
        title: const Text('CyberBully Guard'),
        actions: [
          IconButton(
            tooltip: 'Settings',
            icon: const Icon(Icons.settings_outlined),
            onPressed: () => Navigator.push(
              context,
              MaterialPageRoute(builder: (_) => const SettingsScreen()),
            ),
          ),
        ],
      ),
      body: ReadableWidth(child: SafeArea(
        child: StateSwitcher(
          stateKey: '${_linked}_${_linkError != null}',
          child: switch (_linked) {
            null => _linkError == null
                ? const LoadingView()
                : ErrorView(message: _linkError!, onRetry: _checkLinked),
            false => JoinFamilyView(onJoined: _onJoined, onSignOut: _signOutFromJoin, notice: _unlinkedNotice),
            true => _buildProtected(context),
          },
        ),
      )),
    );
  }

  // ── Linked: protection status ──────────────────────────────────────────────

  Widget _buildProtected(BuildContext context) {
    final s = _status;
    final brand = context.brand;
    final c = context.colors;

    final (IconData icon, String title, String body, Color tint) = s.authExpired
        ? (
            Icons.lock_clock_outlined,
            'Please sign in again',
            'Protection on this phone is paused (it was signed out or removed by your guardian). Signing in again turns it back on.',
            context.severity.medium,
          )
        : !s.notificationAccess
            ? (
                Icons.shield_outlined,
                'One step left',
                'Turn on notification access so CyberBully Guard can look out for you.',
                context.severity.medium,
              )
            : (
                Icons.verified_user_rounded,
                'You\'re protected',
                'If someone sends you something hurtful, your guardian gets a heads-up '
                    'so they can help. Your chats stay yours.',
                brand.child,
              );

    return RefreshIndicator(
      onRefresh: () async {
        await ProtectionChannel.flushNow();
        await _refreshStatus();
        await _checkLinked();
      },
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.all(Space.lg),
        children: [
          const SizedBox(height: Space.lg),
          Semantics(
            liveRegion: true,
            child: FadeSlideIn(
              child: Column(
                children: [
                  StatusOrb(
                    icon: icon,
                    color: tint,
                    pulse: !s.authExpired && s.notificationAccess,
                  ),
                  const SizedBox(height: Space.lg),
                  AnimatedSwitcher(
                    duration: Motion.of(context, Motion.medium),
                    child: Text(
                      title,
                      key: ValueKey<String>(title),
                      style: context.text.headlineSmall,
                      textAlign: TextAlign.center,
                    ),
                  ),
                  const SizedBox(height: Space.sm),
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: Space.lg),
                    child: Text(
                      body,
                      textAlign: TextAlign.center,
                      style: context.text.bodyLarge?.copyWith(color: c.onSurfaceVariant),
                    ),
                  ),
                ],
              ),
            ),
          ),
          AnimatedSize(
            duration: Motion.of(context, Motion.medium),
            curve: Motion.curve,
            child: s.helpPending
                ? Padding(
                    padding: const EdgeInsets.only(top: Space.lg),
                    child: Center(
                      child: _PendingPill(
                        text: s.helpQueuedAt == null
                            ? 'Help request waiting to send'
                            : 'Help request waiting to send · ${relativeTime(s.helpQueuedAt!)}',
                      ),
                    ),
                  )
                : const SizedBox(width: double.infinity),
          ),
          const SizedBox(height: Space.xl),
          if (s.authExpired)
            FilledButton(
              style: FilledButton.styleFrom(backgroundColor: brand.child),
              onPressed: _signInAgain,
              child: const Text('Sign in'),
            )
          else if (!s.notificationAccess)
            FilledButton.icon(
              style: FilledButton.styleFrom(backgroundColor: brand.child),
              onPressed: _enableAccess,
              icon: const Icon(Icons.settings),
              label: const Text('Turn on notification access'),
            ),
          for (final p in _pending) ...[
            const SizedBox(height: Space.lg),
            _CheckInCard(item: p, onReply: (r) => _reply(p, r)),
          ],
          if (_recentFlag && !s.authExpired) ...[
            const SizedBox(height: Space.lg),
            _KindNote(onHelp: _canAskHelp ? _askForHelp : null),
          ],
          if (!_recentFlag) ...[
            const SizedBox(height: Space.xl),
            FadeSlideIn(
              index: 1,
              child: _HelpCard(
                onHelp: _canAskHelp ? _askForHelp : null,
                onOk: _canAskHelp && ServerFeatures.has(ServerFeatures.checkinsPending)
                    ? _sayOk
                    : null,
                onSupport: _openSupport,
              ),
            ),
          ],
          const SectionHeader('CHECKLIST', inset: false),
          FadeSlideIn(
            index: 2,
            child: Card(
            child: Column(
              children: [
                _CheckRow(
                  ok: s.notificationAccess,
                  title: 'Notification access',
                  okText: 'On',
                  fixText: 'Turn on',
                  onFix: _enableAccess,
                ),
                const Divider(indent: 72),
                const _CheckRow(ok: true, title: 'Linked to your guardian', okText: 'Linked'),
                const Divider(indent: 72),
                _CheckRow(
                  ok: s.batteryExempt,
                  title: 'Works when the phone is resting',
                  okText: 'On',
                  fixText: 'Improve',
                  optional: true,
                  onFix: () async {
                    await Navigator.push(
                      context,
                      MaterialPageRoute(builder: (_) => const BatterySetupScreen()),
                    );
                    await _refreshStatus();
                  },
                ),
                const Divider(indent: 72),
                ListTile(
                  leading: IconBadge(
                    s.queued > 0 ? Icons.cloud_upload_outlined : Icons.sync_rounded,
                    color: s.queued > 0 ? context.brand.accent : c.onSurfaceVariant,
                  ),
                  title: const Text('Last check'),
                  subtitle: Text(_syncText(s)),
                ),
                const Divider(indent: 72),
                ListTile(
                  leading: IconBadge(Icons.fact_check_outlined, color: brand.child),
                  title: const Text('Test protection'),
                  subtitle: const Text('Check that alerts reach your guardian'),
                  trailing: Icon(Icons.chevron_right_rounded, color: c.onSurfaceVariant),
                  onTap: () {
                    tapFeedback();
                    _openTest();
                  },
                ),
              ],
            ),
          ),
          ),
          const SizedBox(height: Space.xl),
        ],
      ),
    );
  }

  String _syncText(ProtectionStatus s) {
    if (s.queued > 0) {
      return '${s.queued} waiting for internet. They\'ll be sent automatically.';
    }
    if (s.lastSentAt != null) return 'Working · ${relativeTime(s.lastSentAt!)}';
    if (s.lastHeartbeatAt != null) return 'Checked in ${relativeTime(s.lastHeartbeatAt!)}';
    return 'Waiting for the first message';
  }

  bool get _canAskHelp => ServerFeatures.has(ServerFeatures.helpRequest);

  Future<void> _askForHelp() async {
    final notified = await showModalBottomSheet<int>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (_) => const _HelpSheet(),
    );
    if (notified == null || !mounted) return;
    if (notified == _kHelpQueued) {
      showSnack(context, 'Saved. It will send as soon as you\'re online.');
      await _refreshStatus(); // shows the "waiting to send" pill
      return;
    }
    if (notified > 0) {
      showSnack(context, 'Your guardian has been told. You did the right thing.');
    } else {
      // Saved on the server, but no guardian phone could be reached by push.
      await showDialog<void>(
        context: context,
        builder: (ctx) => AlertDialog(
          icon: const Icon(Icons.call_outlined),
          title: const Text('Please call your guardian'),
          content: const Text('Your message was saved, but their phone may not get a '
              'notification right now. If you can, call them or tell an adult you trust. '
              'In danger? Call 100 (police) or 1201 (ERAN) to talk to someone.'),
          actions: [
            FilledButton(onPressed: () => Navigator.pop(ctx), child: const Text('OK')),
          ],
        ),
      );
    }
  }
}

/// "I need help", always visible near the top: one big button, a quieter
/// "I'm OK", and a way to the support page.
class _HelpCard extends StatelessWidget {
  const _HelpCard({required this.onHelp, required this.onOk, required this.onSupport});
  final VoidCallback? onHelp;
  final VoidCallback? onOk;
  final VoidCallback onSupport;

  @override
  Widget build(BuildContext context) {
    final brand = context.brand;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(Space.lg),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                IconBadge(Icons.chat_bubble_outline, color: brand.child, size: 36),
                const SizedBox(width: Space.md),
                Expanded(child: Text('Something bothering you?', style: context.text.titleMedium)),
              ],
            ),
            const SizedBox(height: Space.sm),
            Text(
              onHelp != null
                  ? 'Quietly let your guardian know you\'d like to talk. Nobody else is told.'
                  : 'Talk to your guardian or another adult you trust.',
              style: context.text.bodyMedium?.copyWith(color: context.colors.onSurfaceVariant),
            ),
            const SizedBox(height: Space.md),
            if (onHelp != null)
              FilledButton.icon(
                style: FilledButton.styleFrom(
                  backgroundColor: brand.child,
                  minimumSize: const Size.fromHeight(52),
                ),
                onPressed: () {
                  tapFeedback();
                  onHelp!();
                },
                icon: const Icon(Icons.volunteer_activism_outlined),
                label: const Text('I need help'),
              ),
            Wrap(
              alignment: WrapAlignment.center,
              spacing: Space.sm,
              children: [
                if (onOk != null)
                  TextButton.icon(
                    onPressed: onOk,
                    icon: const Icon(Icons.sentiment_satisfied_alt),
                    label: const Text('Let them know I\'m OK'),
                  ),
                TextButton.icon(
                  onPressed: onSupport,
                  icon: const Icon(Icons.forum_outlined),
                  label: const Text('Other ways to get support'),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _CheckRow extends StatelessWidget {
  const _CheckRow({
    required this.ok,
    required this.title,
    required this.okText,
    this.fixText,
    this.onFix,
    this.optional = false,
  });

  final bool ok;
  final String title;
  final String okText;
  final String? fixText;
  final VoidCallback? onFix;
  final bool optional;

  @override
  Widget build(BuildContext context) {
    final good = context.severity.safe;
    final warn = optional ? context.colors.onSurfaceVariant : context.severity.medium;
    return ListTile(
      leading: AnimatedSwitcher(
        duration: Motion.of(context, Motion.medium),
        transitionBuilder: (child, anim) => ScaleTransition(scale: anim, child: child),
        child: IconBadge(
          ok ? Icons.check_rounded : (optional ? Icons.lightbulb_outline : Icons.priority_high_rounded),
          key: ValueKey<bool>(ok),
          color: ok ? good : warn,
        ),
      ),
      title: Text(title),
      subtitle: Text(ok ? okText : (optional ? 'Recommended' : 'Needed')),
      trailing: ok || onFix == null
          ? null
          : FilledButton.tonal(
              style: FilledButton.styleFrom(
                minimumSize: const Size(48, 40),
                padding: const EdgeInsets.symmetric(horizontal: Space.lg),
              ),
              onPressed: () {
                tapFeedback();
                onFix!();
              },
              child: Text(fixText ?? 'Fix'),
            ),
    );
  }
}

/// Shown after a message was flagged while the child had the app open.
class _KindNote extends StatelessWidget {
  const _KindNote({required this.onHelp});
  final VoidCallback? onHelp;

  @override
  Widget build(BuildContext context) {
    return Card(
      color: context.brand.childContainer,
      child: Padding(
        padding: const EdgeInsets.all(Space.lg),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                IconBadge(Icons.favorite_rounded, color: context.brand.child, size: 36),
                const SizedBox(width: Space.md),
                Expanded(child: Text('You\'re not alone', style: context.text.titleMedium)),
              ],
            ),
            const SizedBox(height: Space.sm),
            const Text(
              'A message you got might have been unkind. Your guardian has been let '
              'know so they can support you. You haven\'t done anything wrong.',
            ),
            if (onHelp != null) ...[
              const SizedBox(height: Space.md),
              Align(
                alignment: AlignmentDirectional.centerStart,
                child: FilledButton.tonalIcon(
                  onPressed: onHelp,
                  icon: const Icon(Icons.volunteer_activism_outlined),
                  label: const Text('I need help'),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

/// _HelpSheet result: no connection, the request was queued on the phone.
const int _kHelpQueued = -1;

class _HelpSheet extends StatefulWidget {
  const _HelpSheet();

  @override
  State<_HelpSheet> createState() => _HelpSheetState();
}

class _HelpSheetState extends State<_HelpSheet> {
  final _note = TextEditingController();
  bool _sending = false;
  String? _error;

  @override
  void dispose() {
    _note.dispose();
    super.dispose();
  }

  Future<void> _send() async {
    setState(() {
      _sending = true;
      _error = null;
    });
    try {
      final notified = await ApiService.sendHelpRequest(note: _note.text);
      if (mounted) Navigator.pop(context, notified);
    } on ApiException catch (e) {
      if (!mounted) return;
      if (e.message == ApiService.helpQueuedMessage) {
        // Offline: the phone keeps it and sends it later. Not an error.
        Navigator.pop(context, _kHelpQueued);
        return;
      }
      setState(() => _error = e.message);
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.fromLTRB(
          Space.xl, 0, Space.xl, MediaQuery.viewInsetsOf(context).bottom + Space.xl),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              IconBadge(Icons.volunteer_activism_outlined, color: context.brand.child),
              const SizedBox(width: Space.md),
              Expanded(child: Text('Ask your guardian for help', style: context.text.titleLarge)),
            ],
          ),
          const SizedBox(height: Space.md),
          const Text('They\'ll get a notification that you\'d like to talk. '
              'You can add a short note if you want.'),
          const SizedBox(height: Space.lg),
          TextField(
            controller: _note,
            maxLength: 140,
            maxLines: 3,
            minLines: 2,
            decoration: const InputDecoration(
              hintText: 'Optional note',
              helperText: 'Only your guardian sees it, inside their app',
            ),
          ),
          if (_error != null)
            Padding(
              padding: const EdgeInsets.only(bottom: Space.md),
              child: TonalBanner(
                icon: Icons.error_outline,
                text: _error!,
                color: context.colors.errorContainer,
                onColor: context.colors.onErrorContainer,
              ),
            ),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: context.brand.child),
            onPressed: _sending ? null : _send,
            child: _sending
                ? const SizedBox.square(
                    dimension: 20, child: CircularProgressIndicator(strokeWidth: 2))
                : const Text('Send'),
          ),
        ],
      ),
    );
  }
}

/// A guardian's check-in, answered with one tap.
class _CheckInCard extends StatelessWidget {
  const _CheckInCard({required this.item, required this.onReply});
  final PendingCheckIn item;
  final ValueChanged<String> onReply;

  @override
  Widget build(BuildContext context) {
    return Card(
      color: context.brand.childContainer,
      child: Padding(
        padding: const EdgeInsets.all(Space.lg),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                IconBadge(Icons.waving_hand_outlined, color: context.brand.child, size: 36),
                const SizedBox(width: Space.md),
                Expanded(child: Text('${item.from} checked in', style: context.text.titleMedium)),
              ],
            ),
            const SizedBox(height: Space.sm),
            Text(item.message, style: context.text.bodyLarge),
            const SizedBox(height: Space.md),
            Wrap(
              spacing: Space.sm,
              runSpacing: Space.sm,
              children: [
                FilledButton.tonalIcon(
                  onPressed: () {
                    tapFeedback();
                    onReply('ok');
                  },
                  icon: const Icon(Icons.sentiment_satisfied_alt, size: 18),
                  label: const Text('I\'m OK'),
                ),
                FilledButton.tonalIcon(
                  onPressed: () {
                    tapFeedback();
                    onReply('talk');
                  },
                  icon: const Icon(Icons.chat_outlined, size: 18),
                  label: const Text('Can we talk?'),
                ),
                OutlinedButton.icon(
                  onPressed: () {
                    tapFeedback();
                    onReply('help');
                  },
                  icon: const Icon(Icons.volunteer_activism_outlined, size: 18),
                  label: const Text('I need help'),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

/// Calm pill: an "I need help" is saved on the phone and will be sent when
/// the internet is back (native status helpPending).
class _PendingPill extends StatelessWidget {
  const _PendingPill({required this.text});
  final String text;

  @override
  Widget build(BuildContext context) {
    final brand = context.brand;
    return Semantics(
      liveRegion: true,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: Space.md, vertical: Space.sm),
        decoration: BoxDecoration(
          color: brand.accentContainer,
          borderRadius: Radii.chip,
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.schedule, size: 18, color: context.readable(brand.accent)),
            const SizedBox(width: Space.sm),
            Flexible(
              child: Text(
                text,
                style: context.text.labelLarge?.copyWith(color: context.readable(brand.accent)),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
