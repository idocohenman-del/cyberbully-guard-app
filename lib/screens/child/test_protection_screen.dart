import 'package:flutter/material.dart';

import '../../services/api_service.dart';
import '../../services/protection_channel.dart';
import '../../services/protection_test.dart';
import '../../theme/app_theme.dart';
import '../../widgets/common.dart';
import 'notification_access_sheet.dart';

/// "Test protection": lets one phone check the whole chain without anyone
/// having to send the child a hurtful message. First what the phone knows
/// (permission, listener, sign-in, battery), then a round trip through the
/// server (POST /alerts/test) that ends with a notification marked TEST on
/// the guardian's phone. No message from this phone is sent.
class TestProtectionScreen extends StatefulWidget {
  const TestProtectionScreen({super.key});

  @override
  State<TestProtectionScreen> createState() => _TestProtectionScreenState();
}

class _TestProtectionScreenState extends State<TestProtectionScreen> {
  List<ProtectionCheck> _local = const [];
  List<ProtectionCheck> _server = const [];
  bool _running = false;
  bool _ran = false;
  String? _serverError;

  @override
  void initState() {
    super.initState();
    _refreshLocal();
  }

  Future<void> _refreshLocal() async {
    final s = await ProtectionChannel.status();
    if (mounted) setState(() => _local = ProtectionTest.local(s));
  }

  Future<void> _run() async {
    setState(() {
      _running = true;
      _serverError = null;
      _server = const [];
    });
    await _refreshLocal();
    try {
      final r = await ApiService.sendTestAlert();
      if (!mounted) return;
      setState(() => _server = ProtectionTest.server(r));
      await ProtectionChannel.flushNow(); // anything queued goes out on the same wake-up
    } on ApiException catch (e) {
      if (mounted) setState(() => _serverError = e.message);
    } finally {
      if (mounted) {
        setState(() {
          _running = false;
          _ran = true;
        });
      }
    }
  }

  Future<void> _fixAccess() async {
    await showNotificationAccessSheet(context);
    await _refreshLocal();
  }

  @override
  Widget build(BuildContext context) {
    final all = [..._local, ..._server];
    final overall = _serverError != null ? CheckState.fail : ProtectionTest.overall(all);
    return Scaffold(
      appBar: AppBar(title: const Text('Test protection')),
      body: ReadableWidth(child: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(Space.lg),
          children: [
            Text(
              'This checks that everything works, from this phone to your guardian\'s. '
              'Your guardian gets a notification marked TEST. No real message is sent, '
              'and nothing from your chats is used.',
              style: context.text.bodyLarge?.copyWith(color: context.colors.onSurfaceVariant),
            ),
            const SizedBox(height: Space.lg),
            AnimatedSize(
              duration: Motion.of(context, Motion.medium),
              curve: Motion.curve,
              child: (_ran && !_running)
                  ? Padding(
                      padding: const EdgeInsets.only(bottom: Space.lg),
                      child: FadeSlideIn(child: _VerdictBanner(state: overall)),
                    )
                  : const SizedBox(width: double.infinity),
            ),
            const SectionHeader('ON THIS PHONE', inset: false),
            Card(
              child: Column(
                children: [
                  for (final c in _local)
                    _CheckTile(
                      check: c,
                      onFix: c.id == 'access' && c.state == CheckState.fail ? _fixAccess : null,
                    ),
                ],
              ),
            ),
            const SectionHeader('THROUGH THE SERVER', inset: false),
            Card(
              child: _running
                  ? Padding(
                      padding: const EdgeInsets.all(Space.lg),
                      child: Semantics(
                        liveRegion: true,
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Text(
                              'Sending a test... the server may take up to a minute to wake up.',
                              style: context.text.bodyMedium,
                            ),
                            const SizedBox(height: Space.md),
                            ClipRRect(
                              borderRadius: Radii.chip,
                              child: LinearProgressIndicator(
                                minHeight: 6,
                                color: context.brand.child,
                              ),
                            ),
                          ],
                        ),
                      ),
                    )
                  : _serverError != null
                      ? ListTile(
                          leading: IconBadge(Icons.error_outline, color: context.colors.error),
                          title: const Text('The test couldn\'t be sent'),
                          subtitle: Text(_serverError!),
                        )
                      : _server.isEmpty
                          ? ListTile(
                              leading: IconBadge(Icons.play_circle_outline,
                                  color: context.colors.onSurfaceVariant),
                              title: const Text('Not run yet'),
                              subtitle: const Text('Tap "Send a test alert" below.'),
                            )
                          : Column(children: [for (final c in _server) _CheckTile(check: c)]),
            ),
            const SizedBox(height: Space.xl),
            FilledButton.icon(
              style: FilledButton.styleFrom(backgroundColor: context.brand.child),
              onPressed: _running
                  ? null
                  : () {
                      tapFeedback();
                      _run();
                    },
              icon: const Icon(Icons.send_outlined),
              label: Text(_ran ? 'Send another test' : 'Send a test alert'),
            ),
            const SizedBox(height: Space.sm),
            Text(
              'You can send a few tests per hour. Only the newest one stays in your guardian\'s app.',
              textAlign: TextAlign.center,
              style: context.text.bodySmall?.copyWith(color: context.colors.onSurfaceVariant),
            ),
          ],
        ),
      )),
    );
  }
}

class _VerdictBanner extends StatelessWidget {
  const _VerdictBanner({required this.state});
  final CheckState state;

  @override
  Widget build(BuildContext context) {
    final (IconData icon, String text, Color color) = switch (state) {
      CheckState.ok => (Icons.verified_user_rounded, 'Everything works.', context.severity.safe),
      CheckState.warn => (
          Icons.info_outline,
          'Working, with something to improve below.',
          context.severity.low
        ),
      _ => (Icons.error_outline, 'Something needs fixing (see below).', context.severity.high),
    };
    return Semantics(
      liveRegion: true,
      child: Container(
        padding: const EdgeInsets.all(Space.lg),
        decoration: BoxDecoration(
          color: color.withValues(alpha: context.isDark ? 0.18 : 0.12),
          borderRadius: Radii.card,
          border: Border.all(color: color.withValues(alpha: 0.4)),
        ),
        child: Row(
          children: [
            IconBadge(icon, color: color, size: 44),
            const SizedBox(width: Space.md),
            Expanded(child: Text(text, style: context.text.titleMedium)),
          ],
        ),
      ),
    );
  }
}

class _CheckTile extends StatelessWidget {
  const _CheckTile({required this.check, this.onFix});
  final ProtectionCheck check;
  final VoidCallback? onFix;

  @override
  Widget build(BuildContext context) {
    final (IconData icon, Color color) = switch (check.state) {
      CheckState.ok => (Icons.check_circle, context.severity.safe),
      CheckState.warn => (Icons.info_outline, context.severity.medium),
      CheckState.fail => (Icons.cancel_outlined, context.severity.high),
      CheckState.skipped => (Icons.remove_circle_outline, context.colors.outline),
    };
    return ListTile(
      leading: AnimatedSwitcher(
        duration: Motion.of(context, Motion.medium),
        transitionBuilder: (child, anim) => ScaleTransition(scale: anim, child: child),
        child: IconBadge(icon, key: ValueKey<CheckState>(check.state), color: color, size: 36),
      ),
      title: Text(check.title),
      subtitle: Text(check.detail),
      trailing: onFix == null
          ? null
          : FilledButton.tonal(
              style: FilledButton.styleFrom(minimumSize: const Size(48, 40)),
              onPressed: onFix,
              child: const Text('Fix'),
            ),
    );
  }
}
