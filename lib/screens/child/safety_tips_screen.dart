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
      body: ReadableWidth(child: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(Space.lg),
          children: [
            FadeSlideIn(
              child: GradientHero(
                icon: Icons.shield_outlined,
                gradient: brand.calmGradient,
                title: 'You\'re in control',
                subtitle:
                    'If someone online is mean, scary or pushy, these steps help. You can do them '
                    'in any order, and you never have to deal with it alone.',
              ),
            ),
            const SectionHeader('FIRST', inset: false),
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
                            Container(
                              width: 26,
                              height: 26,
                              alignment: Alignment.center,
                              decoration: BoxDecoration(
                                shape: BoxShape.circle,
                                gradient: brand.calmGradient,
                              ),
                              child: Text('${i + 1}',
                                  style: context.text.labelMedium?.copyWith(
                                      color: Colors.white, fontWeight: FontWeight.w800)),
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
            const SectionHeader('BLOCK AND REPORT', inset: false),
            Card(
              clipBehavior: Clip.antiAlias,
              child: Column(
                children: [
                  for (final a in SafetyTips.apps)
                    ExpansionTile(
                      shape: const Border(),
                      collapsedShape: const Border(),
                      leading: IconBadge(Icons.chat_bubble_outline, color: brand.child, size: 36),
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
            const SectionHeader('TALK TO SOMEONE', inset: false),
            Card(
              child: Column(
                children: [
                  for (var i = 0; i < SafetyTips.helplines.length; i++) ...[
                    if (i > 0) const Divider(indent: 72),
                    Padding(
                      padding: const EdgeInsets.fromLTRB(Space.lg, Space.md, Space.md, Space.md),
                      child: Row(
                        children: [
                          IconBadge(Icons.call_outlined, color: brand.child),
                          const SizedBox(width: Space.lg),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                    '${SafetyTips.helplines[i].name} · '
                                    '${SafetyTips.helplines[i].number}',
                                    style: context.text.titleSmall),
                                const SizedBox(height: Space.xxs),
                                Text(SafetyTips.helplines[i].about,
                                    style: context.text.bodySmall
                                        ?.copyWith(color: c.onSurfaceVariant)),
                              ],
                            ),
                          ),
                          const SizedBox(width: Space.sm),
                          FilledButton.tonal(
                            style: FilledButton.styleFrom(minimumSize: const Size(64, 44)),
                            onPressed: () {
                              tapFeedback();
                              _call(context, SafetyTips.helplines[i].number);
                            },
                            child: const Text('Call'),
                          ),
                        ],
                      ),
                    ),
                  ],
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
      )),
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
