import 'dart:async';

import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';

import 'firebase_options.dart';
import 'l10n/tr.dart';
import 'screens/child_home.dart';
import 'screens/guardian_home.dart';
import 'screens/login_screen.dart';
import 'screens/whats_new_sheet.dart';
import 'services/api_service.dart';
import 'services/child_protection.dart';
import 'services/app_settings.dart';
import 'services/protection_channel.dart';
import 'services/server_features.dart';
import 'services/session.dart';
import 'theme/app_theme.dart';

@pragma('vm:entry-point')
Future<void> _backgroundMessageHandler(RemoteMessage message) async {}

final navigatorKey = GlobalKey<NavigatorState>();

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await Firebase.initializeApp(options: DefaultFirebaseOptions.currentPlatform);
  FirebaseMessaging.onBackgroundMessage(_backgroundMessageHandler);
  ProtectionChannel.initialize();
  ChildProtection.watchPendingHelp(); // a refused help request is sent with the child's sign-in
  await Future.wait([Session.load(), AppSettings.load()]);
  unawaited(ServerFeatures.load());

  // FCM tokens rotate; keep the server's copy current so guardian pushes arrive.
  FirebaseMessaging.instance.onTokenRefresh.listen((t) {
    if (Session.isGuardian) ApiService.updateFcmToken(t).catchError((_) {});
  });

  runApp(const CyberBullyGuardApp());
}

class CyberBullyGuardApp extends StatefulWidget {
  const CyberBullyGuardApp({super.key});

  @override
  State<CyberBullyGuardApp> createState() => _CyberBullyGuardAppState();
}

class _CyberBullyGuardAppState extends State<CyberBullyGuardApp> {
  StreamSubscription<LogoutReason>? _logoutSub;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => maybeShowWhatsNew(navigatorKey));
    // Any 401 anywhere in the app lands here: back to login, with a reason.
    _logoutSub = Session.onLoggedOut.listen((reason) {
      navigatorKey.currentState?.pushAndRemoveUntil(
        MaterialPageRoute(
          builder: (_) => LoginScreen(sessionExpired: reason == LogoutReason.sessionExpired),
        ),
        (_) => false,
      );
    });
  }

  @override
  void dispose() {
    _logoutSub?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<ThemeMode>(
      valueListenable: AppSettings.themeMode,
      builder: (_, mode, _) => MaterialApp(
        title: 'CyberBully Guard',
        debugShowCheckedModeBanner: false,
        navigatorKey: navigatorKey,
        theme: AppTheme.light(),
        darkTheme: AppTheme.dark(),
        themeMode: mode,
        // English by default; Hebrew (right-to-left) when the phone is in Hebrew.
        supportedLocales: supportedAppLocales,
        localizationsDelegates: const [
          GlobalMaterialLocalizations.delegate,
          GlobalWidgetsLocalizations.delegate,
          GlobalCupertinoLocalizations.delegate,
        ],
        home: !Session.isSignedIn
            ? const LoginScreen()
            : Session.isGuardian
                ? const GuardianHome()
                : const ChildHome(),
      ),
    );
  }
}
