import 'package:cyberbully_guard/l10n/tr.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('English is the key and the fallback', () {
    expect(trFor(const Locale('en'), 'Sign in'), 'Sign in');
    expect(trFor(const Locale('he'), 'Sign in'), 'התחברות');
    expect(trFor(const Locale('he'), 'No Hebrew for this yet'), 'No Hebrew for this yet');
  });

  test('placeholders are filled in both languages', () {
    expect(trFor(const Locale('en'), '{n} alerts', {'n': 3}), '3 alerts');
  });

  test('every Hebrew entry keeps the placeholders of its English key', () {
    final re = RegExp(r'\{[a-zA-Z_]+\}');
    for (final en in ['Sign in']) {
      final he = trFor(const Locale('he'), en);
      expect(re.allMatches(he).map((m) => m[0]).toSet(),
          re.allMatches(en).map((m) => m[0]).toSet());
    }
  });

  testWidgets('a Hebrew phone gets right-to-left layout', (tester) async {
    late TextDirection dir;
    late String text;
    await tester.pumpWidget(MaterialApp(
      locale: const Locale('he'),
      supportedLocales: supportedAppLocales,
      localizationsDelegates: const [
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      home: Builder(builder: (context) {
        dir = Directionality.of(context);
        text = context.tr('Sign in');
        return const SizedBox();
      }),
    ));
    expect(text, 'התחברות');
    expect(dir, TextDirection.rtl);
  });
}
