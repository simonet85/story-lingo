import 'dart:convert';
import 'dart:ui' show Tristate;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:storylingo/app.dart';
import 'package:storylingo/core/prefs/prefs_keys.dart';
import 'package:storylingo/core/prefs/prefs_repository.dart';
import 'package:storylingo/core/prefs/user_prefs_provider.dart';
import 'package:storylingo/core/theme/app_theme.dart';
import 'package:storylingo/features/account/domain/auth_session.dart';
import 'package:storylingo/features/account/presentation/auth_provider.dart';
import 'package:storylingo/features/billing/application/billing_providers.dart';
import 'package:storylingo/features/billing/application/mobile_money_flow.dart';
import 'package:storylingo/features/billing/application/mobile_money_providers.dart';
import 'package:storylingo/features/billing/data/demo_billing_gateway.dart';
import 'package:storylingo/features/billing/data/mobile_money_api.dart';
import 'package:storylingo/features/billing/domain/mobile_money_product.dart';
import 'package:storylingo/features/billing/presentation/mobile_money_screen.dart';
import 'package:storylingo/features/billing/presentation/paywall_screen.dart';
import 'package:storylingo/features/program/data/program_repository.dart';
import 'package:storylingo/features/program/presentation/program_provider.dart';
import 'package:storylingo/features/reading/data/reading_progress_repository.dart';
import 'package:storylingo/features/reading/presentation/audio_providers.dart';
import 'package:storylingo/features/reading/presentation/reading_progress_provider.dart';
import 'package:storylingo/features/reading/presentation/reading_screen.dart';
import 'package:storylingo/features/telemetry/data/telemetry_repository.dart';
import 'package:storylingo/features/telemetry/presentation/telemetry_provider.dart';
import 'package:storylingo/features/vocabulary/data/saved_words_repository.dart';
import 'package:storylingo/features/vocabulary/data/srs_repository.dart';
import 'package:storylingo/features/vocabulary/presentation/saved_words_provider.dart';
import 'package:storylingo/features/vocabulary/presentation/srs_provider.dart';

import 'support/fake_audio_engine.dart';
import 'support/in_memory_token_store.dart';

const _scales = [1.3, 1.6, 2.0];

final _now = DateTime(2026, 11, 22, 10);
const _billingBase = 'http://10.0.2.2:8000';

final _session = AuthSession(
  userId: 'user-1',
  email: 'reader@example.com',
  mode: AuthMode.dev,
  accessToken: 'jwt',
  expiresAt: DateTime.utc(2030),
);

class _SignedInAuthController extends AuthController {
  @override
  AuthState build() =>
      AuthState(status: AuthStatus.signedIn, session: _session);

  @override
  Future<AuthSession?> ensureSession() async => _session;
}

Future<http.Response> _apiHandler(http.Request request) async {
  return http.Response(
    jsonEncode({
      'products': [
        {
          'productId': MobileMoneyProduct.monthlyProductId,
          'amount': 3500,
          'days': 30,
          'currency': 'XOF',
        },
        {
          'productId': MobileMoneyProduct.yearlyProductId,
          'amount': 30000,
          'days': 365,
          'currency': 'XOF',
        },
      ],
    }),
    200,
  );
}

void _setViewport(WidgetTester tester, double scale) {
  tester.view.physicalSize = const Size(1170, 2532);
  tester.view.devicePixelRatio = 3;
  tester.platformDispatcher.textScaleFactorTestValue = scale;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
}

void _expectNoLayoutErrors(WidgetTester tester) {
  final errors = <Object>[];
  while (true) {
    final error = tester.takeException();
    if (error == null) break;
    errors.add(error);
  }
  expect(
    errors,
    isEmpty,
    reason: 'Erreurs de mise en page (débordement) : $errors',
  );
}

Future<FakeAudioEngine> _pumpApp(
  WidgetTester tester, {
  double scale = 1,
  Map<String, Object> extraValues = const {},
}) async {
  _setViewport(tester, scale);
  SharedPreferences.setMockInitialValues({
    PrefsKeys.onboardingCompleted: true,
    PrefsKeys.analyticsConsent: false,
    PrefsKeys.userLevel: 'b1',
    PrefsKeys.userInterests: <String>['mystery', 'gothic'],
    ...extraValues,
  });
  final shared = await SharedPreferences.getInstance();
  final prefs = PrefsRepository(shared);
  await prefs.ensureSchemaVersion();
  final engine = FakeAudioEngine();
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        prefsRepositoryProvider.overrideWithValue(prefs),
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
        audioEngineFactoryProvider.overrideWithValue(() => engine),
        tokenStoreProvider.overrideWithValue(InMemoryTokenStore()),
        nowProvider.overrideWithValue(() => _now),
      ],
      child: const StorylingoApp(),
    ),
  );
  await tester.pumpAndSettle();
  return engine;
}

Future<void> _openChapter(WidgetTester tester) async {
  final start = find.textContaining('Commencer la session');
  await tester.scrollUntilVisible(
    start,
    200,
    scrollable: find.byType(Scrollable).first,
  );
  await tester.ensureVisible(start);
  await tester.pumpAndSettle();
  await tester.tap(start);
  await tester.pumpAndSettle();
  expect(find.byType(ReadingScreen), findsOneWidget);
}

Future<void> _openSettings(WidgetTester tester) async {
  await tester.tap(find.byTooltip('Réglages'));
  await tester.pumpAndSettle();
  expect(find.text('Réglages'), findsOneWidget);
}

Finder _readerScrollable() => find
    .descendant(
      of: find.byType(ReadingScreen),
      matching: find.byType(Scrollable),
    )
    .first;

Future<void> _disposeTree(WidgetTester tester) async {
  await tester.pumpWidget(const SizedBox.shrink());
  await tester.pumpAndSettle();
}

/// Router minimal pour le paywall et le formulaire mobile money.
Future<void> _pumpBilling(
  WidgetTester tester,
  String location, {
  double scale = 1,
}) async {
  _setViewport(tester, scale);
  SharedPreferences.setMockInitialValues({});
  final preferences = await SharedPreferences.getInstance();
  final prefs = PrefsRepository(preferences);
  final flow = MobileMoneyFlow(
    api: MobileMoneyApi(baseUrl: _billingBase, client: MockClient(_apiHandler)),
    refresh: () async {},
    isEntitled: () => true,
    interval: const Duration(milliseconds: 1),
    confirmationTimeout: const Duration(milliseconds: 100),
  );
  final router = GoRouter(
    initialLocation: location,
    routes: [
      GoRoute(
        path: '/library',
        builder: (context, state) =>
            const Scaffold(body: Text('Bibliothèque test')),
      ),
      GoRoute(
        path: '/paywall',
        builder: (context, state) => const PaywallScreen(),
      ),
      GoRoute(
        path: '/paywall/mobile-money',
        builder: (context, state) => MobileMoneyScreen(
          productId:
              state.uri.queryParameters['productId'] ??
              MobileMoneyProduct.yearlyProductId,
        ),
      ),
    ],
  );
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        prefsRepositoryProvider.overrideWithValue(prefs),
        telemetryRepositoryProvider.overrideWithValue(
          TelemetryRepository(preferences),
        ),
        savedWordsRepositoryProvider.overrideWithValue(
          SavedWordsRepository(preferences),
        ),
        billingGatewayProvider.overrideWithValue(
          DemoBillingGateway(
            preferences: preferences,
            now: () => _now,
            latency: Duration.zero,
          ),
        ),
        billingNowProvider.overrideWithValue(() => _now),
        mobileMoneyAvailableProvider.overrideWithValue(true),
        mobileMoneyFlowProvider.overrideWithValue(flow),
        authControllerProvider.overrideWith(_SignedInAuthController.new),
      ],
      child: MaterialApp.router(theme: AppTheme.light(), routerConfig: router),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  group('libellés sémantiques', () {
    testWidgets('« Aujourd’hui » annonce ses contrôles et sa progression', (
      tester,
    ) async {
      final handle = tester.ensureSemantics();
      await _pumpApp(tester);

      expect(find.byTooltip('Ma liste de mots'), findsOneWidget);
      expect(find.byTooltip('Réglages'), findsOneWidget);
      expect(find.bySemanticsLabel(RegExp('Série de 0 jours')), findsOneWidget);
      expect(
        find.bySemanticsLabel(RegExp('Progression du parcours')),
        findsOneWidget,
      );
      expect(
        find.bySemanticsLabel(RegExp('Nouveaux mots étudiés')),
        findsOneWidget,
      );

      for (final tooltip in ['Ma liste de mots', 'Réglages']) {
        final size = tester.getSize(find.byTooltip(tooltip));
        expect(size.width, greaterThanOrEqualTo(48));
        expect(size.height, greaterThanOrEqualTo(48));
      }
      final startButton = tester.getSize(
        find.ancestor(
          of: find.textContaining('Commencer la session'),
          matching: find.byType(FilledButton),
        ),
      );
      expect(startButton.height, greaterThanOrEqualTo(48));
      handle.dispose();
    });

    testWidgets('le lecteur et le transport audio sont étiquetés', (
      tester,
    ) async {
      final handle = tester.ensureSemantics();
      final engine = await _pumpApp(tester);
      await _openChapter(tester);

      await tester.tap(find.text('Lire + Écouter'));
      await tester.pumpAndSettle();

      expect(find.byTooltip('Lecture audio'), findsOneWidget);
      expect(find.byTooltip('Reculer de 15 secondes'), findsOneWidget);
      expect(find.byTooltip('Avancer de 15 secondes'), findsOneWidget);
      expect(find.byTooltip('Vitesse de lecture'), findsOneWidget);
      expect(find.bySemanticsLabel(RegExp('Position de lecture')), findsOne);
      expect(find.bySemanticsLabel(RegExp('Temps restant')), findsOne);
      expect(find.byTooltip('Ma liste de mots'), findsOneWidget);

      await tester.tap(find.byTooltip('Lecture audio'));
      engine.emitPlaying(true);
      await tester.pumpAndSettle();
      expect(find.byTooltip('Pause audio'), findsOneWidget);

      await _disposeTree(tester);
      handle.dispose();
    });

    testWidgets('le paywall expose des cartes sélectionnables', (tester) async {
      final handle = tester.ensureSemantics();
      await _pumpBilling(tester, '/paywall');

      await tester.scrollUntilVisible(
        find.text('Annuel'),
        300,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.ensureVisible(find.text('Annuel'));
      await tester.pumpAndSettle();

      final yearly = tester.getSemantics(
        find.bySemanticsLabel(RegExp('Annuel')).first,
      );
      expect(yearly.flagsCollection.isButton, isTrue);
      expect(yearly.flagsCollection.isSelected, Tristate.isTrue);

      await tester.scrollUntilVisible(
        find.text('Plus tard'),
        300,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.ensureVisible(find.text('Plus tard'));
      await tester.pumpAndSettle();
      expect(find.text('Choisir cet abonnement'), findsOneWidget);
      expect(find.text('Restaurer mes achats'), findsOneWidget);
      expect(find.text('Plus tard'), findsOneWidget);
      handle.dispose();
    });

    testWidgets('le formulaire mobile money garde ses étiquettes', (
      tester,
    ) async {
      final handle = tester.ensureSemantics();
      await _pumpBilling(
        tester,
        '/paywall/mobile-money?productId=${MobileMoneyProduct.yearlyProductId}',
      );

      await tester.scrollUntilVisible(
        find.text('Payer 30 000 FCFA'),
        200,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.ensureVisible(find.text('Payer 30 000 FCFA'));
      await tester.pumpAndSettle();

      expect(find.bySemanticsLabel(RegExp('Téléphone')), findsOne);
      expect(find.bySemanticsLabel(RegExp('Nom du titulaire')), findsOne);
      expect(find.text('Payer 30 000 FCFA'), findsOneWidget);
      handle.dispose();
    });
  });

  group('texte agrandi', () {
    for (final scale in _scales) {
      testWidgets('« Aujourd’hui » et le lecteur à ${scale}x', (tester) async {
        await _pumpApp(tester, scale: scale);
        _expectNoLayoutErrors(tester);

        await _openChapter(tester);
        _expectNoLayoutErrors(tester);

        await tester.tap(find.text('Lire + Écouter'));
        await tester.pumpAndSettle();
        _expectNoLayoutErrors(tester);

        await tester.scrollUntilVisible(
          find.text('Terminer le chapitre'),
          300,
          scrollable: _readerScrollable(),
        );
        await tester.ensureVisible(find.text('Terminer le chapitre'));
        await tester.pumpAndSettle();
        _expectNoLayoutErrors(tester);

        expect(find.byTooltip('Lecture audio'), findsOneWidget);
        await _disposeTree(tester);
      });

      testWidgets('les réglages à ${scale}x', (tester) async {
        await _pumpApp(tester, scale: scale);
        await _openSettings(tester);
        _expectNoLayoutErrors(tester);

        await tester.scrollUntilVisible(
          find.text('Rappel quotidien'),
          300,
          scrollable: find.byType(Scrollable).first,
        );
        await tester.pumpAndSettle();
        _expectNoLayoutErrors(tester);
        expect(find.text('Recevoir un rappel'), findsOneWidget);

        await tester.scrollUntilVisible(
          find.text('Données de test'),
          300,
          scrollable: find.byType(Scrollable).first,
        );
        await tester.pumpAndSettle();
        _expectNoLayoutErrors(tester);
        expect(find.text('Copier l’export JSON'), findsOneWidget);
      });

      testWidgets('le paywall à ${scale}x', (tester) async {
        await _pumpBilling(tester, '/paywall', scale: scale);
        _expectNoLayoutErrors(tester);

        await tester.scrollUntilVisible(
          find.text('Choisir cet abonnement'),
          300,
          scrollable: find.byType(Scrollable).first,
        );
        await tester.ensureVisible(find.text('Choisir cet abonnement'));
        await tester.pumpAndSettle();
        _expectNoLayoutErrors(tester);
        expect(find.text('Choisir cet abonnement'), findsOneWidget);

        await tester.scrollUntilVisible(
          find.text('Plus tard'),
          300,
          scrollable: find.byType(Scrollable).first,
        );
        await tester.pumpAndSettle();
        _expectNoLayoutErrors(tester);
        expect(find.text('Plus tard'), findsOneWidget);
      });

      testWidgets('le formulaire mobile money à ${scale}x', (tester) async {
        await _pumpBilling(
          tester,
          '/paywall/mobile-money'
          '?productId=${MobileMoneyProduct.yearlyProductId}',
          scale: scale,
        );
        _expectNoLayoutErrors(tester);

        await tester.scrollUntilVisible(
          find.text('Payer 30 000 FCFA'),
          300,
          scrollable: find.byType(Scrollable).first,
        );
        await tester.ensureVisible(find.text('Payer 30 000 FCFA'));
        await tester.pumpAndSettle();
        _expectNoLayoutErrors(tester);
        expect(find.text('Téléphone'), findsOneWidget);
        expect(find.text('Nom du titulaire'), findsOneWidget);
      });
    }
  });
}
