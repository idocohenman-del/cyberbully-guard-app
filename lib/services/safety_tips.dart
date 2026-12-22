/// Static, offline content for the child's "Block, report, get help" screen.
/// Kept as data (no Flutter) so it is easy to review and test.
library;

class AppHowTo {
  const AppHowTo(this.app, this.block, this.report, {this.extra});
  final String app;
  final String block;
  final String report;
  final String? extra;
}

class Helpline {
  const Helpline(this.number, this.name, this.about);
  final String number;
  final String name;
  final String about;
}

class SafetyTips {
  SafetyTips._();

  static const apps = <AppHowTo>[
    AppHowTo(
      'WhatsApp',
      'Open the chat, tap the person\'s name at the top, scroll down and tap Block.',
      'In the same place, tap Report. You can report a whole group too.',
      extra: 'Groups: you can leave a group at any time, and in Settings > Privacy > Groups '
          'choose who can add you.',
    ),
    AppHowTo(
      'Instagram',
      'Go to their profile, tap the three dots (top right) and choose Block.',
      'Same menu: Report. For a single message, press and hold it, then Report.',
      extra: 'Restrict hides their comments from others without them knowing.',
    ),
    AppHowTo(
      'TikTok',
      'Go to their profile, tap the share arrow or the dots (top right) and choose Block.',
      'Same menu: Report. For a comment, press and hold it, then Report.',
      extra: 'In Settings > Privacy you can limit who can comment on or message you.',
    ),
    AppHowTo(
      'Snapchat',
      'Press and hold their name, tap Manage Friendship (or More) and choose Block.',
      'Same menu: Report. Snaps and chats can be reported by pressing and holding them.',
    ),
  ];

  static const steps = <String>[
    'You don\'t have to answer. Replying usually makes it worse.',
    'Take a screenshot first, so there is proof even if they delete it.',
    'Block them, then report them in the app. They are not told who reported.',
    'Never send photos, codes or money because someone pressures or threatens you.',
    'Tell an adult you trust: a parent, a relative, a teacher or the school counsellor.',
  ];

  static const helplines = <Helpline>[
    Helpline('1201', 'ERAN', 'Emotional support. Talk to someone, about anything.'),
    Helpline('105', 'Online safety hotline', 'For kids hurt, threatened or blackmailed online.'),
    Helpline('100', 'Police', 'If you are in danger right now.'),
  ];

  static const menusChangeNote =
      'Apps move their menus around between versions. If you can\'t find it, look for '
      '"Block" or "Report" in the person\'s profile or in the chat\'s menu.';
}
