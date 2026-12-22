import 'package:flutter/material.dart';

import '../services/privacy_facts.dart';
import '../theme/app_theme.dart';
import '../widgets/common.dart';
import 'version_info_card.dart';

/// "About & privacy": what the app collects, what is kept and for how long,
/// and how to export or delete it. Static, works offline.
class AboutPrivacyScreen extends StatelessWidget {
  const AboutPrivacyScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('About & privacy')),
      body: ReadableWidth(child: SafeArea(
        child: ListView(
          padding: const EdgeInsets.only(bottom: Space.xxl),
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(Space.lg, Space.sm, Space.lg, 0),
              child: FadeSlideIn(
                child: GradientHero(
                  icon: Icons.privacy_tip_outlined,
                  title: 'Private by design',
                  subtitle:
                      'CyberBully Guard warns a guardian when a child receives a hurtful message, '
                      'and keeps as little as possible to do that.',
                ),
              ),
            ),
            for (var i = 0; i < PrivacyFacts.sections.length; i++) ...[
              SectionHeader(PrivacyFacts.sections[i].title.toUpperCase()),
              FadeSlideIn(
                index: i + 1,
                child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: Space.lg),
                child: Card(
                  child: Padding(
                    padding: const EdgeInsets.all(Space.lg),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        for (final p in PrivacyFacts.sections[i].points)
                          Padding(
                            padding: const EdgeInsets.symmetric(vertical: Space.xs),
                            child: Row(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Padding(
                                  padding: const EdgeInsets.only(top: 2),
                                  child: Icon(Icons.check_circle_outline_rounded,
                                      size: 18, color: context.brand.child),
                                ),
                                const SizedBox(width: Space.sm),
                                Expanded(child: Text(p, style: context.text.bodyMedium)),
                              ],
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
              ),
              ),
            ],
            const VersionInfoCard(),
          ],
        ),
      )),
    );
  }
}
