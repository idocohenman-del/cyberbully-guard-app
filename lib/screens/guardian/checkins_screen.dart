import 'package:flutter/material.dart';

import '../../models/family.dart';
import '../../services/api_service.dart';
import '../../theme/app_theme.dart';
import '../../widgets/common.dart';

/// Gentle check-ins to a child, their one-tap answers, and the child's own
/// "I'm OK" / "I need help" signals. Marking one as seen shows the child that
/// a guardian saw it.
class CheckinsScreen extends StatefulWidget {
  const CheckinsScreen({super.key, required this.children});

  /// child id -> first name
  final Map<String, String> children;

  @override
  State<CheckinsScreen> createState() => _CheckinsScreenState();
}

class _CheckinsScreenState extends State<CheckinsScreen> {
  List<CheckIn>? _items;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _error = null);
    try {
      final items = await ApiService.listCheckins();
      if (mounted) setState(() => _items = items);
    } on ApiException catch (e) {
      if (mounted) setState(() => _error = e.message);
    }
  }

  Future<void> _ack(CheckIn c) async {
    try {
      await ApiService.ackCheckin(c.id);
      await _load();
    } on ApiException catch (e) {
      if (mounted) showSnack(context, e.message);
    }
  }

  Future<void> _send() async {
    final sent = await showSendCheckinSheet(context, children: widget.children);
    if (sent) await _load();
  }

  @override
  Widget build(BuildContext context) {
    final items = _items;
    return Scaffold(
      appBar: AppBar(title: const Text('Check-ins')),
      floatingActionButton: widget.children.isEmpty
          ? null
          : FloatingActionButton.extended(
              onPressed: _send,
              icon: const Icon(Icons.waving_hand_outlined),
              label: const Text('Check in'),
            ),
      body: _error != null
          ? ErrorView(message: _error!, onRetry: _load)
          : items == null
              ? const LoadingView()
              : RefreshIndicator(
                  onRefresh: _load,
                  child: items.isEmpty
                      ? const MessageView(
                          icon: Icons.waving_hand_outlined,
                          title: 'No check-ins yet',
                          body: 'A short "how are you?" now and then makes it easier for your child '
                              'to come to you when something is wrong.',
                        )
                      : ListView.separated(
                          padding: const EdgeInsets.fromLTRB(Space.lg, Space.lg, Space.lg, 120),
                          itemCount: items.length,
                          separatorBuilder: (_, __) => const SizedBox(height: Space.sm),
                          itemBuilder: (_, i) => _CheckInCard(item: items[i], onAck: () => _ack(items[i])),
                        ),
                ),
    );
  }
}

class _CheckInCard extends StatelessWidget {
  const _CheckInCard({required this.item, required this.onAck});
  final CheckIn item;
  final VoidCallback onAck;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final it = item;
    final (IconData icon, Color color, String title) = it.fromChild
        ? (it.isHelp
            ? (Icons.sos_outlined, context.colors.error, '${it.childName} asked for help')
            : (Icons.sentiment_satisfied_alt, context.brand.success, '${it.childName} says they\'re OK'))
        : switch (it.response) {
            'help' => (Icons.sos_outlined, context.colors.error, '${it.childName} answered: I need help'),
            'talk' => (Icons.forum_outlined, context.severity.medium, '${it.childName} would like to talk'),
            'ok' => (Icons.sentiment_satisfied_alt, context.brand.success, '${it.childName} is OK'),
            _ => (Icons.schedule, c.onSurfaceVariant, 'Waiting for ${it.childName}'),
          };
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(Space.lg),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(icon, color: color),
                const SizedBox(width: Space.sm),
                Expanded(child: Text(title, style: context.text.titleSmall)),
                if (it.createdAt != null)
                  Text(relativeTime(it.createdAt!),
                      style: context.text.bodySmall?.copyWith(color: c.onSurfaceVariant)),
              ],
            ),
            if (!it.fromChild && it.message != null) ...[
              const SizedBox(height: Space.sm),
              Text('You: "${it.message}"', style: context.text.bodyMedium?.copyWith(fontStyle: FontStyle.italic)),
            ],
            if (it.note != null) ...[
              const SizedBox(height: Space.sm),
              Text('${it.childName}: "${it.note}"', style: context.text.bodyMedium),
            ],
            if (it.needsAck || it.acknowledged) ...[
              const SizedBox(height: Space.sm),
              Align(
                alignment: AlignmentDirectional.centerEnd,
                child: it.acknowledged
                    ? Text('Seen', style: context.text.labelMedium?.copyWith(color: c.onSurfaceVariant))
                    : FilledButton.tonalIcon(
                        onPressed: onAck,
                        icon: const Icon(Icons.done),
                        label: const Text('I saw this'),
                      ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

/// Bottom sheet: pick a child (if several) and a gentle template or own words.
/// Returns true if a check-in was sent.
Future<bool> showSendCheckinSheet(BuildContext context,
    {required Map<String, String> children, String? childId}) async {
  if (children.isEmpty) return false;
  final sent = await showModalBottomSheet<bool>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (_) => _SendSheet(children: children, childId: childId ?? children.keys.first),
  );
  if (sent == true && context.mounted) {
    showSnack(context, 'Check-in sent. You\'ll see the answer here.');
  }
  return sent == true;
}

class _SendSheet extends StatefulWidget {
  const _SendSheet({required this.children, required this.childId});
  final Map<String, String> children;
  final String childId;

  @override
  State<_SendSheet> createState() => _SendSheetState();
}

class _SendSheetState extends State<_SendSheet> {
  late String _childId = widget.childId;
  List<CheckInTemplate>? _templates;
  String? _templateId;
  final _own = TextEditingController();
  bool _sending = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    ApiService.checkinTemplates().then((t) {
      if (mounted) {
        setState(() {
          _templates = t;
          _templateId = t.isEmpty ? null : t.first.id;
        });
      }
    }, onError: (Object e) {
      if (mounted) setState(() => _templates = const []);
    });
  }

  @override
  void dispose() {
    _own.dispose();
    super.dispose();
  }

  Future<void> _send() async {
    final own = _own.text.trim();
    if (own.isEmpty && _templateId == null) {
      setState(() => _error = 'Pick a message or write your own.');
      return;
    }
    setState(() {
      _sending = true;
      _error = null;
    });
    try {
      await ApiService.sendCheckin(_childId,
          templateId: own.isEmpty ? _templateId : null, message: own.isEmpty ? null : own);
      if (mounted) Navigator.pop(context, true);
    } on ApiException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final templates = _templates;
    return Padding(
      padding: EdgeInsets.fromLTRB(Space.xl, 0, Space.xl, MediaQuery.viewInsetsOf(context).bottom + Space.xl),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text('Send a check-in', style: context.text.titleLarge),
            const SizedBox(height: Space.xs),
            const Text('Your child gets a notification and answers with one tap. '
                'The notification never shows your words; they appear inside the app.'),
            if (widget.children.length > 1) ...[
              const SizedBox(height: Space.lg),
              Wrap(
                spacing: Space.sm,
                children: [
                  for (final e in widget.children.entries)
                    ChoiceChip(
                      label: Text(e.value),
                      selected: _childId == e.key,
                      onSelected: (_) => setState(() => _childId = e.key),
                    ),
                ],
              ),
            ],
            const SizedBox(height: Space.lg),
            if (templates == null)
              const Center(child: CircularProgressIndicator())
            else
              for (final t in templates)
                RadioListTile<String>(
                  value: t.id,
                  groupValue: _own.text.trim().isEmpty ? _templateId : null,
                  title: Text(t.text),
                  contentPadding: EdgeInsets.zero,
                  onChanged: (v) => setState(() {
                    _templateId = v;
                    _own.clear();
                  }),
                ),
            TextField(
              controller: _own,
              maxLength: 200,
              minLines: 1,
              maxLines: 3,
              onChanged: (_) => setState(() {}),
              decoration: const InputDecoration(labelText: 'Or in your own words'),
            ),
            if (_error != null)
              Padding(
                padding: const EdgeInsets.only(bottom: Space.sm),
                child: Text(_error!, style: TextStyle(color: context.colors.error)),
              ),
            FilledButton(
              onPressed: _sending ? null : _send,
              child: _sending
                  ? const SizedBox.square(dimension: 20, child: CircularProgressIndicator(strokeWidth: 2))
                  : const Text('Send'),
            ),
          ],
        ),
      ),
    );
  }
}
