import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Small on-device preferences. Nothing here is sensitive.
class AppSettings {
  AppSettings._();

  static const _kTheme = 'theme_mode';
  static const _kHidePreviews = 'hide_message_previews';

  static final themeMode = ValueNotifier<ThemeMode>(ThemeMode.system);

  /// Guardian option: show "Tap to view" instead of message text in lists,
  /// for when someone else can see the screen.
  static final hidePreviews = ValueNotifier<bool>(false);

  static Future<void> load() async {
    final p = await SharedPreferences.getInstance();
    themeMode.value = switch (p.getString(_kTheme)) {
      'light' => ThemeMode.light,
      'dark' => ThemeMode.dark,
      _ => ThemeMode.system,
    };
    hidePreviews.value = p.getBool(_kHidePreviews) ?? false;
  }

  static Future<void> setThemeMode(ThemeMode mode) async {
    themeMode.value = mode;
    await (await SharedPreferences.getInstance()).setString(_kTheme, mode.name);
  }

  static Future<void> setHidePreviews(bool hide) async {
    hidePreviews.value = hide;
    await (await SharedPreferences.getInstance()).setBool(_kHidePreviews, hide);
  }
}
