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
      body: SafeArea(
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
            if (_ran && !_running) ...[
              _VerdictBanner(state: overall),
              const SizedBox(height: Space.lg),
            ],
            const SectionHeader('ON THIS PHONE'),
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
            const SectionHeader('THROUGH THE SERVER'),
            Card(
              child: _running
                  ? const Padding(
                      padding: EdgeInsets.all(Space.xl),
                      child: LoadingView(
                          message: 'Sending a test... the server may take up to a minute to wake up.'),
                    )
                  : _serverError != null
                      ? ListTile(
                          leading: Icon(Icons.error_outline, color: context.colors.error),
                          title: const Text('The test couldn\'t be sent'),
                          subtitle: Text(_serverError!),
                        )
                      : _server.isEmpty
                          ? const ListTile(
                              leading: Icon(Icons.play_circle_outline),
                              title: Text('Not run yet'),
                              subtitle: Text('Tap "Send a test alert" below.'),
                            )
                          : Column(children: [for (final c in _server) _CheckTile(check: c)]),
            ),
            const SizedBox(height: Space.xl),
            FilledButton.icon(
              style: FilledButton.styleFrom(backgroundColor: context.brand.child),
              onPressed: _running ? null : _run,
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
      ),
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
          color: color.withAlpha(36),
          borderRadius: Radii.card,
        ),
        child: Row(
          children: [
            Icon(icon, color: color, size: 32),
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
      leading: Icon(icon, color: color),
      title: Text(check.title),
      subtitle: Text(check.detail),
      trailing: onFix == null ? null : TextButton(onPressed: onFix, child: const Text('Fix')),
    );
  }
}
