import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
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
import 'package:storylingo/features/downloads/data/pack_downloader.dart';
import 'package:storylingo/features/downloads/data/pack_store.dart';
import 'package:storylingo/features/downloads/domain/download_descriptor.dart';
import 'package:storylingo/features/downloads/domain/download_exception.dart';
import 'package:storylingo/features/downloads/domain/installed_pack.dart';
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

import 'support/content_fixtures.dart';
import 'support/in_memory_pack_store.dart';
import 'support/pack_fixtures.dart';

class _SeededDownloader extends PackDownloader {
  _SeededDownloader({required super.store})
    : super(baseUrl: 'http://content.test');

  final fixture = PackFixture(bookId: 'remote-book');

  @override
  Future<InstalledPack> download({
    required String bookId,
    DownloadProgress? onProgress,
    DownloadCancelToken? cancelToken,
  }) async {
    cancelToken?.throwIfCancelled();
    await store.writeBytes(
      PackPaths.relative(bookId, 'manifest.json'),
      fixture.manifestBytes,
    );
    await store.writeBytes(
      PackPaths.relative(bookId, 'chapters/chapter-01.json'),
      fixture.chapterBytes,
    );
    await store.writeBytes(
      PackPaths.relative(bookId, 'audio/chapter-01.mp3'),
      fixture.audioBytes,
    );
    final descriptor = DownloadDescriptor.fromJson(fixture.descriptorJson());
    final installed = InstalledPack(
      bookId: bookId,
      title: 'The Remote Book',
      packVersion: fixture.packVersion,
      downloadedAt: DateTime.utc(2026, 11, 29),
      totalBytes: descriptor.totalBytes,
      fileCount: descriptor.files.length,
      baseUrl: 'http://content.test',
    );
    await store.writeStringAtomic(
      PackPaths.descriptor(bookId),
      jsonEncode({
        'schemaVersion': 1,
        'installed': installed.toJson(),
        'descriptor': descriptor.toJson(),
      }),
    );
    return installed;
  }
}

BookManifest _pilot() => BookManifest.fromJson(validManifestJson());

CatalogueView _view() {
  final pilot = _pilot();
  final remote = CatalogueBook(
    id: 'remote-book',
    title: 'The Remote Book',
    titleFr: 'Le Livre distant',
    author: 'Ada Marchand',
    level: UserLevel.a2,
    descriptionFr: 'Description.',
    packVersion: '1.0.0',
    chapterCount: 1,
    totalMinutes: 5,
    newWordCount: 1,
    isFree: true,
    manifestUrl: '/v1/books/remote-book',
  );
  return CatalogueView(
    pilot: pilot,
    books: [CatalogueBook.fromManifest(pilot), remote],
    source: CatalogueSource.network,
    embedded: [pilot],
  );
}

Future<Widget> _app({required SharedPreferences prefs}) async {
  final repository = PrefsRepository(prefs);
  final store = InMemoryPackStore();
  return ProviderScope(
    overrides: [
      prefsRepositoryProvider.overrideWithValue(repository),
      readingProgressRepositoryProvider.overrideWithValue(
        ReadingProgressRepository(prefs),
      ),
      savedWordsRepositoryProvider.overrideWithValue(
        SavedWordsRepository(prefs),
      ),
      srsRepositoryProvider.overrideWithValue(SrsRepository(prefs)),
      programRepositoryProvider.overrideWithValue(ProgramRepository(prefs)),
      telemetryRepositoryProvider.overrideWithValue(TelemetryRepository(prefs)),
      catalogueProvider.overrideWith((ref) async => _view()),
      embeddedManifestsProvider.overrideWith((ref) async => [_pilot()]),
      downloadPlatformProvider.overrideWithValue(DownloadPlatform.mobile),
      packStoreProvider.overrideWithValue(store),
      apiBaseUrlProvider.overrideWithValue('http://content.test'),
      packDownloaderProvider.overrideWithValue(_SeededDownloader(store: store)),
      nowProvider.overrideWithValue(() => DateTime(2026, 11, 29, 10)),
    ],
    child: const MaterialApp(home: TodayScreen()),
  );
}

Future<SharedPreferences> _prefs() async {
  SharedPreferences.setMockInitialValues({
    PrefsKeys.onboardingCompleted: true,
    PrefsKeys.analyticsConsent: false,
    PrefsKeys.userLevel: 'a2',
    PrefsKeys.userInterests: <String>[],
    PrefsKeys.programActiveBook: 'remote-book',
  });
  return SharedPreferences.getInstance();
}

void main() {
  testWidgets('Today downloads the active book and then starts the session', (
    tester,
  ) async {
    final prefs = await _prefs();
    await tester.pumpWidget(await _app(prefs: prefs));
    await tester.pumpAndSettle();

    expect(find.text('Télécharger (≈ 2,5 Mo)'), findsOneWidget);
    expect(find.text('Commencer la session'), findsNothing);

    await tester.tap(find.text('Télécharger (≈ 2,5 Mo)'));
    await tester.pumpAndSettle();

    expect(find.text('Télécharger (≈ 2,5 Mo)'), findsNothing);
    expect(find.text('Commencer la session'), findsOneWidget);
  });
}
