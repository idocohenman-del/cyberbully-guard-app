import 'package:flutter/material.dart';

import '../../models/export_summary.dart';
import '../../services/api_service.dart';
import '../../services/native_actions.dart';
import '../../theme/app_theme.dart';
import '../../widgets/common.dart';

/// "Download my data": everything the server stores about this account
/// (GET /auth/export), saved to the phone's Downloads folder or shared.
/// The file is made only when the person asks and is not kept by the app.
class ExportScreen extends StatefulWidget {
  const ExportScreen({super.key});

  @override
  State<ExportScreen> createState() => _ExportScreenState();
}

class _ExportScreenState extends State<ExportScreen> {
  Map<String, dynamic>? _data;
  ExportSummary? _summary;
  bool _loading = false;
  String? _error;

  Future<void> _fetch() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final d = await ApiService.exportData();
      if (!mounted) return;
      setState(() {
        _data = d;
        _summary = ExportSummary.of(d);
      });
    } on ApiException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _save() async {
    final d = _data;
    if (d == null) return;
    final name = ExportSummary.fileName(DateTime.now());
    final ok = await NativeActions.saveDownload(name, ExportSummary.pretty(d));
    if (!mounted) return;
    showSnack(
        context,
        ok
            ? 'Saved to Downloads as $name.'
            : 'Couldn\'t save on this phone (needs Android 10 or newer). Try Share instead.');
  }

  Future<void> _share() async {
    final d = _data;
    if (d == null) return;
    final ok = await NativeActions.shareText(ExportSummary.pretty(d),
        subject: 'My CyberBully Guard data');
    if (!ok && mounted) showSnack(context, 'Sharing isn\'t available. Try Save instead.');
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final s = _summary;
    return Scaffold(
      appBar: AppBar(title: const Text('Download my data')),
      body: ReadableWidth(child: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(Space.lg),
          children: [
            Text(
              'Get a copy of everything CyberBully Guard stores about your account: your '
              'profile, sessions, phones, family, alerts and check-ins. ID numbers appear masked.',
              style: context.text.bodyLarge,
            ),
            const SizedBox(height: Space.lg),
            // A caution, not an error: warm accent instead of red.
            Container(
              padding: const EdgeInsets.all(Space.md),
              decoration: BoxDecoration(
                color: context.brand.accentContainer,
                borderRadius: Radii.card,
              ),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  IconBadge(Icons.lock_outline, color: context.brand.accent, size: 36),
                  const SizedBox(width: Space.md),
                  Expanded(
                    child: Text(
                      'The file can contain the text of flagged messages and your family\'s '
                      'names. Keep it private and only share it with someone you trust.',
                      style: context.text.bodyMedium?.copyWith(color: c.onSurface),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: Space.xl),
            if (s == null) ...[
              if (_error != null)
                Padding(
                  padding: const EdgeInsets.only(bottom: Space.md),
                  child: TonalBanner(
                    icon: Icons.error_outline,
                    text: _error!,
                    color: c.errorContainer,
                    onColor: c.onErrorContainer,
                  ),
                ),
              FilledButton.icon(
                onPressed: _loading
                    ? null
                    : () {
                        tapFeedback();
                        _fetch();
                      },
                icon: _loading
                    ? const SizedBox.square(
                        dimension: 18, child: CircularProgressIndicator(strokeWidth: 2))
                    : const Icon(Icons.cloud_download_outlined),
                label: Text(_loading ? 'Preparing...' : 'Prepare my data'),
              ),
              const SizedBox(height: Space.sm),
              Text('You can do this up to 5 times an hour.',
                  textAlign: TextAlign.center,
                  style: context.text.bodySmall?.copyWith(color: c.onSurfaceVariant)),
            ] else ...[
              FadeSlideIn(
                child: Card(
                child: Column(
                  children: [
                    ListTile(
                      leading: IconBadge(Icons.description_outlined, color: context.brand.success),
                      title: const Text('Your data is ready'),
                      subtitle: Text('JSON file, ${s.sizeLabel}'),
                    ),
                    const Divider(),
                    _row('Alerts', s.alerts),
                    _row('Check-ins', s.checkins),
                    if (s.role == 'guardian') ...[
                      _row('Children in the family', s.children),
                      _row('Guardians', s.guardians),
                    ] else
                      _row('Phones', s.devices),
                    _row('Sign-in sessions', s.sessions),
                    const SizedBox(height: Space.sm),
                  ],
                ),
              ),
              ),
              const SizedBox(height: Space.lg),
              FilledButton.icon(
                onPressed: () {
                  tapFeedback();
                  _save();
                },
                icon: const Icon(Icons.download_outlined),
                label: const Text('Save to Downloads'),
              ),
              const SizedBox(height: Space.sm),
              OutlinedButton.icon(
                onPressed: s.shareable ? _share : null,
                icon: const Icon(Icons.share_outlined),
                label: Text(s.shareable ? 'Share' : 'Too large to share, save it instead'),
              ),
            ],
          ],
        ),
      )),
    );
  }

  Widget _row(String label, int n) => ListTile(
        dense: true,
        title: Text(label, style: context.text.bodyMedium),
        trailing: AnimatedCount(n,
            style: context.text.titleMedium?.copyWith(fontWeight: FontWeight.w800)),
      );
}
