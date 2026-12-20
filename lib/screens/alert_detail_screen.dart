import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import '../services/api_service.dart';

class AlertDetailScreen extends StatefulWidget {
  final Map<String, dynamic> alert;
  const AlertDetailScreen({super.key, required this.alert});

  @override
  State<AlertDetailScreen> createState() => _AlertDetailScreenState();
}

class _AlertDetailScreenState extends State<AlertDetailScreen> {
  late bool _isRead;

  @override
  void initState() {
    super.initState();
    _isRead = widget.alert['is_read'] as bool? ?? false;
  }

  Future<void> _delete() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Delete alert?'),
        content: const Text('The alert and the stored message will be permanently deleted.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
          TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Delete', style: TextStyle(color: Colors.red)),
          ),
        ],
      ),
    );
    if (ok != true) return;
    final deleted = await ApiService.deleteAlert(widget.alert['id'] as String);
    if (!mounted) return;
    if (deleted) {
      Navigator.pop(context, true);
    } else {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Could not delete the alert. Try again.')),
      );
    }
  }

  Future<void> _markRead() async {
    await ApiService.markAlertRead(widget.alert['id'] as String);
    if (mounted) setState(() => _isRead = true);
  }

  @override
  Widget build(BuildContext context) {
    final alert     = widget.alert;
    final prob      = (alert['prob_bully'] as num).toDouble();
    final probPct   = (prob * 100).toStringAsFixed(1);
    final timeRaw   = DateTime.tryParse(alert['timestamp'] as String? ?? '');
    final timeStr   = timeRaw != null ? DateFormat('EEEE, MMM d · HH:mm').format(timeRaw.toLocal()) : '';
    final childName = alert['child_first_name'] as String? ?? 'Child';
    final sourceApp = alert['source_app'] as String? ?? 'Unknown app';
    final message   = alert['message_text'] as String? ?? '';
    final sender    = alert['sender'] as String?;
    final severity  = (alert['severity'] as num?)?.toInt() ?? 2;
    final repeated  = alert['repeated'] == true;
    final cats      = ((alert['categories'] as List?) ?? const ['bullying']).cast<String>();
    const catNames  = {
      'insult': 'Insult', 'exclusion': 'Exclusion', 'threat': 'Threat',
      'sexual': 'Sexual harassment', 'self_harm': 'Self-harm pressure',
      'identity_hate': 'Hate speech', 'bullying': 'Bullying',
    };
    final sevText   = severity >= 3 ? 'High risk' : severity == 2 ? 'Medium risk' : 'Low risk';
    final sevColor  = severity >= 3 ? Colors.red : severity == 2 ? Colors.orange : Colors.amber;

    final Color confColor = prob >= 0.90
        ? Colors.red
        : prob >= 0.75
            ? Colors.orange
            : Colors.amber;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Alert Details'),
        backgroundColor: Colors.indigo,
        foregroundColor: Colors.white,
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // Header card
            Card(
              color: Colors.red.shade50,
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Row(
                  children: [
                    CircleAvatar(
                      radius: 28,
                      backgroundColor: confColor.withAlpha(30),
                      child: Text(
                        '$probPct%',
                        style: TextStyle(fontWeight: FontWeight.bold, color: confColor, fontSize: 13),
                      ),
                    ),
                    const SizedBox(width: 16),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            childName,
                            style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
                          ),
                          const SizedBox(height: 2),
                          Text(sender == null || sender.isEmpty ? sourceApp : '$sourceApp · from $sender',
                              style: TextStyle(color: Colors.grey.shade700)),
                          Text(timeStr, style: const TextStyle(fontSize: 12, color: Colors.grey)),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 16),

            // What kind of bullying, and how serious
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                Chip(
                  label: Text(repeated ? '$sevText · repeated' : sevText,
                      style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
                  backgroundColor: sevColor,
                ),
                for (final c in cats) Chip(label: Text(catNames[c] ?? c)),
              ],
            ),
            const SizedBox(height: 16),

            // Confidence bar
            const Text('Confidence', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13)),
            const SizedBox(height: 6),
            ClipRRect(
              borderRadius: BorderRadius.circular(6),
              child: LinearProgressIndicator(
                value: prob,
                minHeight: 10,
                backgroundColor: Colors.grey.shade200,
                valueColor: AlwaysStoppedAnimation<Color>(confColor),
              ),
            ),
            const SizedBox(height: 4),
            Text(
              '$probPct% bullying confidence',
              style: TextStyle(fontSize: 12, color: Colors.grey.shade600),
            ),
            const SizedBox(height: 20),

            // Message
            const Text('Detected Message', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13)),
            const SizedBox(height: 8),
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: Colors.grey.shade50,
                border: Border.all(color: Colors.grey.shade200),
                borderRadius: BorderRadius.circular(10),
              ),
              child: SelectableText(
                message,
                style: const TextStyle(fontSize: 15, height: 1.5),
              ),
            ),
            const SizedBox(height: 28),

            if (!_isRead)
              FilledButton.icon(
                onPressed: _markRead,
                icon: const Icon(Icons.check_circle_outline),
                label: const Text('Mark as Read'),
                style: FilledButton.styleFrom(
                  backgroundColor: Colors.indigo,
                  padding: const EdgeInsets.symmetric(vertical: 14),
                ),
              )
            else
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(Icons.check_circle, color: Colors.grey.shade400, size: 18),
                  const SizedBox(width: 6),
                  Text('Marked as read', style: TextStyle(color: Colors.grey.shade500)),
                ],
              ),
            const SizedBox(height: 12),
            OutlinedButton.icon(
              onPressed: _delete,
              icon: const Icon(Icons.delete_outline, color: Colors.red),
              label: const Text('Delete alert', style: TextStyle(color: Colors.red)),
              style: OutlinedButton.styleFrom(
                side: BorderSide(color: Colors.red.shade200),
                padding: const EdgeInsets.symmetric(vertical: 14),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
