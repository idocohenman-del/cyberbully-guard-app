// Hebrew support. English text is both the key and the fallback, so a
// missing translation just shows English. Each agent owns one map file
// (he_ui.dart: design-owned screens, he_feat.dart: everything else).
import 'package:flutter/widgets.dart';

import 'he_feat.dart';
import 'he_ui.dart';

const Map<String, String> _he = {...heFeat, ...heUi};

/// Languages the app ships with.
const supportedAppLocales = [Locale('en'), Locale('he')];

bool isHebrew(Locale? locale) => locale?.languageCode == 'he' || locale?.languageCode == 'iw';

/// Translates [en] for [locale]. `{name}` placeholders are filled from [args].
String trFor(Locale? locale, String en, [Map<String, Object?> args = const {}]) {
  var s = isHebrew(locale) ? (_he[en] ?? en) : en;
  for (final e in args.entries) {
    s = s.replaceAll('{${e.key}}', '${e.value}');
  }
  return s;
}

/// For code without a BuildContext (services, error messages): uses the
/// phone's language, which is also the language the app shows.
String trNow(String en, [Map<String, Object?> args = const {}]) =>
    trFor(WidgetsBinding.instance.platformDispatcher.locale, en, args);

extension Tr on BuildContext {
  String tr(String en, [Map<String, Object?> args = const {}]) =>
      trFor(Localizations.maybeLocaleOf(this), en, args);
}
