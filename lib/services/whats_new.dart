/// "What's new" notes, shown once per app update (not on a fresh install).
/// Pure logic here (test/round4_logic_test.dart); the sheet is
/// lib/screens/whats_new_sheet.dart.
library;

class WhatsNewItem {
  const WhatsNewItem(this.icon, this.title, this.body);

  /// A Material icon name, resolved by the sheet (keeps this file Flutter-free).
  final String icon;
  final String title;
  final String body;
}

class WhatsNew {
  WhatsNew._();

  /// Bump when there is something new to tell. Stored per phone.
  static const version = 4;

  static const prefKey = 'whats_new_seen_version';

  /// [seen]: stored version (null = never stored). [signedIn]: someone was
  /// already signed in at start-up, i.e. this is an update, not a new install.
  static bool shouldShow({required int? seen, required bool signedIn}) {
    if (seen == null) return signedIn;
    return seen < version;
  }

  static List<WhatsNewItem> itemsFor({required bool guardian}) => guardian
      ? const [
          WhatsNewItem('checklist', 'Setup checklist',
              'The dashboard walks you through adding your child and testing protection.'),
          WhatsNewItem('notifications', 'Tap a notification, see the alert',
              'Alert notifications now open that alert directly.'),
          WhatsNewItem('search', 'Search and filters',
              'Search alerts, filter by category or review status, and mark them all read (with Undo).'),
          WhatsNewItem('cloud_off', 'Works offline',
              'The app opens without internet and shows what it saved (without message text).'),
          WhatsNewItem('history', 'Protection history',
              'See when protection was on or off on each child\'s phone.'),
        ]
      : const [
          WhatsNewItem('fact_check', 'Test protection',
              'Check that alerts reach your guardian, without anyone sending you anything.'),
          WhatsNewItem('volunteer', 'Help, even offline',
              '"I need help" is saved when there is no internet and sent as soon as you are online.'),
          WhatsNewItem('support', 'Get support',
              'Helplines and tips, one tap away.'),
        ];
}
