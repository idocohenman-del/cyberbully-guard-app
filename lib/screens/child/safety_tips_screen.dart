import 'package:flutter/material.dart';

import '../../services/native_actions.dart';
import '../../services/safety_tips.dart';
import '../../theme/app_theme.dart';
import '../../widgets/common.dart';

/// Calm, offline how-to for the child: what to do first, how to block and
/// report in common apps, and who to talk to. Nothing here uses the network;
/// "Call" only opens the phone app with the number filled in.
class SafetyTipsScreen extends StatelessWidget {
  const SafetyTipsScreen({super.key});

  Future<void> _call(BuildContext context, String number) async {
    final ok = await NativeActions.dial(number);
    if (!ok && context.mounted) showSnack(context, 'Call $number from your phone app.');
  }

  @override
  Widget build(BuildContext context) {
    final brand = context.brand;
    final c = context.colors;
    return Scaffold(
      appBar: AppBar(title: const Text('Block, report, get help')),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(Space.lg),
          children: [
            Text(
              'If someone online is mean, scary or pushy, these steps help. You can do them '
              'in any order, and you never have to deal with it alone.',
              style: context.text.bodyLarge,
            ),
            const SectionHeader('FIRST'),
            Card(
              child: Padding(
                padding: const EdgeInsets.all(Space.lg),
                child: Column(
                  children: [
                    for (var i = 0; i < SafetyTips.steps.length; i++)
                      Padding(
                        padding: const EdgeInsets.symmetric(vertical: Space.xs),
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            CircleAvatar(
                              radius: 12,
                              backgroundColor: brand.childContainer,
                              child: Text('${i + 1}',
                                  style: context.text.labelMedium?.copyWith(color: brand.child)),
                            ),
                            const SizedBox(width: Space.md),
                            Expanded(child: Text(SafetyTips.steps[i], style: context.text.bodyMedium)),
                          ],
                        ),
                      ),
                  ],
                ),
              ),
            ),
            const SectionHeader('BLOCK AND REPORT'),
            Card(
              clipBehavior: Clip.antiAlias,
              child: Column(
                children: [
                  for (final a in SafetyTips.apps)
                    ExpansionTile(
                      leading: Icon(Icons.chat_bubble_outline, color: brand.child),
                      title: Text(a.app),
                      childrenPadding: const EdgeInsets.fromLTRB(Space.lg, 0, Space.lg, Space.md),
                      expandedCrossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        _HowTo(label: 'Block', text: a.block),
                        _HowTo(label: 'Report', text: a.report),
                        if (a.extra != null) _HowTo(label: 'Also', text: a.extra!),
                      ],
                    ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(Space.xs, Space.sm, Space.xs, 0),
              child: Text(SafetyTips.menusChangeNote,
                  style: context.text.bodySmall?.copyWith(color: c.onSurfaceVariant)),
            ),
            const SectionHeader('TALK TO SOMEONE'),
            Card(
              child: Column(
                children: [
                  for (final h in SafetyTips.helplines)
                    ListTile(
                      leading: Icon(Icons.call_outlined, color: brand.child),
                      title: Text('${h.name} · ${h.number}'),
                      subtitle: Text(h.about),
                      trailing: TextButton(
                        onPressed: () => _call(context, h.number),
                        child: const Text('Call'),
                      ),
                    ),
                ],
              ),
            ),
            const SizedBox(height: Space.lg),
            Text(
              'This page works without internet and sends nothing.',
              textAlign: TextAlign.center,
              style: context.text.bodySmall?.copyWith(color: c.onSurfaceVariant),
            ),
          ],
        ),
      ),
    );
  }
}

class _HowTo extends StatelessWidget {
  const _HowTo({required this.label, required this.text});
  final String label;
  final String text;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(top: Space.sm),
        child: Text.rich(
          TextSpan(children: [
            TextSpan(text: '$label: ', style: const TextStyle(fontWeight: FontWeight.w700)),
            TextSpan(text: text),
          ]),
          style: context.text.bodyMedium,
        ),
      );
}
