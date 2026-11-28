import 'package:flutter/foundation.dart';

import 'onboarding_step.dart';
import 'user_level.dart';

/// Resumable progress of the entry journey. Cleared once onboarding completes.
@immutable
class OnboardingDraft {
  const OnboardingDraft({
    required this.step,
    this.questionIndex = 0,
    this.answers = const [],
    this.interests = const [],
    this.level,
  });

  final OnboardingStep step;
  final int questionIndex;
  final List<int> answers;
  final List<String> interests;
  final UserLevel? level;
}
