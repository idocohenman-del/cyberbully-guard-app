import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../models/alert.dart';
import '../../services/api_service.dart';
import '../../theme/app_theme.dart';
import '../../widgets/common.dart';
import '../../widgets/test_badge.dart';
import 'alerts_controller.dart';

/// Detail page for an alert from the child's "Test protection" button.
/// No explain / coach / review actions: it isn't a real message.
class TestAlertDetail extends StatefulWidget {
  const TestAlertDetail({super.key, required this.alert, required this.controller});
  final Alert alert;
  final AlertsController controller;

  @override
  State<TestAlertDetail> createState() => _TestAlertDetailState();
}

class _TestAlertDetailState extends State<TestAlertDetail> {
  bool _busy = false;

  Future<void> _remove() async {
    setState(() => _busy = true);
    try {
      await widget.controller.delete(widget.alert);
      if (mounted) Navigator.pop(context);
    } on ApiException catch (e) {
      if (mounted) {
        setState(() => _busy = false);
        showSnack(context, e.message);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final a = widget.alert;
    final c = context.colors;
    final time = DateFormat('EEEE, MMM d · HH:mm').format(a.timestamp);
    Widget ok(String text) => ListTile(
          dense: true,
          leading: Icon(Icons.check_circle, color: context.severity.safe),
          title: Text(text),
        );
    return Scaffold(
      appBar: AppBar(title: const Text('Test alert')),
      body: ListView(
        padding: const EdgeInsets.all(Space.lg),
        children: [
          Container(
            padding: const EdgeInsets.all(Space.lg),
            decoration: BoxDecoration(color: context.brand.childContainer, borderRadius: Radii.card),
            child: Row(
              children: [
                Icon(Icons.verified_user_rounded, size: 40, color: context.brand.child),
                const SizedBox(width: Space.lg),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const TestBadge(),
                      const SizedBox(height: Space.sm),
                      Text('${a.childName}\'s phone is connected',
                          style: context.text.titleMedium),
                      const SizedBox(height: Space.xs),
                      Text(time, style: context.text.bodySmall?.copyWith(color: c.onSurfaceVariant)),
                    ],
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: Space.lg),
          Text(
            '${a.childName} pressed "Test protection". This is not a real message, and it is left '
            'out of your summaries and reports.',
            style: context.text.bodyLarge,
          ),
          const SectionHeader('WHAT THIS CONFIRMS'),
          Card(
            child: Column(
              children: [
                ok('The child\'s phone can reach the server'),
                ok('Your family link and the phone\'s protection key work'),
                ok('Notifications reach this phone'),
              ],
            ),
          ),
          const SizedBox(height: Space.sm),
          Text(
            'It doesn\'t confirm that notification access is on: the child\'s app shows that, '
            'and the Children tab shows each phone\'s protection state.',
            style: context.text.bodySmall?.copyWith(color: c.onSurfaceVariant),
          ),
          const SizedBox(height: Space.xl),
          FilledButton.icon(
            onPressed: _busy ? null : _remove,
            icon: const Icon(Icons.done),
            label: const Text('Got it, remove test alert'),
          ),
        ],
      ),
    );
  }
}
