import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:storylingo/core/prefs/prefs_keys.dart';
import 'package:storylingo/core/prefs/prefs_repository.dart';
import 'package:storylingo/features/onboarding/domain/onboarding_draft.dart';
import 'package:storylingo/features/onboarding/domain/onboarding_step.dart';
import 'package:storylingo/features/onboarding/domain/user_level.dart';
import 'package:storylingo/features/onboarding/domain/user_prefs.dart';
import 'package:storylingo/features/reading/domain/reading_mode.dart';

Future<PrefsRepository> _repositoryWith(Map<String, Object> values) async {
  SharedPreferences.setMockInitialValues(values);
  final sharedPreferences = await SharedPreferences.getInstance();
  return PrefsRepository(sharedPreferences);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('defaults are returned when no key is present', () async {
    final repository = await _repositoryWith({});
    final prefs = repository.load();

    expect(prefs.level, UserLevel.a2);
    expect(prefs.interests, isEmpty);
    expect(prefs.onboardingCompleted, isFalse);
    expect(prefs.themeMode, ThemeMode.system);
  });

  test('preferences round-trip through storage', () async {
    final repository = await _repositoryWith({});
    const saved = UserPrefs(
      level: UserLevel.b2,
      interests: ['gothic', 'mystery'],
      onboardingCompleted: true,
      themeMode: ThemeMode.dark,
    );

    await repository.save(saved);
    final loaded = repository.load();

    expect(loaded.level, UserLevel.b2);
    expect(loaded.interests, ['gothic', 'mystery']);
    expect(loaded.onboardingCompleted, isTrue);
    expect(loaded.themeMode, ThemeMode.dark);
  });

  test('corrupted values fall back to defaults without throwing', () async {
    final repository = await _repositoryWith({
      PrefsKeys.userLevel: 'zzz',
      PrefsKeys.onboardingCompleted: 'yes',
      PrefsKeys.userInterests: 'not-a-list',
      PrefsKeys.themeMode: 42,
    });

    final prefs = repository.load();

    expect(prefs.level, UserLevel.a2);
    expect(prefs.interests, isEmpty);
    expect(prefs.onboardingCompleted, isFalse);
    expect(prefs.themeMode, ThemeMode.system);
  });

  test('reading mode and audio speed round-trip', () async {
    final repository = await _repositoryWith({});

    expect(repository.loadReadingMode(), ReadingMode.read);
    expect(repository.loadAudioSpeed(), 1.0);

    await repository.saveReadingMode(ReadingMode.readListen);
    await repository.saveAudioSpeed(1.25);

    expect(repository.loadReadingMode(), ReadingMode.readListen);
    expect(repository.loadAudioSpeed(), 1.25);
  });

  test('unknown reading mode and speed fall back to defaults', () async {
    final repository = await _repositoryWith({
      PrefsKeys.readingMode: 'karaoke',
      PrefsKeys.audioSpeed: 2.0,
    });

    expect(repository.loadReadingMode(), ReadingMode.read);
    expect(repository.loadAudioSpeed(), 1.0);
  });

  test('schema version is written once', () async {
    final repository = await _repositoryWith({});
    await repository.ensureSchemaVersion();

    final sharedPreferences = await SharedPreferences.getInstance();
    expect(
      sharedPreferences.getInt(PrefsKeys.schemaVersion),
      PrefsRepository.currentSchemaVersion,
    );
  });

  test('onboarding draft round-trips through storage', () async {
    final repository = await _repositoryWith({});
    const draft = OnboardingDraft(
      step: OnboardingStep.levelTest,
      questionIndex: 3,
      answers: [2, 1, 0],
      interests: ['mystery', 'gothic'],
      level: UserLevel.b1,
    );

    await repository.saveOnboardingDraft(draft);
    final loaded = repository.loadOnboardingDraft();

    expect(loaded, isNotNull);
    expect(loaded!.step, OnboardingStep.levelTest);
    expect(loaded.questionIndex, 3);
    expect(loaded.answers, [2, 1, 0]);
    expect(loaded.interests, ['mystery', 'gothic']);
    expect(loaded.level, UserLevel.b1);
  });

  test('a cleared or welcome draft does not resume', () async {
    final repository = await _repositoryWith({});
    expect(repository.loadOnboardingDraft(), isNull);

    await repository.saveOnboardingDraft(
      const OnboardingDraft(step: OnboardingStep.consent),
    );
    expect(repository.loadOnboardingDraft()!.step, OnboardingStep.consent);

    await repository.clearOnboardingDraft();
    expect(repository.loadOnboardingDraft(), isNull);
  });

  test('corrupted draft answers restart the test without throwing', () async {
    final repository = await _repositoryWith({
      PrefsKeys.onboardingStep: 'level_test',
      PrefsKeys.onboardingQuestion: 4,
      PrefsKeys.onboardingAnswers: 'not-json',
      PrefsKeys.onboardingLevel: 'zzz',
    });

    final loaded = repository.loadOnboardingDraft();

    expect(loaded, isNotNull);
    expect(loaded!.answers, isEmpty);
    expect(loaded.questionIndex, 0);
    expect(loaded.level, isNull);
  });

  test('v1 -> v2 clears the draft of a completed install', () async {
    final repository = await _repositoryWith({
      PrefsKeys.schemaVersion: 1,
      PrefsKeys.onboardingCompleted: true,
      PrefsKeys.onboardingStep: 'level_test',
      PrefsKeys.onboardingAnswers: '[1,2]',
      PrefsKeys.onboardingInterests: <String>['mystery'],
    });

    await repository.ensureSchemaVersion();

    expect(repository.loadOnboardingDraft(), isNull);
    expect(repository.load().onboardingCompleted, isTrue);
    final sharedPreferences = await SharedPreferences.getInstance();
    expect(sharedPreferences.getInt(PrefsKeys.schemaVersion), 2);
  });

  test('v1 -> v2 keeps the draft of an install still onboarding', () async {
    final repository = await _repositoryWith({
      PrefsKeys.schemaVersion: 1,
      PrefsKeys.onboardingCompleted: false,
      PrefsKeys.onboardingStep: 'level_test',
      PrefsKeys.onboardingAnswers: '[1,2]',
    });

    await repository.ensureSchemaVersion();

    final loaded = repository.loadOnboardingDraft();
    expect(loaded, isNotNull);
    expect(loaded!.step, OnboardingStep.levelTest);
    expect(loaded.answers, [1, 2]);
  });
}
