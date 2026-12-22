import 'package:flutter/material.dart';

import '../services/privacy_facts.dart';
import '../theme/app_theme.dart';
import '../widgets/common.dart';

/// "About & privacy": what the app collects, what is kept and for how long,
/// and how to export or delete it. Static, works offline.
class AboutPrivacyScreen extends StatelessWidget {
  const AboutPrivacyScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Scaffold(
      appBar: AppBar(title: const Text('About & privacy')),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.only(bottom: Space.xxl),
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(Space.lg, Space.lg, Space.lg, 0),
              child: Text(
                'CyberBully Guard warns a guardian when a child receives a hurtful message, and '
                'keeps as little as possible to do that.',
                style: context.text.bodyLarge,
              ),
            ),
            for (final s in PrivacyFacts.sections) ...[
              SectionHeader(s.title.toUpperCase()),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: Space.lg),
                child: Card(
                  child: Padding(
                    padding: const EdgeInsets.all(Space.lg),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        for (final p in s.points)
                          Padding(
                            padding: const EdgeInsets.symmetric(vertical: Space.xs),
                            child: Row(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Padding(
                                  padding: const EdgeInsets.only(top: 2),
                                  child: Icon(Icons.check_circle_outline, size: 18, color: c.primary),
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
            ],
          ],
        ),
      ),
    );
  }
}
