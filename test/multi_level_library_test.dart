import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:storylingo/core/config/api_config.dart';
import 'package:storylingo/core/prefs/prefs_keys.dart';
import 'package:storylingo/core/prefs/prefs_repository.dart';
import 'package:storylingo/core/prefs/user_prefs_provider.dart';
import 'package:storylingo/features/content/data/content_repository.dart';
import 'package:storylingo/features/content/domain/book_manifest.dart';
import 'package:storylingo/features/content/domain/catalogue.dart';
import 'package:storylingo/features/downloads/application/download_providers.dart';
import 'package:storylingo/features/downloads/data/download_platform.dart';
import 'package:storylingo/features/downloads/presentation/book_download_control.dart';
import 'package:storylingo/features/library/presentation/catalogue_book_card.dart';
import 'package:storylingo/features/library/presentation/library_screen.dart';
import 'package:storylingo/features/onboarding/domain/user_level.dart';
import 'package:storylingo/features/reading/data/reading_progress_repository.dart';
import 'package:storylingo/features/reading/presentation/reading_progress_provider.dart';
import 'package:storylingo/features/vocabulary/data/saved_words_repository.dart';
import 'package:storylingo/features/vocabulary/presentation/saved_words_provider.dart';

import 'support/in_memory_pack_store.dart';

const _baseUrl = 'http://content.test';

BookManifest _manifest(String id, UserLevel level, {bool isFree = true}) =>
    BookManifest(
      schemaVersion: 1,
      packVersion: '1.0.0',
      id: id,
      title: 'Livre $id',
      titleFr: 'Traduction $id',
      author: 'Storylingo',
      level: level,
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

CatalogueBook _book(
  String id,
  UserLevel level, {
  bool isFree = true,
  bool isEmbedded = false,
}) => CatalogueBook.fromManifest(
  _manifest(id, level, isFree: isFree),
  isEmbedded: isEmbedded,
);

Finder _card(String id) => find.widgetWithText(CatalogueBookCard, 'Livre $id');

Widget _app({
  required CatalogueView view,
  required SharedPreferences prefs,
  DownloadPlatform platform = DownloadPlatform.other,
}) {
  final router = GoRouter(
    routes: [
      GoRoute(path: '/', builder: (context, state) => const LibraryScreen()),
      GoRoute(
        path: '/read/:bookId',
        builder: (context, state) => const Scaffold(body: Text('Lecteur')),
      ),
      GoRoute(
        path: '/read/:bookId/:chapterId',
        builder: (context, state) => const Scaffold(body: Text('Lecteur')),
      ),
    ],
  );
  addTearDown(router.dispose);
  return ProviderScope(
    overrides: [
      prefsRepositoryProvider.overrideWithValue(PrefsRepository(prefs)),
      readingProgressRepositoryProvider.overrideWithValue(
        ReadingProgressRepository(prefs),
      ),
      savedWordsRepositoryProvider.overrideWithValue(
        SavedWordsRepository(prefs),
      ),
      catalogueProvider.overrideWith((ref) async => view),
      downloadPlatformProvider.overrideWithValue(platform),
      apiBaseUrlProvider.overrideWithValue(_baseUrl),
      packStoreProvider.overrideWithValue(InMemoryPackStore()),
    ],
    child: MaterialApp.router(routerConfig: router),
  );
}

CatalogueView _sixBooks() {
  final books = [
    _book('a2-starter', UserLevel.a2, isEmbedded: true),
    _book('a2-paid', UserLevel.a2, isFree: false),
    _book('b1-starter', UserLevel.b1, isEmbedded: true),
    _book('b1-paid', UserLevel.b1, isFree: false),
    _book('b2-starter', UserLevel.b2, isEmbedded: true),
    _book('b2-paid', UserLevel.b2, isFree: false),
  ];
  return CatalogueView(
    pilot: _manifest('a2-starter', UserLevel.a2),
    books: books,
    source: CatalogueSource.embedded,
  );
}

Future<SharedPreferences> _prefs() async {
  SharedPreferences.setMockInitialValues({
    PrefsKeys.onboardingCompleted: true,
    PrefsKeys.userLevel: 'a2',
    PrefsKeys.userInterests: <String>[],
  });
  return SharedPreferences.getInstance();
}

void main() {
  testWidgets('the library shows six books, two per level', (tester) async {
    final prefs = await _prefs();
    await tester.pumpWidget(_app(view: _sixBooks(), prefs: prefs));
    await tester.pumpAndSettle();

    expect(find.byType(CatalogueBookCard), findsNWidgets(6));
    expect(
      find.descendant(of: _card('a2-starter'), matching: find.text('Inclus')),
      findsOneWidget,
    );
    expect(
      find.descendant(of: _card('a2-paid'), matching: find.text('Abonnement')),
      findsOneWidget,
    );

    await tester.tap(find.byKey(const ValueKey('level-filter-B1')));
    await tester.pumpAndSettle();

    expect(find.byType(CatalogueBookCard), findsNWidgets(2));
    expect(find.text('Livre b1-starter'), findsOneWidget);
    expect(find.text('Livre b1-paid'), findsOneWidget);
    expect(find.text('Livre a2-starter'), findsNothing);

    await tester.tap(find.byKey(const ValueKey('level-filter-all')));
    await tester.pumpAndSettle();
    expect(find.byType(CatalogueBookCard), findsNWidgets(6));
  });

  testWidgets('starters never show a download control, paid books do', (
    tester,
  ) async {
    final prefs = await _prefs();
    final view = CatalogueView(
      pilot: _manifest('a2-starter', UserLevel.a2),
      books: [
        _book('a2-starter', UserLevel.a2, isEmbedded: true),
        _book('a2-remote', UserLevel.a2),
        _book('a2-paid', UserLevel.a2, isFree: false),
      ],
      source: CatalogueSource.embedded,
    );
    await tester.pumpWidget(
      _app(view: view, prefs: prefs, platform: DownloadPlatform.mobile),
    );
    await tester.pumpAndSettle();

    expect(
      find.descendant(
        of: _card('a2-starter'),
        matching: find.byType(BookDownloadControl),
      ),
      findsNothing,
    );
    expect(
      find.descendant(
        of: _card('a2-remote'),
        matching: find.byType(BookDownloadControl),
      ),
      findsOneWidget,
    );
    expect(
      find.descendant(
        of: _card('a2-remote'),
        matching: find.text('Télécharger'),
      ),
      findsOneWidget,
    );
    expect(
      find.descendant(
        of: _card('a2-paid'),
        matching: find.byType(BookDownloadControl),
      ),
      findsNothing,
    );
  });

  testWidgets('the recommended book carries the for-you chip', (tester) async {
    final prefs = await _prefs();
    await tester.pumpWidget(_app(view: _sixBooks(), prefs: prefs));
    await tester.pumpAndSettle();

    expect(find.text('Pour toi'), findsOneWidget);
    expect(
      find.descendant(of: _card('a2-starter'), matching: find.text('Pour toi')),
      findsOneWidget,
    );
  });

  testWidgets('opening a card selects it as the active book', (tester) async {
    final prefs = await _prefs();
    await tester.pumpWidget(_app(view: _sixBooks(), prefs: prefs));
    await tester.pumpAndSettle();

    final cta = find.descendant(
      of: _card('b1-starter'),
      matching: find.textContaining('Lire'),
    );
    await tester.ensureVisible(cta);
    await tester.pumpAndSettle();
    await tester.tap(cta);

    expect(PrefsRepository(prefs).loadActiveBookId(), 'b1-starter');
  });
}
