# CyberBully App (Android)

CyberBully App (shown on the phone as CyberBully Guard) helps families notice cyberbullying early. It runs on a child's Android phone. When the child receives a hurtful message in a chat or social app, a guardian gets an alert. They also get tools to talk about it: a conversation coach, check-ins and an "I need help" button. Safe messages are never stored, and detection runs on the project's own server and model.

This repository is the Flutter app, with its native Android (Kotlin) part. The backend is a separate FastAPI service, `cyberbully-api`.

**Full feature list, privacy guarantees and architecture: [docs/APP_FEATURES.md](docs/APP_FEATURES.md).**

## Highlights

- **Two roles in one app.**
  - Guardians get a dashboard, alerts with severity and categories, reports, check-ins and family settings (sensitivity, quiet and school hours, which apps are checked).
  - Children get a calm status screen, "I need help", "Test protection" and support resources.
- **Works with the app closed.** A Kotlin `NotificationListenerService` reads only allowlisted messaging and social apps. It batches messages and sends them in the background. Failed sends are queued encrypted on the phone and retried by the system when there is a network. There are no polling loops or wakelocks.
- **Privacy first.**
  - The server stores only messages it flags, shortened and for a limited time.
  - Notifications never contain message text.
  - Message text never passes into the Flutter side.
  - Guardians can export or delete their data from the app.
- **Robust when things go wrong.** The app opens and shows saved data without internet. Tokens refresh automatically, and the child's phone uses its own revocable key. A help request survives no connection or a revoked key. The app reads the server's API description and shows only features that server supports.

## Project layout

| Path | What it holds |
|---|---|
| `lib/services/` | API client, session, native channel, offline copy, and the pure app logic (schedules, reminders, summaries, retry rules) |
| `lib/models/` | Typed server responses |
| `lib/screens/` | Guardian and child screens |
| `lib/theme/`, `lib/widgets/` | Design system: light and dark themes, colours, shared components |
| `android/app/src/main/kotlin/…` | Notification listener, filter, send pipeline, encrypted queue, help queue, health watch |
| `test/` | Unit tests for the logic, and widget smoke tests of real screens |
| `docs/` | Feature and architecture notes |

## Build and test

Requires Flutter (Dart 3) and the Android SDK.

```
flutter pub get
flutter analyze
flutter test
flutter build apk --release
```

The widget smoke tests build real screens (sign-in, sign-up, join, child home, alerts, weekly summary and others). They run in light, dark and 1.8× text, with a faked server and native channel, so layout overflows show up in `flutter test`.

The server address is set in `lib/config.dart`. Push notifications need a Firebase project (`lib/firebase_options.dart` and `android/app/google-services.json`).

## Backend

See the `cyberbully-api` repository (FastAPI, SQLAlchemy, the classifier model). Its tests run with `python -m pytest tests -q`.
