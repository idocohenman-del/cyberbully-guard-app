/// What CyberBully Guard collects and keeps, in plain words, for the in-app
/// "About & privacy" screen. Static content checked against the server code
/// (api/routers/alerts.py, api/retention.py, api/security.py, auth_utils.py).
library;

class PrivacySection {
  const PrivacySection(this.title, this.points);
  final String title;
  final List<String> points;
}

class PrivacyFacts {
  PrivacyFacts._();

  static const sections = <PrivacySection>[
    PrivacySection('On the child\'s phone', [
      'Only notifications from supported messaging and social apps are read. Banking, '
          'email, login codes and every other app are ignored and never leave the phone.',
      'A guardian can switch single apps off. Their messages are then never sent anywhere.',
      'Messages waiting for internet are kept encrypted on the phone and sent later.',
    ]),
    PrivacySection('On the server', [
      'Each message is checked by CyberBully Guard\'s own detection model on our server. '
          'No other AI service sees it.',
      'Safe messages are not stored. Nothing about them is kept.',
      'For a message flagged as hurtful, the server keeps up to 280 characters of it, '
          'the app, the sender\'s name as the notification showed it, the categories and the time.',
      'Flagged messages are deleted automatically after the family\'s retention period '
          '(30 days at most). Guardians can delete any alert sooner.',
      'A message is used to improve detection only if a guardian ticks "share this message" '
          'when reviewing it. Otherwise only labels and scores are recorded.',
      'ID numbers are stored only as a keyed hash plus the last 3 digits. Passwords are '
          'stored only as bcrypt hashes, and sign-in and phone keys only as hashes.',
    ]),
    PrivacySection('Notifications', [
      'Notifications never contain message text. On a locked screen, alert notifications '
          'show only "CyberBully Guard".',
      'Notifications are delivered by Google Firebase Cloud Messaging. There are no ads and no '
          'analytics or tracking services.',
    ]),
    PrivacySection('On the guardian\'s phone', [
      'An offline copy of the alert list is kept so the app opens without internet. It never '
          'includes message text, and it is wiped when you sign out.',
    ]),
    PrivacySection('Your choices', [
      'Download everything stored about your account: Settings > Download my data.',
      'Delete your account and its data: Settings > Delete account.',
      'A child can sign out on their phone at any time. Their guardian sees that protection is off.',
    ]),
  ];
}
