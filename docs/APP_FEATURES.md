# CyberBully Guard: features, privacy and architecture

CyberBully Guard is an Android app for families. It runs on a child's phone. When the child receives a hurtful message in a chat or social app, the child's guardian gets an alert. The app does not read the child's chats in full and never stores safe messages. Detection runs on the project's own server, with its own model.

This file describes the Flutter app in this repository. The backend (FastAPI) is in the `cyberbully-api` repository.

## Features

### Guardian
- **Setup checklist** on the dashboard, with these steps: create the family, add the child (name and ID number), the child joins with the invite code, protection is on, and a test alert arrives. You can share the invite code through Android's share sheet or copy it.
- **Alerts** with severity (low, medium or high, always shown with an icon and a label) and categories (insult, exclusion, threat, sexual harassment, self-harm pressure, hate speech). The alert list has search, filters (child, app, sender, category, review status, unread) and "Mark all read" with Undo.
- **Alert detail.** A plain-language explanation of why the alert fired, mark as resolved or "not bullying", an optional private note, and a conversation coach with ideas for talking with your child at their age. You can also delete an alert. Tapping an alert notification opens that alert.
- **Dashboard:**
  - this week compared with last week;
  - a summary of today and this week from the server;
  - a "This week at a glance" screen (by category and by child);
  - a follow-up card (unanswered check-ins, help requests not yet seen, phones whose protection is off or paused);
  - quick per-app on/off switches;
  - a banner while quiet hours or school hours are holding notifications.
- **Reports.** A weekly wellbeing report, patterns by app and time of day, and "who sends them", a list of repeat senders with a trend.
- **Check-ins and help requests.** Send a gentle "how are you?" and see the answers. A help-request history (Settings → Help requests) lists every time a child asked for help in the last 90 days, with their note, filters per child, and "Mark as seen" with Undo.
- **Family settings:**
  - sensitivity per category;
  - quiet hours and school hours, with a "next change at …" line;
  - urgent-only mode;
  - a daily summary;
  - which apps are checked;
  - retention.
- **Co-guardians.** Invite a second guardian with a one-time code, or join another guardian's family (Settings → Guardians).
- **Children's phones.** The protection state of each phone (on, needs attention, off, not checking in), its app and Android version, a protection history, and a way to remove a lost phone. Guardians get a notification when a phone stops protecting.
- **Works offline.** The app opens without internet and shows the last saved alert list and family, without message text.
- **Children.** Add a child's profile, share the invite code, and send a check-in. Before you remove a child from the family, a confirmation explains what happens on their phone: protection stops at once, their app explains why, their account and existing alerts stay, and they can rejoin with the invite code.
- **Account.** Download my data (saved to Downloads on Android 10 and newer, or shared), sign out on every phone, and delete the account. Sign-in and sign-up problems (wrong password, email already used, too many tries) are explained in plain words.
- **About & privacy.** What is collected, what is kept and for how long, and how to export or delete it. It also shows the app version, the server version and whether the detection model is ready. "Copy diagnostics" puts a short report on the clipboard for bug reports: versions, Android level and, on a child's phone, the protection flags and times. "Send to support" shares the same text through Android's share sheet, so you choose who gets it. It never includes messages, names, emails, passwords or keys.

### Child
- **A calm status screen.** It shows that protection is on, what needs fixing (notification access, battery optimisation), and when the phone last checked in. It never shows a count of "bad" messages.
- **Join your family.** It explains what the guardian must do first. Server refusals (profile missing, ID number mismatch, wrong code, already in another family) appear in plain words. If the child is removed from the family, the screen explains why protection stopped.
- **"I need help"** quietly tells the guardian, with an optional short note. With no internet, the request is kept on the phone and sent automatically once the phone is online, even with the app closed. If the phone's key was revoked, it is sent with the child's own sign-in when the app opens.
- **Test protection** checks the whole chain from one phone. The server runs its model on a fixed sample and the guardian receives a notification marked TEST. The result shows the server version and the model status. Test alerts are left out of all statistics.
- **Get support.** Advice on trusted adults, Israeli helplines (ERAN 1201, the 105 online-safety hotline, police 100; the Call button only opens the dialer), and an offline "Block, report, get help" guide for WhatsApp, Instagram, TikTok and Snapchat.
- **Answer a guardian's check-in** with one tap: "I'm OK", "Can we talk?" or "I need help".

## Privacy guarantees

These come from the code in this repository and the backend.

- **Which apps are read.** Only notifications from an allowlist of messaging and social apps are read (`NotificationFilter.kt`). Banking, email, login codes and all other apps are ignored on the phone. The guardian can also switch single apps off. Their messages then never leave the phone.
- **Safe messages are not stored.** Each message is sent to the server for checking. The server stores only messages it flags. Nothing is kept about safe messages, and the server's logs contain no message text.
- **Flagged messages.** The server keeps at most 280 characters of each one, with the app, the sender name as the notification showed it, the categories and the time. They are deleted automatically after the family's retention period (30 days at most). Guardians can delete any alert sooner.
- **Retraining.** A message is used to improve the model only if a guardian explicitly ticks "share this message" while reviewing it.
- **On the child's phone:**
  - Messages waiting for internet are encrypted with the Android Keystore (AES-256-GCM). They are kept for at most 24 hours and 200 items, and the file is deleted when the queue is empty.
  - Duplicate detection is done in memory on a hash, never on stored text.
  - Message text never passes into the Flutter (Dart) side.
- **Notifications** never contain message text. On a locked screen, alert notifications show only "CyberBully Guard". Pushes carry ids only.
- **On the guardian's phone.** The offline copy never includes message text and is wiped at sign-out.
- **Stored secrets.** ID numbers are stored only as a keyed hash plus the last 3 digits. Passwords are stored as bcrypt hashes. Refresh tokens and phone keys are stored as hashes.
- **No ads, analytics or third-party AI.** Firebase Cloud Messaging is used only to deliver notifications.

## Architecture

```
Child's phone                                   Server (FastAPI, cyberbully-api)          Guardian's phone
+-----------------------------+                 +------------------------------+          +------------------+
| Kotlin                      |  HTTPS, device  | /alerts/monitor/batch        |   FCM    | Flutter app      |
| NotificationService         |  token          |  -> own classifier model     |  push    | (Dart)           |
|  -> NotificationFilter      | --------------> |  -> family policy (apps,     | -------> |  dashboard,      |
|  -> Pipeline (debounce,     |                 |     sensitivity, quiet hrs)  |          |  alerts, reports |
|     batch, retry jobs)      |                 |  -> store ONLY flagged       | <------- |  REST + JWT with |
|  -> MessageQueue (encrypted)|                 | /devices/heartbeat (health)  |   REST   |  refresh tokens  |
|  HelpQueue, ListenerWatch   |                 | /alerts/help, /checkins, ... |          +------------------+
+-------------+---------------+                 +------------------------------+
              | MethodChannel (status only, never text)
+-------------v---------------+
| Flutter UI (Dart):          |
| status, join, help, tests   |
+-----------------------------+
```

- **Native side** (`android/app/src/main/kotlin/...`). Android binds the `NotificationListenerService` itself, so protection works with the app closed and no foreground service. Sending is event-driven: a debounce batches a burst of messages into one request. Failed sends retry with JobScheduler, using a network constraint and backoff. A heartbeat every 6 hours reports health (access, listener, battery, queue). There are no polling loops, alarms or wakelocks.
- **Credentials.**
  - The child's phone sends with a long-lived, revocable device token, so protection doesn't stop when a sign-in expires.
  - The app uses short-lived access tokens with rotating refresh tokens. Refreshes are single-flight, and an answer that arrives after sign-out is discarded.
- **Feature detection.** The app reads the server's `/openapi.json` and shows only features the server supports, so older servers simply hide new screens.
- **Dart code layout.**
  - `lib/services/`: API client, session, native channel, offline copy, and pure logic such as schedules, reminders, weekly summary and retry rules.
  - `lib/models/`: typed server responses.
  - `lib/screens/`: UI.
  - `lib/theme/` and `lib/widgets/`: the design system.

## Running the tests

App (this repository):

```
flutter analyze
flutter test
```

`test/` contains two kinds of tests:
- unit tests for the pure logic (retry rules, schedules, reminders, offline copy, weekly summary and similar);
- widget smoke tests that build real screens (sign-in, sign-up, join, child home, test protection, alerts, weekly summary and others) in light, dark and 1.8× text with a faked server and native channel. These catch layout overflows.

Backend (`cyberbully-api` repository):

```
python -m pytest tests -q
```

The release APK is built with `flutter build apk --release`.
