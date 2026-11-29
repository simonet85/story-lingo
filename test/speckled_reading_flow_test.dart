import 'package:flutter/gestures.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:storylingo/app.dart';
import 'package:storylingo/core/prefs/prefs_keys.dart';
import 'package:storylingo/core/prefs/prefs_repository.dart';
import 'package:storylingo/core/prefs/user_prefs_provider.dart';
import 'package:storylingo/features/library/presentation/catalogue_book_card.dart';
import 'package:storylingo/features/program/data/program_repository.dart';
import 'package:storylingo/features/program/presentation/program_provider.dart';
import 'package:storylingo/features/reading/data/reading_progress_repository.dart';
import 'package:storylingo/features/reading/presentation/audio_providers.dart';
import 'package:storylingo/features/reading/presentation/reading_progress_provider.dart';
import 'package:storylingo/features/telemetry/data/telemetry_repository.dart';
import 'package:storylingo/features/telemetry/presentation/telemetry_provider.dart';
import 'package:storylingo/features/vocabulary/data/saved_words_repository.dart';
import 'package:storylingo/features/vocabulary/data/srs_repository.dart';
import 'package:storylingo/features/vocabulary/presentation/pronunciation_providers.dart';
import 'package:storylingo/features/vocabulary/presentation/review_screen.dart';
import 'package:storylingo/features/vocabulary/presentation/saved_words_provider.dart';
import 'package:storylingo/features/vocabulary/presentation/srs_provider.dart';

import 'support/fake_audio_engine.dart';
import 'support/fake_word_pronouncer.dart';

const String _audioAsset =
    'assets/content/speckled-band-b1/audio/chapter-01.mp3';

class _Harness {
  final List<FakeAudioEngine> engines = [];
  final FakeWordPronouncer pronouncer = FakeWordPronouncer();

  FakeAudioEngine get engine => engines.single;

  FakeAudioEngine createEngine() {
    final engine = FakeAudioEngine();
    engines.add(engine);
    return engine;
  }
}

Future<Widget> _buildApp({required _Harness harness}) async {
  SharedPreferences.setMockInitialValues({
    PrefsKeys.onboardingCompleted: true,
    PrefsKeys.userLevel: 'b1',
    PrefsKeys.userInterests: <String>['mystery', 'adventure'],
  });
  final sharedPreferences = await SharedPreferences.getInstance();
  final repository = PrefsRepository(sharedPreferences);
  await repository.ensureSchemaVersion();

  return ProviderScope(
    overrides: [
      prefsRepositoryProvider.overrideWithValue(repository),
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
      audioEngineFactoryProvider.overrideWithValue(harness.createEngine),
      wordPronouncerProvider.overrideWithValue(harness.pronouncer),
    ],
    child: const StorylingoApp(),
  );
}

Finder _speckledCard() =>
    find.widgetWithText(CatalogueBookCard, 'The Speckled Band');

Finder _speckledCta(String label) =>
    find.descendant(of: _speckledCard(), matching: find.text(label));

Future<void> _openLibrary(WidgetTester tester) async {
  await tester.tap(find.text('Bibliothèque'));
  await tester.pumpAndSettle();
}

Future<void> _openSpeckledChapter(WidgetTester tester) async {
  final cta = _speckledCta('Lire le chapitre 1');
  await tester.scrollUntilVisible(
    cta,
    300,
    scrollable: find.byType(Scrollable).first,
  );
  await tester.ensureVisible(cta);
  await tester.pumpAndSettle();
  await tester.tap(cta);
  await tester.pumpAndSettle();
}

Future<void> _disposeTree(WidgetTester tester) async {
  await tester.pumpWidget(const SizedBox.shrink());
}

List<String> _boldWords(WidgetTester tester, String paragraphId) {
  final richText = tester.widget<RichText>(
    find.descendant(
      of: find.byKey(ValueKey('paragraph-$paragraphId')),
      matching: find.byType(RichText),
    ),
  );

  final words = <String>[];
  void visit(InlineSpan span) {
    if (span is! TextSpan) return;
    if (span.style?.fontWeight == FontWeight.w700 && span.text != null) {
      words.add(span.text!);
    }
    span.children?.forEach(visit);
  }

  visit(richText.text);
  return words;
}

TextSpan _wordSpan(WidgetTester tester, String paragraphId, String text) {
  final richText = tester.widget<RichText>(
    find.descendant(
      of: find.byKey(ValueKey('paragraph-$paragraphId')),
      matching: find.byType(RichText),
    ),
  );

  TextSpan? found;
  void visit(InlineSpan span) {
    if (span is! TextSpan) return;
    if (found == null && span.text == text) found = span;
    span.children?.forEach(visit);
  }

  visit(richText.text);
  expect(found, isNotNull, reason: 'No span "$text" in the paragraph.');
  return found!;
}

Future<void> _tapWord(
  WidgetTester tester,
  String paragraphId,
  String text,
) async {
  final recognizer = _wordSpan(tester, paragraphId, text).recognizer;
  expect(recognizer, isA<TapGestureRecognizer>());
  (recognizer! as TapGestureRecognizer).onTap!();
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('a Speckled Band chapter reads and plays its bundled audio', (
    tester,
  ) async {
    final harness = _Harness();
    await tester.pumpWidget(await _buildApp(harness: harness));
    await tester.pumpAndSettle();

    await _openLibrary(tester);
    expect(find.text('La Bande mouchetée'), findsOneWidget);
    await _openSpeckledChapter(tester);

    expect(find.text('Lecture'), findsOneWidget);
    expect(find.text('A Frightened Visitor'), findsOneWidget);
    expect(
      find.textContaining('On a cold morning in April', findRichText: true),
      findsOneWidget,
    );
    expect(find.text('Lire'), findsOneWidget);
    expect(find.text('Écouter'), findsOneWidget);
    expect(find.text('Lire + Écouter'), findsOneWidget);
    expect(harness.engines, isEmpty);

    await tester.tap(find.text('Lire + Écouter'));
    await tester.pumpAndSettle();

    expect(harness.engines, hasLength(1));
    expect(harness.engine.loadedAssets, [_audioAsset]);
    expect(_boldWords(tester, 'p-01'), ['On']);

    await tester.tap(find.byTooltip('Lecture audio'));
    await tester.pump();
    expect(harness.engine.playCalls, 1);

    harness.engine.emitPlaying(true);
    harness.engine.emitPosition(const Duration(milliseconds: 700));
    await tester.pumpAndSettle();

    expect(find.byTooltip('Pause audio'), findsOneWidget);
    expect(_boldWords(tester, 'p-01'), ['morning']);

    await _disposeTree(tester);
  });

  testWidgets('tapping an annotated word on the new pack opens the sheet', (
    tester,
  ) async {
    final harness = _Harness();
    await tester.pumpWidget(await _buildApp(harness: harness));
    await tester.pumpAndSettle();
    await _openLibrary(tester);
    await _openSpeckledChapter(tester);

    await _tapWord(tester, 'p-01', 'pale');

    expect(find.text('pale'), findsOneWidget);
    expect(find.text('/peɪl/'), findsOneWidget);
    expect(find.text('adjectif'), findsOneWidget);
    expect(find.text('pâle'), findsOneWidget);
    expect(
      find.text('white in the face, usually because of fear or illness'),
      findsOneWidget,
    );
    expect(find.text('Ajouter à ma liste de mots'), findsOneWidget);
  });

  testWidgets('finishing a Speckled Band chapter feeds the daily review', (
    tester,
  ) async {
    final harness = _Harness();
    await tester.pumpWidget(await _buildApp(harness: harness));
    await tester.pumpAndSettle();
    await _openLibrary(tester);
    await _openSpeckledChapter(tester);

    final scrollable = find.byType(Scrollable).first;
    await tester.scrollUntilVisible(
      find.text('Terminer le chapitre'),
      400,
      scrollable: scrollable,
    );
    await tester.ensureVisible(find.text('Terminer le chapitre'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Terminer le chapitre'));
    await tester.pumpAndSettle();

    expect(find.text('Chapitre terminé'), findsOneWidget);
    expect(find.text('A Frightened Visitor'), findsOneWidget);
    expect(find.text('12'), findsOneWidget);

    final recapScrollable = find.byType(Scrollable).first;
    await tester.scrollUntilVisible(
      find.text('Réviser ces mots'),
      200,
      scrollable: recapScrollable,
    );
    await tester.pumpAndSettle();

    expect(
      find.text('8 nouveaux mots ajoutés à votre révision.'),
      findsOneWidget,
    );
    expect(find.text('8 cartes prêtes à réviser.'), findsOneWidget);
    expect(find.text('Retour au parcours'), findsOneWidget);

    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getStringList(PrefsKeys.programSessions), isNotNull);
    expect(prefs.getStringList(PrefsKeys.srsCards), hasLength(8));

    await tester.ensureVisible(find.text('Réviser ces mots'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Réviser ces mots'));
    await tester.pumpAndSettle();

    expect(find.byType(ReviewScreen), findsOneWidget);
    expect(find.text('Carte 1 sur 8'), findsOneWidget);
  });
}
