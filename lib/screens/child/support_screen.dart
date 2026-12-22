import 'package:flutter/material.dart';

import '../../services/native_actions.dart';
import '../../theme/app_theme.dart';
import '../../widgets/common.dart';
import 'safety_tips_screen.dart';

/// Calm, generic support for the child. No tracking, nothing sent anywhere:
/// the "Call" buttons only open the phone's dialer with the number filled in.
class SupportScreen extends StatelessWidget {
  const SupportScreen({super.key, this.onAskGuardian});

  /// Opens the "I need help" sheet (hidden when the server has no help button).
  final VoidCallback? onAskGuardian;

  static const _lines = <_Line>[
    _Line('1201', 'ERAN', 'Emotional support. Talk to someone, about anything.',
        Icons.support_agent),
    _Line('105', 'Online safety hotline', 'For kids hurt, threatened or blackmailed online.',
        Icons.shield_outlined),
    _Line('100', 'Police', 'If you are in danger right now.', Icons.local_police),
  ];

  Future<void> _call(BuildContext context, String number) async {
    final ok = await NativeActions.dial(number);
    if (!ok && context.mounted) showSnack(context, 'Call $number from your phone app.');
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final brand = context.brand;
    return Scaffold(
      appBar: AppBar(title: const Text('Get support')),
      body: ReadableWidth(child: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(Space.lg),
          children: [
            FadeSlideIn(
              child: GradientHero(
                icon: Icons.favorite_rounded,
                gradient: brand.calmGradient,
                title: 'You\'re not alone',
                subtitle: 'Nobody deserves to be treated badly. If something online upset you, '
                    'it\'s not your fault, and talking about it helps.',
              ),
            ),
            if (onAskGuardian != null) ...[
              const SizedBox(height: Space.lg),
              FilledButton.icon(
                style: FilledButton.styleFrom(
                  backgroundColor: brand.child,
                  minimumSize: const Size.fromHeight(52),
                ),
                onPressed: () {
                  tapFeedback();
                  Navigator.pop(context);
                  onAskGuardian!();
                },
                icon: const Icon(Icons.volunteer_activism_outlined),
                label: const Text('Tell my guardian I need help'),
              ),
            ],
            const SectionHeader('TALK TO SOMEONE YOU TRUST', inset: false),
            Card(
              child: Column(
                children: [
                  ListTile(
                    leading: IconBadge(Icons.family_restroom, color: brand.child),
                    title: const Text('A parent or family member'),
                    subtitle: const Text('Someone at home you feel safe with.'),
                  ),
                  const Divider(indent: 72),
                  ListTile(
                    leading: IconBadge(Icons.school_outlined, color: c.primary),
                    title: const Text('Your school counsellor or a teacher'),
                    subtitle: const Text('They deal with this often and can help at school.'),
                  ),
                  const Divider(indent: 72),
                  ListTile(
                    leading: IconBadge(Icons.groups_outlined, color: brand.accent),
                    title: const Text('A good friend'),
                    subtitle: const Text('Going together to an adult can make it easier.'),
                  ),
                ],
              ),
            ),
            const SectionHeader('HELPLINES IN ISRAEL', inset: false),
            Card(
              child: Column(
                children: [
                  for (var i = 0; i < _lines.length; i++) ...[
                    if (i > 0) const Divider(indent: 72),
                    Padding(
                      padding: const EdgeInsets.fromLTRB(Space.lg, Space.md, Space.md, Space.md),
                      child: Row(
                        children: [
                          IconBadge(_lines[i].icon, color: brand.child),
                          const SizedBox(width: Space.lg),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text('${_lines[i].name} · ${_lines[i].number}',
                                    style: context.text.titleSmall),
                                const SizedBox(height: Space.xxs),
                                Text(_lines[i].about,
                                    style: context.text.bodySmall
                                        ?.copyWith(color: c.onSurfaceVariant)),
                              ],
                            ),
                          ),
                          const SizedBox(width: Space.sm),
                          IconButton.filled(
                            tooltip: 'Call ${_lines[i].name}, ${_lines[i].number}',
                            style: IconButton.styleFrom(
                              backgroundColor: brand.child,
                              foregroundColor:
                                  context.isDark ? const Color(0xFF00332E) : Colors.white,
                              minimumSize: const Size(48, 48),
                            ),
                            onPressed: () {
                              tapFeedback();
                              _call(context, _lines[i].number);
                            },
                            icon: const Icon(Icons.call_rounded),
                          ),
                        ],
                      ),
                    ),
                  ],
                ],
              ),
            ),
            const SectionHeader('IF SOMEONE IS HURTING YOU ONLINE', inset: false),
            Card(
              child: Padding(
                padding: const EdgeInsets.all(Space.lg),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    for (final tip in const [
                      'You don\'t have to answer. Replying often makes it worse.',
                      'Take a screenshot, so there is proof later.',
                      'Block the person and report them in the app.',
                      'Never send photos or money because someone pressures or threatens you.',
                      'Tell an adult you trust, even if you were told not to.',
                    ])
                      Padding(
                        padding: const EdgeInsets.symmetric(vertical: Space.xs),
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Icon(Icons.check_circle_outline_rounded, size: 18, color: brand.child),
                            const SizedBox(width: Space.sm),
                            Expanded(child: Text(tip, style: context.text.bodyMedium)),
                          ],
                        ),
                      ),
                  ],
                ),
              ),
            ),
            ListTile(contentPadding: EdgeInsets.zero, leading: Icon(Icons.shield_outlined, color: brand.child), title: const Text('How to block and report in each app'), trailing: const Icon(Icons.chevron_right), onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const SafetyTipsScreen()))),
            const SizedBox(height: Space.lg),
            Text(
              'This page sends nothing. Calls are made from your own phone app.',
              textAlign: TextAlign.center,
              style: context.text.bodySmall?.copyWith(color: c.onSurfaceVariant),
            ),
          ],
        ),
      )),
    );
  }
}

class _Line {
  const _Line(this.number, this.name, this.about, this.icon);
  final String number;
  final String name;
  final String about;
  final IconData icon;
}
