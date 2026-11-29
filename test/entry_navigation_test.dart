import 'dart:async';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:storylingo/app.dart';
import 'package:storylingo/core/prefs/prefs_keys.dart';
import 'package:storylingo/core/prefs/prefs_repository.dart';
import 'package:storylingo/core/prefs/user_prefs_provider.dart';
import 'package:storylingo/core/router/route_titles.dart';
import 'package:storylingo/features/account/presentation/auth_provider.dart';
import 'package:storylingo/features/billing/application/billing_providers.dart';
import 'package:storylingo/features/billing/data/demo_billing_gateway.dart';
import 'package:storylingo/features/billing/presentation/paywall_screen.dart';
import 'package:storylingo/features/content/data/content_repository.dart';
import 'package:storylingo/features/content/domain/book_manifest.dart';
import 'package:storylingo/features/content/domain/catalogue.dart';
import 'package:storylingo/features/onboarding/data/level_test_repository.dart';
import 'package:storylingo/features/onboarding/domain/user_level.dart';
import 'package:storylingo/features/program/data/program_repository.dart';
import 'package:storylingo/features/program/presentation/program_provider.dart';
import 'package:storylingo/features/reading/data/reading_progress_repository.dart';
import 'package:storylingo/features/reading/presentation/reading_progress_provider.dart';
import 'package:storylingo/features/reminders/data/notification_gateway.dart';
import 'package:storylingo/features/reminders/presentation/reminder_providers.dart';
import 'package:storylingo/features/telemetry/data/telemetry_repository.dart';
import 'package:storylingo/features/telemetry/domain/telemetry_event.dart';
import 'package:storylingo/features/telemetry/presentation/telemetry_provider.dart';
import 'package:storylingo/features/today/presentation/today_screen.dart';
import 'package:storylingo/features/vocabulary/data/saved_words_repository.dart';
import 'package:storylingo/features/vocabulary/data/srs_repository.dart';
import 'package:storylingo/features/vocabulary/presentation/saved_words_provider.dart';
import 'package:storylingo/features/vocabulary/presentation/srs_provider.dart';

import 'support/in_memory_token_store.dart';

final _now = DateTime.utc(2026, 11, 28, 10);

class _FileAssetBundle extends CachingAssetBundle {
  @override
  Future<ByteData> load(String key) async =>
      ByteData.sublistView(File(key).readAsBytesSync());

  @override
  Future<String> loadString(String key, {bool cache = true}) async =>
      File(key).readAsStringSync();
}

class _FakeNotificationGateway implements NotificationGateway {
  final StreamController<void> _taps = StreamController<void>.broadcast();

  @override
  Stream<void> get taps => _taps.stream;

  @override
  Future<bool> requestPermission() async => true;

  @override
  Future<void> scheduleDaily({
    required String title,
    required String body,
    required DateTime at,
  }) async {}

  @override
  Future<void> cancel() async {}

  @override
  Future<void> showNow({required String title, required String body}) async {}

  @override
  Future<bool> consumeLaunchTap() async => false;

  @override
  Future<void> dispose() async {
    if (!_taps.isClosed) await _taps.close();
  }

  void tap() => _taps.add(null);
}

BookManifest _manifest(String id, {required bool isFree}) => BookManifest(
  schemaVersion: 1,
  packVersion: '1.0.0',
  id: id,
  title: id,
  titleFr: id,
  author: 'Storylingo',
  level: UserLevel.a2,
  descriptionFr: 'Description.',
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
  isFree: isFree,
);

CatalogueView _catalogue() {
  final pilot = _manifest('sleepy-hollow-a2', isFree: true);
  return CatalogueView(
    pilot: pilot,
    books: [
      CatalogueBook.fromManifest(
        _manifest('paid-book', isFree: false),
        isEmbedded: false,
      ),
      CatalogueBook.fromManifest(pilot),
    ],
    source: CatalogueSource.network,
  );
}

typedef _Harness = ({
  Widget app,
  SharedPreferences preferences,
  _FakeNotificationGateway gateway,
});

Future<_Harness> _buildApp({bool onboardingCompleted = true}) async {
  SharedPreferences.setMockInitialValues({
    PrefsKeys.onboardingCompleted: onboardingCompleted,
    PrefsKeys.analyticsConsent: false,
    PrefsKeys.userLevel: 'a2',
    PrefsKeys.userInterests: <String>['mystery'],
  });
  final shared = await SharedPreferences.getInstance();
  final repository = PrefsRepository(shared);
  await repository.ensureSchemaVersion();
  final gateway = _FakeNotificationGateway();
  final bundle = _FileAssetBundle();

  final app = ProviderScope(
    overrides: [
      prefsRepositoryProvider.overrideWithValue(repository),
      levelTestRepositoryProvider.overrideWithValue(
        LevelTestRepository(bundle: bundle),
      ),
      contentRepositoryProvider.overrideWithValue(
        ContentRepository(bundle: bundle),
      ),
      catalogueProvider.overrideWith((ref) async => _catalogue()),
      readingProgressRepositoryProvider.overrideWithValue(
        ReadingProgressRepository(shared),
      ),
      savedWordsRepositoryProvider.overrideWithValue(
        SavedWordsRepository(shared),
      ),
      srsRepositoryProvider.overrideWithValue(SrsRepository(shared)),
      programRepositoryProvider.overrideWithValue(ProgramRepository(shared)),
      telemetryRepositoryProvider.overrideWithValue(
        TelemetryRepository(shared),
      ),
      notificationGatewayProvider.overrideWithValue(gateway),
      billingGatewayProvider.overrideWithValue(
        DemoBillingGateway(
          preferences: shared,
          now: () => _now,
          latency: Duration.zero,
        ),
      ),
      billingNowProvider.overrideWithValue(() => _now),
      tokenStoreProvider.overrideWithValue(InMemoryTokenStore()),
      nowProvider.overrideWithValue(() => _now),
    ],
    child: const StorylingoApp(),
  );
  return (app: app, preferences: shared, gateway: gateway);
}

void _setViewport(WidgetTester tester, Size size) {
  tester.view.physicalSize = size * 3;
  tester.view.devicePixelRatio = 3;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
}

List<TelemetryEvent> _events(SharedPreferences preferences) =>
    TelemetryRepository(preferences).load();

Future<void> _openLibrary(WidgetTester tester) async {
  await tester.tap(find.text('Bibliothèque'));
  await tester.pumpAndSettle();
}

Future<void> _scrollTo(WidgetTester tester, Finder finder) async {
  await tester.scrollUntilVisible(
    finder,
    250,
    scrollable: find.byType(Scrollable).first,
  );
  await tester.ensureVisible(finder);
  await tester.pumpAndSettle();
}

void main() {
  test('paywall sources follow the telemetry contract', () {
    expect(PaywallSource.fromQuery(null), PaywallSource.settings);
    expect(PaywallSource.fromQuery('inconnu'), PaywallSource.settings);
    expect(PaywallSource.fromQuery('library'), PaywallSource.library);
    expect(PaywallSource.fromQuery('settings'), PaywallSource.settings);
    expect(PaywallSource.fromQuery('locked_book'), PaywallSource.lockedBook);
    expect(PaywallSource.fromQuery('reader_gate'), PaywallSource.readerGate);

    expect(PaywallSource.settings.telemetryValue, 'settings');
    expect(PaywallSource.library.telemetryValue, 'library');
    expect(PaywallSource.lockedBook.telemetryValue, 'locked_book');
    expect(PaywallSource.readerGate.telemetryValue, 'locked_book');
  });

  test('the title table covers every app screen', () {
    expect(RouteTitles.forLocation('/today'), 'Aujourd’hui');
    expect(RouteTitles.forLocation('/library'), 'Bibliothèque');
    expect(RouteTitles.forLocation('/progress'), 'Progrès');
    expect(RouteTitles.forLocation('/settings'), 'Réglages');
    expect(RouteTitles.forLocation('/account'), 'Compte');
    expect(RouteTitles.forLocation('/words'), 'Ma liste de mots');
    expect(RouteTitles.forLocation('/review'), 'Révision');
    expect(RouteTitles.forLocation('/paywall'), 'Abonnement');
    expect(
      RouteTitles.forLocation('/paywall/mobile-money'),
      'Paiement mobile money',
    );
    expect(RouteTitles.forLocation('/read'), 'Lecture');
    expect(RouteTitles.forLocation('/inconnu'), isNull);
  });

  testWidgets('a pushed screen shows the shared title and a back button', (
    tester,
  ) async {
    _setViewport(tester, const Size(360, 800));
    final harness = await _buildApp();
    await tester.pumpWidget(harness.app);
    await tester.pumpAndSettle();

    expect(find.byTooltip('Ma liste de mots'), findsOneWidget);
    expect(find.byType(BackButton), findsNothing);

    await tester.tap(find.byTooltip('Ma liste de mots'));
    await tester.pumpAndSettle();

    expect(find.byType(BackButton), findsOneWidget);
    expect(
      find.descendant(
        of: find.byType(AppBar),
        matching: find.text('Ma liste de mots'),
      ),
      findsOneWidget,
    );

    await tester.tap(find.byType(BackButton));
    await tester.pumpAndSettle();

    expect(find.byType(TodayScreen), findsOneWidget);
    expect(find.byType(BackButton), findsNothing);
  });

  testWidgets(
    'a purchase from a library card returns to the library unlocked',
    (tester) async {
      _setViewport(tester, const Size(360, 800));
      final harness = await _buildApp();
      await tester.pumpWidget(harness.app);
      await tester.pumpAndSettle();

      await _openLibrary(tester);
      final unlock = find.text('Débloquer avec l’abonnement');
      await _scrollTo(tester, unlock);
      await tester.tap(unlock);
      await tester.pumpAndSettle();

      expect(find.text('Toute la bibliothèque, sans limite'), findsOneWidget);
      expect(find.byType(BackButton), findsOneWidget);
      final viewed = _events(harness.preferences)
          .singleWhere((event) => event.name == 'paywall_viewed');
      expect(viewed.properties['source'], 'library');
      expect(viewed.properties['entitlementActive'], isFalse);

      await _scrollTo(tester, find.text('Choisir cet abonnement'));
      await tester.tap(find.text('Choisir cet abonnement'));
      await tester.pumpAndSettle();

      expect(find.text('Choisissez une histoire'), findsOneWidget);
      expect(find.text('Débloquer avec l’abonnement'), findsNothing);
      expect(find.text('Lire ce livre'), findsOneWidget);
    },
  );

  testWidgets('the locked reader gate returns to the lock screen', (
    tester,
  ) async {
    _setViewport(tester, const Size(360, 800));
    final harness = await _buildApp();
    await tester.pumpWidget(harness.app);
    await tester.pumpAndSettle();

    GoRouter.of(tester.element(find.byType(TodayScreen)))
        .push('/read/paid-book');
    await tester.pumpAndSettle();

    expect(find.text('Ce livre fait partie de l’abonnement'), findsOneWidget);

    await tester.tap(find.text('Voir les offres'));
    await tester.pumpAndSettle();

    expect(find.text('Toute la bibliothèque, sans limite'), findsOneWidget);
    final viewed = _events(harness.preferences)
        .singleWhere((event) => event.name == 'paywall_viewed');
    expect(viewed.properties['source'], 'locked_book');

    await tester.tap(find.byType(BackButton));
    await tester.pumpAndSettle();

    expect(find.text('Ce livre fait partie de l’abonnement'), findsOneWidget);
  });

  testWidgets(
    'the subscription entry opens the paywall with a settings source',
    (tester) async {
      _setViewport(tester, const Size(360, 800));
      final harness = await _buildApp();
      await tester.pumpWidget(harness.app);
      await tester.pumpAndSettle();

      await tester.tap(find.byTooltip('Réglages'));
      await tester.pumpAndSettle();

      await _scrollTo(tester, find.text('Découvrir l’abonnement'));
      await tester.tap(find.text('Découvrir l’abonnement'));
      await tester.pumpAndSettle();

      final viewed = _events(harness.preferences)
          .singleWhere((event) => event.name == 'paywall_viewed');
      expect(viewed.properties['source'], 'settings');
      expect(viewed.properties['entitlementActive'], isFalse);

      await _scrollTo(tester, find.text('Plus tard'));
      await tester.tap(find.text('Plus tard'));
      await tester.pumpAndSettle();

      expect(
        find.descendant(
          of: find.byType(AppBar),
          matching: find.text('Réglages'),
        ),
        findsOneWidget,
      );
    },
  );

  testWidgets('the paywall announces the three offered books', (tester) async {
    _setViewport(tester, const Size(360, 800));
    final harness = await _buildApp();
    await tester.pumpWidget(harness.app);
    await tester.pumpAndSettle();

    await tester.tap(find.byTooltip('Réglages'));
    await tester.pumpAndSettle();
    await _scrollTo(tester, find.text('Découvrir l’abonnement'));
    await tester.tap(find.text('Découvrir l’abonnement'));
    await tester.pumpAndSettle();

    expect(
      find.textContaining('3 livres offerts, un par niveau'),
      findsWidgets,
    );
    await _scrollTo(tester, find.textContaining('débloque les 3 autres').first);
    expect(find.textContaining('débloque les 3 autres livres'), findsWidgets);
  });

  testWidgets('pausing the app saves the current reading anchor', (
    tester,
  ) async {
    _setViewport(tester, const Size(360, 800));
    final harness = await _buildApp();
    await tester.pumpWidget(harness.app);
    await tester.pumpAndSettle();

    await _openLibrary(tester);
    final readButton = find.text('Lire le chapitre 1');
    await _scrollTo(tester, readButton);
    await tester.tap(readButton);
    await tester.pumpAndSettle();

    await tester.drag(find.byType(CustomScrollView), const Offset(0, -500));
    await tester.pumpAndSettle();

    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
    await tester.pump();

    final saved = harness.preferences.getString(
      PrefsKeys.readingPosition('sleepy-hollow-a2', 'chapter-01'),
    );
    expect(saved, isNotNull);
    expect(saved, isNot('p-01'));

    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pump();
  });

  testWidgets('a reminder tap saves the anchor before opening Today', (
    tester,
  ) async {
    _setViewport(tester, const Size(360, 800));
    final harness = await _buildApp();
    await tester.pumpWidget(harness.app);
    await tester.pumpAndSettle();

    await _openLibrary(tester);
    final readButton = find.text('Lire le chapitre 1');
    await _scrollTo(tester, readButton);
    await tester.tap(readButton);
    await tester.pumpAndSettle();

    await tester.drag(find.byType(CustomScrollView), const Offset(0, -500));
    await tester.pumpAndSettle();

    harness.gateway.tap();
    await tester.pumpAndSettle();

    expect(find.byType(TodayScreen), findsOneWidget);
    final saved = harness.preferences.getString(
      PrefsKeys.readingPosition('sleepy-hollow-a2', 'chapter-01'),
    );
    expect(saved, isNotNull);
    expect(saved, isNot('p-01'));
    expect(
      _events(harness.preferences)
          .where((event) => event.name == 'reminder_opened'),
      hasLength(1),
    );
  });

  testWidgets('reminder_opened is skipped before onboarding is complete', (
    tester,
  ) async {
    _setViewport(tester, const Size(360, 800));
    final harness = await _buildApp(onboardingCompleted: false);
    await tester.pumpWidget(harness.app);
    await tester.pumpAndSettle();

    expect(find.text('Commencer'), findsOneWidget);

    harness.gateway.tap();
    await tester.pumpAndSettle();

    expect(find.text('Commencer'), findsOneWidget);
    expect(
      _events(harness.preferences)
          .where((event) => event.name == 'reminder_opened'),
      isEmpty,
    );
  });
}
