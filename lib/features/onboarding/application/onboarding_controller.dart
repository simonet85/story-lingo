import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/prefs/user_prefs_provider.dart';
import '../../telemetry/presentation/telemetry_provider.dart';
import '../domain/interest.dart';
import '../domain/level_scoring.dart';
import '../domain/level_test_question.dart';
import '../domain/onboarding_draft.dart';
import '../domain/onboarding_step.dart';
import '../domain/user_level.dart';

export '../domain/onboarding_step.dart';

@immutable
class OnboardingState {
  const OnboardingState({
    this.step = OnboardingStep.welcome,
    this.questionIndex = 0,
    this.answers = const [],
    this.interests = const {},
    this.level,
  });

  final OnboardingStep step;
  final int questionIndex;
  final List<int> answers;
  final Set<String> interests;
  final UserLevel? level;

  int? get currentAnswer =>
      questionIndex < answers.length ? answers[questionIndex] : null;

  OnboardingState copyWith({
    OnboardingStep? step,
    int? questionIndex,
    List<int>? answers,
    Set<String>? interests,
    UserLevel? level,
  }) => OnboardingState(
    step: step ?? this.step,
    questionIndex: questionIndex ?? this.questionIndex,
    answers: answers ?? this.answers,
    interests: interests ?? this.interests,
    level: level ?? this.level,
  );
}

final onboardingControllerProvider =
    NotifierProvider<OnboardingController, OnboardingState>(
      OnboardingController.new,
    );

class OnboardingController extends Notifier<OnboardingState> {
  @override
  OnboardingState build() {
    final draft = ref.watch(prefsRepositoryProvider).loadOnboardingDraft();
    if (draft == null) return const OnboardingState();
    return OnboardingState(
      step: draft.step,
      questionIndex: draft.questionIndex,
      answers: List<int>.unmodifiable(draft.answers),
      interests: Interest.orderedIds(draft.interests).toSet(),
      level: draft.level,
    );
  }

  Future<void> start() async {
    state = state.copyWith(step: OnboardingStep.interests);
    await _persistDraft();
  }

  Future<bool> continueFromInterests() async {
    if (state.interests.length < 2) return false;
    state = state.copyWith(step: OnboardingStep.levelTest);
    await _persistDraft();
    return true;
  }

  Future<void> toggleInterest(String id) async {
    final interests = {...state.interests};
    if (!interests.remove(id)) {
      interests.add(id);
    }
    state = state.copyWith(interests: interests);
    await _persistDraft();
  }

  Future<void> selectAnswer(int optionIndex) async {
    final answers = List<int>.of(state.answers);
    if (state.questionIndex < answers.length) {
      answers[state.questionIndex] = optionIndex;
    } else {
      answers.add(optionIndex);
    }
    state = state.copyWith(answers: answers);
    await _persistDraft();
  }

  Future<void> nextQuestion(List<LevelTestQuestion> questions) async {
    if (state.questionIndex + 1 < questions.length) {
      state = state.copyWith(questionIndex: state.questionIndex + 1);
      await _persistDraft();
      return;
    }
    final level = LevelScoring.estimate(
      questions: questions,
      answers: _answersPaddedTo(questions.length),
    );
    state = state.copyWith(step: OnboardingStep.result, level: level);
    await _persistDraft();
  }

  Future<void> continueFromResult() async {
    state = state.copyWith(step: OnboardingStep.consent);
    await _persistDraft();
  }

  Future<void> continueFromConsent() async {
    state = state.copyWith(step: OnboardingStep.account);
    await _persistDraft();
  }

  /// Moves one step back; returns false at the welcome screen (exit the app).
  Future<bool> back() async {
    switch (state.step) {
      case OnboardingStep.welcome:
        return false;
      case OnboardingStep.interests:
        state = state.copyWith(step: OnboardingStep.welcome);
        await ref.read(prefsRepositoryProvider).clearOnboardingDraft();
      case OnboardingStep.levelTest:
        if (state.questionIndex > 0) {
          state = state.copyWith(questionIndex: state.questionIndex - 1);
          await _persistDraft();
        } else {
          state = state.copyWith(step: OnboardingStep.interests);
          await _persistDraft();
        }
      case OnboardingStep.result:
        state = state.copyWith(
          step: OnboardingStep.levelTest,
          questionIndex: state.answers.isEmpty ? 0 : state.answers.length - 1,
        );
        await _persistDraft();
      case OnboardingStep.consent:
        state = state.copyWith(step: OnboardingStep.result);
        await _persistDraft();
      case OnboardingStep.account:
        state = state.copyWith(step: OnboardingStep.consent);
        await _persistDraft();
    }
    return true;
  }

  Future<bool> complete() async {
    if (state.interests.length < 2) return false;
    final level = state.level ?? UserLevel.a2;
    final interests = Interest.orderedIds(state.interests);
    try {
      await ref
          .read(userPrefsProvider.notifier)
          .completeOnboarding(level: level, interests: interests);
      await ref.read(prefsRepositoryProvider).clearOnboardingDraft();
      await ref
          .read(telemetryProvider.notifier)
          .record(
            'onboarding_completed',
            properties: {'level': level.id, 'interestsCount': interests.length},
          );
      state = const OnboardingState();
      return true;
    } catch (_) {
      return false;
    }
  }

  List<int?> _answersPaddedTo(int length) => [
    for (var index = 0; index < length; index++)
      index < state.answers.length ? state.answers[index] : null,
  ];

  Future<void> _persistDraft() async {
    await ref
        .read(prefsRepositoryProvider)
        .saveOnboardingDraft(
          OnboardingDraft(
            step: state.step,
            questionIndex: state.questionIndex,
            answers: state.answers,
            interests: Interest.orderedIds(state.interests),
            level: state.level,
          ),
        );
  }
}
