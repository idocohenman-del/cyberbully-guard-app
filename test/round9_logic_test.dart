// Round 9: the remove-child explanation states what happens on the phone.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:cyberbully_guard/screens/guardian/remove_child_dialog.dart';
import 'package:cyberbully_guard/theme/app_theme.dart';

void main() {
  test('consequences name the child and how to undo', () {
    final lines = removeChildConsequences('Noa');
    expect(lines.first, contains('Noa\'s phone stops right away'));
    expect(lines.join(' '), contains('invite code'));
    expect(lines.join(' '), contains('not deleted'));
  });

  testWidgets('remove-child dialog at 1.8x text, Cancel returns false', (tester) async {
    bool? result;
    await tester.pumpWidget(MaterialApp(
      theme: AppTheme.light(),
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context)
            .copyWith(textScaler: const TextScaler.linear(1.8), disableAnimations: true),
        child: child!,
      ),
      home: Builder(
        builder: (context) => Scaffold(
          body: Center(
            child: TextButton(
              onPressed: () async => result = await confirmRemoveChild(context, name: 'Noa'),
              child: const Text('open'),
            ),
          ),
        ),
      ),
    ));
    await tester.tap(find.text('open'));
    await tester.pump(const Duration(milliseconds: 400));
    expect(tester.takeException(), isNull);
    expect(find.text('Remove Noa from the family?'), findsOneWidget);
    await tester.tap(find.text('Cancel'));
    await tester.pump(const Duration(milliseconds: 400));
    expect(result, isFalse);
  });
}
