/// The guardian's first-run checklist (dashboard). Pure Dart, unit-tested in
/// test/guardian_onboarding_test.dart.
library;

enum OnboardingStep { familyCreated, childAdded, childLinked, protectionOn, testAlert }

class OnboardingItem {
  const OnboardingItem(this.step, this.title, this.hint, this.done);
  final OnboardingStep step;
  final String title;
  final String hint;
  final bool done;
}

class GuardianOnboarding {
  const GuardianOnboarding(this.items);
  final List<OnboardingItem> items;

  int get doneCount => items.where((i) => i.done).length;
  bool get complete => items.every((i) => i.done);
  double get progress => items.isEmpty ? 1 : doneCount / items.length;

  /// The first step not done yet (what the card's main button does).
  OnboardingItem? get next {
    for (final i in items) {
      if (!i.done) return i;
    }
    return null;
  }

  /// [registered]: children the guardian added (name + ID).
  /// [linked]: children whose account joined. [protectedChildren]: linked
  /// children whose phone reports protection on. [testAlertSeen]: an alert
  /// marked is_test exists (or existed) for this family.
  factory GuardianOnboarding.from({
    required bool familyCreated,
    required int registered,
    required int linked,
    required int protectedChildren,
    required bool testAlertSeen,
  }) =>
      GuardianOnboarding([
        OnboardingItem(OnboardingStep.familyCreated, 'Family created',
            'Your family is set up on the server.', familyCreated),
        OnboardingItem(
            OnboardingStep.childAdded,
            'Add your child',
            'Their first name, last name and ID number, exactly as they will sign up.',
            registered > 0 || linked > 0),
        OnboardingItem(
            OnboardingStep.childLinked,
            'Child joins with the invite code',
            'On the child\'s phone: sign up as a child, then enter the code.',
            linked > 0),
        OnboardingItem(
            OnboardingStep.protectionOn,
            'Protection is on',
            'The child turns on notification access on their phone.',
            protectedChildren > 0),
        OnboardingItem(
            OnboardingStep.testAlert,
            'Test alert received',
            'On the child\'s phone: Test protection, then "Send a test alert".',
            testAlertSeen),
      ]);
}

/// Text for the share sheet. Contains only the invite code and the steps.
String inviteShareText(String code) =>
    'Join our family in CyberBully Guard.\n'
    '1. Install the app and sign up as a child (same name and ID number I entered).\n'
    '2. Enter this invite code: $code';
