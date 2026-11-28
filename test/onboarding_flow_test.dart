import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:storylingo/app.dart';
import 'package:storylingo/core/prefs/prefs_keys.dart';
import 'package:storylingo/core/prefs/prefs_repository.dart';
import 'package:storylingo/core/prefs/user_prefs_provider.dart';
import 'package:storylingo/features/account/presentation/auth_provider.dart';
import 'package:storylingo/features/content/data/content_repository.dart';
import 'package:storylingo/features/onboarding/data/level_test_repository.dart';
import 'package:storylingo/features/program/data/program_repository.dart';
import 'package:storylingo/features/program/presentation/program_provider.dart';
import 'package:storylingo/features/reading/data/reading_progress_repository.dart';
import 'package:storylingo/features/reading/presentation/reading_progress_provider.dart';
import 'package:storylingo/features/telemetry/data/telemetry_repository.dart';
import 'package:storylingo/features/telemetry/presentation/telemetry_provider.dart';
import 'package:storylingo/features/vocabulary/data/saved_words_repository.dart';
import 'package:storylingo/features/vocabulary/data/srs_repository.dart';
import 'package:storylingo/features/vocabulary/presentation/saved_words_provider.dart';
import 'package:storylingo/features/vocabulary/presentation/srs_provider.dart';

import 'support/in_memory_token_store.dart';

/// Reads assets straight from disk: the platform asset channel stays pending
/// when a second widget test loads the same file through rootBundle.
class _FileAssetBundle extends CachingAssetBundle {
  @override
  Future<ByteData> load(String key) async =>
      ByteData.sublistView(File(key).readAsBytesSync());

  @override
  Future<String> loadString(String key, {bool cache = true}) async =>
      File(key).readAsStringSync();
}

Widget _scope(PrefsRepository repository, SharedPreferences sharedPreferences) {
  return ProviderScope(
    overrides: [
      prefsRepositoryProvider.overrideWithValue(repository),
      levelTestRepositoryProvider.overrideWithValue(
        LevelTestRepository(bundle: _FileAssetBundle()),
      ),
      contentRepositoryProvider.overrideWithValue(
        ContentRepository(bundle: _FileAssetBundle()),
      ),
      readingProgressRepositoryProvider.overrideWithValue(
        ReadingProgressRepository(sharedPreferences),
      ),
      savedWordsRepositoryProvider.overrideWithValue(
        SavedWordsRepository(sharedPreferences),
      ),
      srsRepositoryProvider.overrideWithValue(SrsRepository(sharedPreferences)),
      programRepositoryProvider.overrideWithValue(
        ProgramRepository(sharedPreferences),
      ),
      telemetryRepositoryProvider.overrideWithValue(
        TelemetryRepository(sharedPreferences),
      ),
      tokenStoreProvider.overrideWithValue(InMemoryTokenStore()),
    ],
    child: const StorylingoApp(),
  );
}

Future<(PrefsRepository, SharedPreferences)> _repository(
  Map<String, Object> storedValues,
) async {
  SharedPreferences.setMockInitialValues(storedValues);
  final sharedPreferences = await SharedPreferences.getInstance();
  final repository = PrefsRepository(sharedPreferences);
  await repository.ensureSchemaVersion();
  return (repository, sharedPreferences);
}

Future<Widget> _buildApp(Map<String, Object> storedValues) async {
  final (repository, sharedPreferences) = await _repository(storedValues);
  return _scope(repository, sharedPreferences);
}

Future<void> _startInterests(WidgetTester tester) async {
  await tester.tap(find.text('Commencer'));
  await tester.pumpAndSettle();
  expect(find.text('Étape 1 sur 5'), findsOneWidget);
}

Future<void> _selectInterests(WidgetTester tester) async {
  await tester.tap(find.byKey(const ValueKey('interest-mystery')));
  await tester.tap(find.byKey(const ValueKey('interest-gothic')));
  await tester.pumpAndSettle();
  await tester.tap(find.widgetWithText(FilledButton, 'Suivant'));
  await tester.pumpAndSettle();
}

Future<void> _answerQuestion(
  WidgetTester tester,
  int question,
  int total,
) async {
  expect(find.text('Question $question sur $total'), findsOneWidget);
  final answer = find.byKey(const ValueKey('answer-0'));
  await tester.ensureVisible(answer);
  await tester.pumpAndSettle();
  await tester.tap(answer);
  await tester.pump();
  final label = question == total ? 'Voir mon niveau' : 'Suivant';
  await tester.tap(find.widgetWithText(FilledButton, label));
  await tester.pumpAndSettle();
}

Future<void> _reachResult(WidgetTester tester) async {
  await _startInterests(tester);
  await _selectInterests(tester);
  expect(find.text('Étape 2 sur 5'), findsOneWidget);
  for (var index = 1; index <= 10; index++) {
    await _answerQuestion(tester, index, 10);
  }
}

const _entryTextScales = [1.3, 1.6, 2.0];

void _setEntryViewport(WidgetTester tester, double scale) {
  tester.view.physicalSize = const Size(1170, 2532);
  tester.view.devicePixelRatio = 3;
  tester.platformDispatcher.textScaleFactorTestValue = scale;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
}

void _expectNoOverflow(WidgetTester tester) {
  final errors = <Object>[];
  while (true) {
    final error = tester.takeException();
    if (error == null) break;
    errors.add(error);
  }
  expect(errors, isEmpty, reason: 'Débordement de mise en page : $errors');
}

Future<void> _expectTapTarget(WidgetTester tester, Finder finder) async {
  await tester.ensureVisible(finder);
  await tester.pumpAndSettle();
  final size = tester.getSize(finder);
  expect(size.height, greaterThanOrEqualTo(48), reason: 'cible trop basse');
  expect(size.width, greaterThanOrEqualTo(48), reason: 'cible trop étroite');
}

void main() {
  testWidgets('fresh start walks the 5 steps and completes to Today', (
    tester,
  ) async {
    final (repository, sharedPreferences) = await _repository({});
    await tester.pumpWidget(_scope(repository, sharedPreferences));
    await tester.pumpAndSettle();

    expect(find.text('Commencer'), findsOneWidget);
    expect(find.text('Aujourd’hui'), findsNothing);

    await _reachResult(tester);
    expect(find.text('Ton niveau estimé'), findsOneWidget);
    expect(find.text('Étape 3 sur 5'), findsOneWidget);
    expect(find.text('Ton premier livre'), findsOneWidget);
    expect(
      find.text('La Légende de Sleepy Hollow · Washington Irving'),
      findsOneWidget,
    );

    await tester.tap(find.widgetWithText(FilledButton, 'Suivant'));
    await tester.pumpAndSettle();
    expect(find.text('Étape 4 sur 5'), findsOneWidget);

    final continueButton = find.widgetWithText(FilledButton, 'Suivant');
    expect(tester.widget<FilledButton>(continueButton).onPressed, isNull);

    await tester.tap(find.byKey(const ValueKey('consent-share')));
    await tester.pumpAndSettle();
    expect(sharedPreferences.getBool(PrefsKeys.analyticsConsent), isTrue);
    expect(tester.widget<FilledButton>(continueButton).onPressed, isNotNull);

    await tester.tap(continueButton);
    await tester.pumpAndSettle();
    expect(find.text('Étape 5 sur 5'), findsOneWidget);
    expect(find.text('Continuer sans compte'), findsOneWidget);

    await tester.tap(find.text('Continuer sans compte'));
    await tester.pumpAndSettle();

    expect(find.text('Aujourd’hui'), findsWidgets);
    expect(find.text('Commencer'), findsNothing);
    expect(sharedPreferences.getBool(PrefsKeys.onboardingCompleted), isTrue);
    expect(sharedPreferences.containsKey(PrefsKeys.onboardingStep), isFalse);

    final events = TelemetryRepository(sharedPreferences)
        .load()
        .where((event) => event.name == 'onboarding_completed')
        .toList();
    expect(events, hasLength(1));
    expect(events.single.properties['level'], 'a2');
    expect(events.single.properties['interestsCount'], 2);
  });

  testWidgets('closing mid-test resumes at the same question', (tester) async {
    final (repository, sharedPreferences) = await _repository({});
    await tester.pumpWidget(_scope(repository, sharedPreferences));
    await tester.pumpAndSettle();

    await _startInterests(tester);
    await _selectInterests(tester);
    await _answerQuestion(tester, 1, 10);
    await _answerQuestion(tester, 2, 10);
    expect(find.text('Question 3 sur 10'), findsOneWidget);

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pumpAndSettle();
    await tester.pumpWidget(_scope(repository, sharedPreferences));
    await tester.pumpAndSettle();

    expect(find.text('Étape 2 sur 5'), findsOneWidget);
    expect(find.text('Question 3 sur 10'), findsOneWidget);
    expect(find.text('Commencer'), findsNothing);
  });

  testWidgets('une bonne réponse révèle la correction et l’explication', (
    tester,
  ) async {
    await tester.pumpWidget(await _buildApp({}));
    await tester.pumpAndSettle();

    await _startInterests(tester);
    await _selectInterests(tester);
    expect(find.text('Bonne réponse !'), findsNothing);

    final answer = find.byKey(const ValueKey('answer-0'));
    await tester.ensureVisible(answer);
    await tester.pumpAndSettle();
    await tester.tap(answer);
    await tester.pumpAndSettle();

    expect(find.text('Bonne réponse !'), findsOneWidget);
    expect(
      find.text('Après « yesterday », le passé simple « went » est attendu.'),
      findsOneWidget,
    );
    expect(find.textContaining('La bonne réponse est'), findsNothing);
  });

  testWidgets(
    'une mauvaise réponse affiche la bonne réponse et l’explication',
    (tester) async {
      await tester.pumpWidget(await _buildApp({}));
      await tester.pumpAndSettle();

      await _startInterests(tester);
      await _selectInterests(tester);

      final answer = find.byKey(const ValueKey('answer-1'));
      await tester.ensureVisible(answer);
      await tester.pumpAndSettle();
      await tester.tap(answer);
      await tester.pumpAndSettle();

      expect(find.text('La bonne réponse est A : went'), findsOneWidget);
      expect(
        find.text('Après « yesterday », le passé simple « went » est attendu.'),
        findsOneWidget,
      );
      expect(find.text('Bonne réponse !'), findsNothing);
    },
  );

  testWidgets('la réponse est verrouillée après la révélation', (tester) async {
    await tester.pumpWidget(await _buildApp({}));
    await tester.pumpAndSettle();

    await _startInterests(tester);
    await _selectInterests(tester);

    final wrong = find.byKey(const ValueKey('answer-1'));
    await tester.ensureVisible(wrong);
    await tester.pumpAndSettle();
    await tester.tap(wrong);
    await tester.pumpAndSettle();
    expect(find.text('La bonne réponse est A : went'), findsOneWidget);

    final correct = find.byKey(const ValueKey('answer-0'));
    await tester.ensureVisible(correct);
    await tester.tap(correct);
    await tester.pumpAndSettle();

    expect(find.text('La bonne réponse est A : went'), findsOneWidget);
    expect(find.text('Bonne réponse !'), findsNothing);
  });

  testWidgets('la révélation reste visible au retour sur la question', (
    tester,
  ) async {
    await tester.pumpWidget(await _buildApp({}));
    await tester.pumpAndSettle();

    await _startInterests(tester);
    await _selectInterests(tester);
    await _answerQuestion(tester, 1, 10);
    expect(find.text('Question 2 sur 10'), findsOneWidget);

    await tester.tap(find.byTooltip('Question précédente'));
    await tester.pumpAndSettle();

    expect(find.text('Question 1 sur 10'), findsOneWidget);
    expect(find.text('Bonne réponse !'), findsOneWidget);
    expect(
      find.text('Après « yesterday », le passé simple « went » est attendu.'),
      findsOneWidget,
    );
  });

  testWidgets('system back walks the steps backwards', (tester) async {
    await tester.pumpWidget(await _buildApp({}));
    await tester.pumpAndSettle();

    await _startInterests(tester);
    await _selectInterests(tester);
    await _answerQuestion(tester, 1, 10);
    await _answerQuestion(tester, 2, 10);

    await tester.tap(find.byTooltip('Question précédente'));
    await tester.pumpAndSettle();
    expect(find.text('Question 2 sur 10'), findsOneWidget);

    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.text('Question 1 sur 10'), findsOneWidget);

    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.text('Étape 1 sur 5'), findsOneWidget);

    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.text('Commencer'), findsOneWidget);
  });

  testWidgets('completed onboarding boots into the shell with stored theme', (
    tester,
  ) async {
    await tester.pumpWidget(
      await _buildApp({
        PrefsKeys.onboardingCompleted: true,
        PrefsKeys.userLevel: 'b1',
        PrefsKeys.userInterests: <String>['mystery', 'adventure'],
        PrefsKeys.themeMode: 'dark',
      }),
    );
    await tester.pumpAndSettle();

    expect(find.text('Aujourd’hui'), findsWidgets);
    expect(find.text('Commencer'), findsNothing);

    final materialApp = tester.widget<MaterialApp>(find.byType(MaterialApp));
    expect(materialApp.themeMode, ThemeMode.dark);
  });

  for (final scale in _entryTextScales) {
    testWidgets('le parcours d’entrée reste utilisable à l’échelle $scale', (
      tester,
    ) async {
      _setEntryViewport(tester, scale);
      await tester.pumpWidget(await _buildApp({}));
      await tester.pumpAndSettle();
      _expectNoOverflow(tester);

      final start = find.widgetWithText(FilledButton, 'Commencer');
      await _expectTapTarget(tester, start);
      await tester.tap(start);
      await tester.pumpAndSettle();
      _expectNoOverflow(tester);

      final mystery = find.byKey(const ValueKey('interest-mystery'));
      await _expectTapTarget(tester, mystery);
      await tester.tap(mystery);
      await tester.tap(find.byKey(const ValueKey('interest-gothic')));
      await tester.pumpAndSettle();
      _expectNoOverflow(tester);
      await tester.tap(find.widgetWithText(FilledButton, 'Suivant'));
      await tester.pumpAndSettle();
      _expectNoOverflow(tester);

      for (var index = 1; index <= 10; index++) {
        _expectNoOverflow(tester);
        await _answerQuestion(tester, index, 10);
      }
      expect(find.text('Ton niveau estimé'), findsOneWidget);
      _expectNoOverflow(tester);

      await tester.tap(find.widgetWithText(FilledButton, 'Suivant'));
      await tester.pumpAndSettle();
      _expectNoOverflow(tester);

      final consent = find.byKey(const ValueKey('consent-share'));
      await _expectTapTarget(tester, consent);
      await tester.tap(consent);
      await tester.pumpAndSettle();
      _expectNoOverflow(tester);
      await tester.tap(find.widgetWithText(FilledButton, 'Suivant'));
      await tester.pumpAndSettle();
      _expectNoOverflow(tester);
      expect(find.text('Étape 5 sur 5'), findsOneWidget);

      final skipAccount = find.widgetWithText(
        OutlinedButton,
        'Continuer sans compte',
      );
      await _expectTapTarget(tester, skipAccount);
      await tester.tap(skipAccount);
      await tester.pumpAndSettle();
      _expectNoOverflow(tester);
      expect(find.text('Aujourd’hui'), findsWidgets);
    });
  }
}
