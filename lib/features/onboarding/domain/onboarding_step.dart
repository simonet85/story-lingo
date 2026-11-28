enum OnboardingStep {
  welcome(id: 'welcome'),
  interests(id: 'interests', number: 1),
  levelTest(id: 'level_test', number: 2),
  result(id: 'result', number: 3),
  consent(id: 'consent', number: 4),
  account(id: 'account', number: 5);

  const OnboardingStep({required this.id, this.number});

  static const int totalNumberedSteps = 5;

  final String id;

  /// 1-based step number shown to the user; null for the welcome screen.
  final int? number;

  static OnboardingStep? fromId(String? id) {
    for (final step in values) {
      if (step.id == id) return step;
    }
    return null;
  }
}
