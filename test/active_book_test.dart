import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:storylingo/core/prefs/prefs_keys.dart';
import 'package:storylingo/core/prefs/prefs_repository.dart';
import 'package:storylingo/core/prefs/user_prefs_provider.dart';
import 'package:storylingo/features/content/data/content_repository.dart';
import 'package:storylingo/features/content/domain/book_manifest.dart';
import 'package:storylingo/features/content/domain/catalogue.dart';
import 'package:storylingo/features/library/application/active_book_provider.dart';
import 'package:storylingo/features/library/application/start_book_provider.dart';
import 'package:storylingo/features/onboarding/domain/user_level.dart';
import 'package:storylingo/features/program/data/program_repository.dart';
import 'package:storylingo/features/program/presentation/program_provider.dart';
import 'package:storylingo/features/vocabulary/presentation/srs_provider.dart';

BookManifest _manifest(String id, UserLevel level) => BookManifest(
  schemaVersion: 1,
  packVersion: '1.0.0',
  id: id,
  title: id,
  titleFr: id,
  author: 'Storylingo',
  level: level,
  descriptionFr: 'Description.',
  isFree: true,
  chapters: const [
    BookChapterSummary(
      id: 'chapter-01',
      number: 1,
      title: 'Chapitre',
      asset: 'chapters/chapter-01.json',
      estimatedMinutes: 1,
      newWordCount: 0,
    ),
  ],
);

CatalogueView _view() {
  final pilot = _manifest('pilot', UserLevel.a2);
  final picked = _manifest('picked', UserLevel.b2);
  return CatalogueView(
    pilot: pilot,
    books: [
      CatalogueBook.fromManifest(pilot),
      CatalogueBook.fromManifest(picked, isEmbedded: false),
    ],
    source: CatalogueSource.embedded,
  );
}

Future<ProviderContainer> _container({SharedPreferences? prefs}) async {
  final SharedPreferences shared;
  if (prefs == null) {
    SharedPreferences.setMockInitialValues({
      PrefsKeys.onboardingCompleted: true,
      PrefsKeys.userLevel: 'a2',
      PrefsKeys.userInterests: <String>[],
    });
    shared = await SharedPreferences.getInstance();
  } else {
    shared = prefs;
  }
  final container = ProviderContainer(
    overrides: [
      prefsRepositoryProvider.overrideWithValue(PrefsRepository(shared)),
      programRepositoryProvider.overrideWithValue(ProgramRepository(shared)),
      nowProvider.overrideWithValue(() => DateTime(2026, 11, 21, 12)),
      catalogueProvider.overrideWith((ref) async => _view()),
    ],
  );
  await container.read(catalogueProvider.future);
  return container;
}

void main() {
  test('the active book is persisted and survives a restart', () async {
    final first = await _container();
    addTearDown(first.dispose);
    expect(first.read(activeBookIdProvider), isNull);
    expect(first.read(startBookProvider)?.id, 'pilot');

    await first.read(activeBookIdProvider.notifier).select('picked');
    expect(first.read(startBookProvider)?.id, 'picked');
    expect(first.read(prefsRepositoryProvider).loadActiveBookId(), 'picked');

    final second = await _container(
      prefs: first.read(prefsRepositoryProvider).preferences,
    );
    addTearDown(second.dispose);
    expect(second.read(activeBookIdProvider), 'picked');
    expect(second.read(startBookProvider)?.id, 'picked');
  });

  test('an active book missing from the catalogue falls back', () async {
    final container = await _container();
    addTearDown(container.dispose);

    await container.read(activeBookIdProvider.notifier).select('ghost');

    expect(container.read(activeBookIdProvider), 'ghost');
    expect(container.read(startBookProvider)?.id, 'pilot');
  });

  test('switching A → B → A preserves each program day', () async {
    final container = await _container();
    addTearDown(container.dispose);

    final activeBook = container.read(activeBookIdProvider.notifier);
    final program = container.read(programProvider.notifier);

    await activeBook.select('pilot');
    await program.recordSession(
      at: DateTime(2026, 11, 20, 10),
      elapsedSeconds: 600,
      bookId: 'pilot',
    );

    await activeBook.select('picked');
    await program.recordSession(
      at: DateTime(2026, 11, 21, 10),
      elapsedSeconds: 600,
      bookId: 'picked',
    );

    final progressB = container.read(programProgressProvider);
    expect(progressB.daysCompleted, 1);
    expect(progressB.currentDay, 1);
    expect(progressB.doneToday, isTrue);

    await activeBook.select('pilot');
    final progressA = container.read(programProgressProvider);
    expect(progressA.daysCompleted, 1);
    expect(progressA.currentDay, 2);
    expect(progressA.doneToday, isFalse);
  });
}
