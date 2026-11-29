import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:storylingo/core/prefs/prefs_keys.dart';
import 'package:storylingo/core/prefs/prefs_repository.dart';
import 'package:storylingo/core/prefs/user_prefs_provider.dart';
import 'package:storylingo/features/content/data/catalogue_repository.dart';
import 'package:storylingo/features/content/data/content_repository.dart';
import 'package:storylingo/features/content/domain/catalogue.dart';
import 'package:storylingo/features/downloads/application/download_providers.dart';
import 'package:storylingo/features/downloads/data/download_platform.dart';
import 'package:storylingo/features/library/application/start_book_provider.dart';

import 'support/in_memory_pack_store.dart';
import 'support/pack_fixtures.dart';
import 'support/pack_seed.dart';

const String _pilotAsset = ContentRepository.pilotManifestAsset;
const String _secondAsset = 'assets/content/speckled-band-b1/manifest.json';

class _FakeBundle extends CachingAssetBundle {
  _FakeBundle(this.assets);

  final Map<String, String> assets;

  @override
  Future<ByteData> load(String key) async {
    final content = assets[key];
    if (content == null) {
      throw FlutterError('Missing asset: $key');
    }
    return ByteData.sublistView(Uint8List.fromList(utf8.encode(content)));
  }
}

Map<String, dynamic> _manifestJson(
  String id, {
  String level = 'a2',
  String packVersion = '1.0.0',
  List<String>? genres,
}) {
  return {
    'schemaVersion': 1,
    'packVersion': packVersion,
    'id': id,
    'title': id,
    'titleFr': id,
    'author': 'Auteur',
    'level': level,
    'descriptionFr': 'Description.',
    'genres': ?genres,
    'chapters': <Map<String, dynamic>>[
      {
        'id': 'chapter-01',
        'number': 1,
        'title': 'Chapitre',
        'url': '/v1/books/$id/chapters/chapter-01',
        'estimatedMinutes': 5,
        'newWordCount': 0,
      },
    ],
  };
}

ContentRepository _content() {
  return ContentRepository(
    embeddedPacks: const [_pilotAsset, _secondAsset],
    bundle: _FakeBundle({
      _pilotAsset: jsonEncode(
        _manifestJson('sleepy-hollow', genres: ['mystery', 'gothic']),
      ),
      _secondAsset: jsonEncode(
        _manifestJson('speckled-band', level: 'b1', genres: ['mystery']),
      ),
    }),
  );
}

Future<ProviderContainer> _container({
  String level = 'a2',
  List<String> interests = const ['mystery'],
  http.Client? catalogueClient,
  InMemoryPackStore? store,
}) async {
  SharedPreferences.setMockInitialValues({
    PrefsKeys.onboardingCompleted: true,
    PrefsKeys.userLevel: level,
    PrefsKeys.userInterests: interests,
  });
  final preferences = await SharedPreferences.getInstance();
  final repository = PrefsRepository(preferences);
  await repository.ensureSchemaVersion();
  final catalogue = catalogueClient == null
      ? null
      : CatalogueRepository(
          baseUrl: 'http://content.test',
          preferences: preferences,
          client: catalogueClient,
        );
  if (catalogue != null) addTearDown(catalogue.dispose);
  final container = ProviderContainer(
    overrides: [
      prefsRepositoryProvider.overrideWithValue(repository),
      downloadPlatformProvider.overrideWithValue(DownloadPlatform.mobile),
      packStoreProvider.overrideWithValue(store ?? InMemoryPackStore()),
      catalogueRepositoryProvider.overrideWithValue(catalogue),
      contentRepositoryProvider.overrideWithValue(_content()),
    ],
  );
  addTearDown(container.dispose);
  return container;
}

Map<String, dynamic> _catalogueEntry(
  String id, {
  String level = 'b1',
  List<String>? genres,
}) {
  return {
    'id': id,
    'title': id,
    'titleFr': id,
    'author': 'Auteur',
    'level': level,
    'descriptionFr': 'Description.',
    'genres': ?genres,
    'packVersion': '3.0.0',
    'chapterCount': 1,
    'totalMinutes': 5,
    'newWordCount': 0,
    'isFree': true,
    'manifestUrl': '/v1/books/$id',
  };
}

void main() {
  test(
    'every bundled book appears once, the first pack being the pilot',
    () async {
      final container = await _container();

      final view = await container.read(catalogueProvider.future);

      expect(view.pilot.id, 'sleepy-hollow');
      expect(view.embedded.map((manifest) => manifest.id), [
        'sleepy-hollow',
        'speckled-band',
      ]);
      expect(view.books.map((book) => book.id), [
        'sleepy-hollow',
        'speckled-band',
      ]);
      expect(view.books.every((book) => book.isEmbedded), isTrue);
      expect(view.source, CatalogueSource.embedded);
    },
  );

  test('a non-pilot embedded book resolves without a server', () async {
    final container = await _container();

    final manifest = await container.read(
      bookManifestProvider('speckled-band').future,
    );

    expect(manifest.id, 'speckled-band');
    expect(manifest.level.shortLabel, 'B1');
  });

  test('a B1 reader starts on the B1 embedded book', () async {
    final container = await _container(level: 'b1');

    await container.read(catalogueProvider.future);
    final today = await container.read(todayManifestProvider.future);

    expect(container.read(startBookProvider)?.id, 'speckled-band');
    expect(today?.id, 'speckled-band');
  });

  test('an A2 reader stays on the pilot', () async {
    final container = await _container();

    await container.read(catalogueProvider.future);
    final today = await container.read(todayManifestProvider.future);

    expect(today?.id, 'sleepy-hollow');
  });

  test('a B2 reader gets the closest lower embedded book', () async {
    final container = await _container(level: 'b2');

    await container.read(catalogueProvider.future);
    final today = await container.read(todayManifestProvider.future);

    expect(container.read(startBookProvider)?.id, 'speckled-band');
    expect(today?.id, 'speckled-band');
  });

  test(
    'a downloaded pack replaces the bundled card of the same book',
    () async {
      final store = InMemoryPackStore();
      await seedPack(
        store,
        PackFixture(bookId: 'speckled-band', packVersion: '1.2.0'),
      );
      final container = await _container(store: store);

      final view = await container.read(catalogueProvider.future);

      final entry = view.books.singleWhere(
        (book) => book.id == 'speckled-band',
      );
      expect(entry.isEmbedded, isTrue);
      expect(entry.packVersion, '1.2.0');
    },
  );

  test(
    'a network entry for an embedded book does not duplicate its card',
    () async {
      final client = MockClient((request) async {
        if (request.url.path == '/v1/catalogue') {
          return http.Response.bytes(
            utf8.encode(
              jsonEncode({
                'updatedAt': '2026-11-22T10:00:00Z',
                'books': [
                  _catalogueEntry('speckled-band'),
                  _catalogueEntry('night-train'),
                ],
              }),
            ),
            200,
          );
        }
        return http.Response('not found', 404);
      });
      final container = await _container(level: 'b1', catalogueClient: client);

      final view = await container.read(catalogueProvider.future);

      expect(
        view.books.where((book) => book.id == 'speckled-band'),
        hasLength(1),
      );
      expect(
        view.books.singleWhere((book) => book.id == 'speckled-band').isEmbedded,
        isTrue,
      );
      expect(view.books.map((book) => book.id), contains('night-train'));
    },
  );

  test('network genres drive the active-book recommendation', () async {
    final client = MockClient((request) async {
      if (request.url.path == '/v1/catalogue') {
        return http.Response.bytes(
          utf8.encode(
            jsonEncode({
              'updatedAt': '2026-11-22T10:00:00Z',
              'books': [
                _catalogueEntry('plain', level: 'b2', genres: ['gothic']),
                _catalogueEntry('wanted', level: 'b2', genres: ['mystery']),
              ],
            }),
          ),
          200,
        );
      }
      return http.Response('not found', 404);
    });
    final container = await _container(
      level: 'b2',
      interests: ['mystery'],
      catalogueClient: client,
    );

    await container.read(catalogueProvider.future);

    expect(container.read(startBookProvider)?.id, 'wanted');
  });
}
