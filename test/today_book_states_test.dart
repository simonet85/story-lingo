import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:storylingo/core/prefs/prefs_keys.dart';
import 'package:storylingo/core/prefs/prefs_repository.dart';
import 'package:storylingo/core/prefs/user_prefs_provider.dart';
import 'package:storylingo/features/content/data/content_repository.dart';
import 'package:storylingo/features/content/domain/book_manifest.dart';
import 'package:storylingo/features/content/domain/catalogue.dart';
import 'package:storylingo/features/library/application/start_book_provider.dart';
import 'package:storylingo/features/onboarding/domain/user_level.dart';
import 'package:storylingo/features/program/data/program_repository.dart';
import 'package:storylingo/features/program/presentation/program_provider.dart';
import 'package:storylingo/features/reading/data/reading_progress_repository.dart';
import 'package:storylingo/features/reading/presentation/reading_progress_provider.dart';
import 'package:storylingo/features/telemetry/data/telemetry_repository.dart';
import 'package:storylingo/features/telemetry/presentation/telemetry_provider.dart';
import 'package:storylingo/features/today/presentation/today_screen.dart';
import 'package:storylingo/features/vocabulary/data/saved_words_repository.dart';
import 'package:storylingo/features/vocabulary/data/srs_repository.dart';
import 'package:storylingo/features/vocabulary/presentation/saved_words_provider.dart';
import 'package:storylingo/features/vocabulary/presentation/srs_provider.dart';

BookManifest _manifest(String id, {required bool isFree}) => BookManifest(
  schemaVersion: 1,
  packVersion: '1.0.0',
  id: id,
  title: 'Le Livre $id',
  titleFr: 'Traduction $id',
  author: 'Storylingo',
  level: UserLevel.a2,
  descriptionFr: 'Description.',
  isFree: isFree,
  chapters: const [
    BookChapterSummary(
      id: 'chapter-01',
      number: 1,
      title: 'Chapitre',
      asset: 'chapters/chapter-01.json',
      estimatedMinutes: 1,
      newWordCount: 1,
    ),
  ],
);

CatalogueView _view({required bool isFree, CatalogueSource? source}) {
  final pilot = _manifest('sleepy-hollow-a2', isFree: true);
  return CatalogueView(
    pilot: pilot,
    books: [
      CatalogueBook.fromManifest(pilot),
      CatalogueBook.fromManifest(
        _manifest('remote-book', isFree: isFree),
        isEmbedded: false,
      ),
    ],
    source: source ?? CatalogueSource.network,
  );
}

Widget _app({
  required CatalogueView view,
  required SharedPreferences prefs,
  List<Override> overrides = const [],
}) {
  return ProviderScope(
    overrides: [
      prefsRepositoryProvider.overrideWithValue(PrefsRepository(prefs)),
      readingProgressRepositoryProvider.overrideWithValue(
        ReadingProgressRepository(prefs),
      ),
      savedWordsRepositoryProvider.overrideWithValue(
        SavedWordsRepository(prefs),
      ),
      srsRepositoryProvider.overrideWithValue(SrsRepository(prefs)),
      programRepositoryProvider.overrideWithValue(ProgramRepository(prefs)),
      telemetryRepositoryProvider.overrideWithValue(TelemetryRepository(prefs)),
      catalogueProvider.overrideWith((ref) async => view),
      nowProvider.overrideWithValue(() => DateTime(2026, 11, 29, 10)),
      ...overrides,
    ],
    child: const MaterialApp(home: TodayScreen()),
  );
}

Future<SharedPreferences> _prefs({String? activeBook}) async {
  SharedPreferences.setMockInitialValues({
    PrefsKeys.onboardingCompleted: true,
    PrefsKeys.analyticsConsent: false,
    PrefsKeys.userLevel: 'a2',
    PrefsKeys.userInterests: <String>[],
    ...(activeBook == null
        ? const <String, Object>{}
        : {PrefsKeys.programActiveBook: activeBook}),
  });
  return SharedPreferences.getInstance();
}

void main() {
  testWidgets('a paid active book invites the subscription', (tester) async {
    final prefs = await _prefs(activeBook: 'remote-book');
    await tester.pumpWidget(_app(view: _view(isFree: false), prefs: prefs));
    await tester.pumpAndSettle();

    expect(find.text('Le Livre remote-book'), findsOneWidget);
    expect(
      find.textContaining('Ce livre fait partie de l’abonnement'),
      findsOneWidget,
    );
    expect(find.text('Débloquer avec l’abonnement'), findsOneWidget);
    expect(find.text('Commencer la session'), findsNothing);
  });

  testWidgets('a free server book invites a download, not a session', (
    tester,
  ) async {
    final prefs = await _prefs(activeBook: 'remote-book');
    await tester.pumpWidget(_app(view: _view(isFree: true), prefs: prefs));
    await tester.pumpAndSettle();

    expect(
      find.text(
        'Téléchargez ce livre pour commencer votre parcours hors ligne.',
      ),
      findsOneWidget,
    );
    expect(find.text('Commencer la session'), findsNothing);
  });

  testWidgets('offline, an uninstalled book explains the missing connection', (
    tester,
  ) async {
    final prefs = await _prefs(activeBook: 'remote-book');
    await tester.pumpWidget(
      _app(
        view: _view(isFree: true, source: CatalogueSource.fallback),
        prefs: prefs,
      ),
    );
    await tester.pumpAndSettle();

    expect(
      find.textContaining('Hors ligne : ce livre n’est pas installé'),
      findsOneWidget,
    );
  });

  testWidgets('downloads are offered only when the active book is missing', (
    tester,
  ) async {
    final prefs = await _prefs();
    await tester.pumpWidget(_app(view: _view(isFree: true), prefs: prefs));
    await tester.pumpAndSettle();

    expect(find.text('Commencer la session'), findsOneWidget);
    expect(
      find.text(
        'Téléchargez ce livre pour commencer votre parcours hors ligne.',
      ),
      findsNothing,
    );
  });

  testWidgets('a pending active book keeps the loading state', (tester) async {
    final prefs = await _prefs();
    final pending = Completer<TodayBook?>();
    await tester.pumpWidget(
      _app(
        view: _view(isFree: true),
        prefs: prefs,
        overrides: [todayBookProvider.overrideWith((ref) => pending.future)],
      ),
    );
    await tester.pump();
    await tester.pump();

    expect(find.text('Préparation de votre session…'), findsOneWidget);
    expect(find.text('Impossible de charger votre session.'), findsNothing);
  });
}
