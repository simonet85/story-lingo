import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:storylingo/core/prefs/prefs_keys.dart';
import 'package:storylingo/core/prefs/prefs_repository.dart';
import 'package:storylingo/core/prefs/user_prefs_provider.dart';
import 'package:storylingo/features/analytics/domain/analytics_sink.dart';
import 'package:storylingo/features/analytics/presentation/analytics_providers.dart';
import 'package:storylingo/features/telemetry/data/telemetry_repository.dart';
import 'package:storylingo/features/telemetry/domain/telemetry_event.dart';
import 'package:storylingo/features/telemetry/presentation/telemetry_provider.dart';

final _uuidV4 = RegExp(
  r'^[0-9a-f]{8}-[0-9a-f]{4}-4[0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$',
);

class TrackedEvent {
  const TrackedEvent(this.name, this.properties);

  final String name;
  final Map<String, Object?> properties;
}

class FakeAnalyticsSink implements AnalyticsSink {
  final List<TrackedEvent> events = [];
  final List<String> identified = [];
  bool enabled = false;
  bool throwOnTrack = false;

  @override
  void identify(String distinctId) => identified.add(distinctId);

  @override
  void setEnabled(bool value) => enabled = value;

  @override
  void track(String name, Map<String, Object?> properties) {
    if (throwOnTrack) throw StateError('sink unavailable');
    events.add(TrackedEvent(name, properties));
  }

  @override
  Future<void> flush() async {}
}

typedef _Harness = ({
  ProviderContainer container,
  FakeAnalyticsSink sink,
  PrefsRepository prefs,
});

Future<_Harness> _harness({Map<String, Object> initial = const {}}) async {
  SharedPreferences.setMockInitialValues(initial);
  final shared = await SharedPreferences.getInstance();
  final prefs = PrefsRepository(shared);
  final sink = FakeAnalyticsSink();
  final container = ProviderContainer(
    overrides: [
      prefsRepositoryProvider.overrideWithValue(prefs),
      telemetryRepositoryProvider.overrideWithValue(
        TelemetryRepository(shared),
      ),
      analyticsSinkProvider.overrideWithValue(sink),
    ],
  );
  addTearDown(container.dispose);
  return (container: container, sink: sink, prefs: prefs);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('no consent: events stay local and no identity is sent', () async {
    final harness = await _harness();
    final container = harness.container;

    expect(container.read(analyticsConsentProvider), isNull);
    expect(harness.sink.enabled, isFalse);

    await container
        .read(telemetryProvider.notifier)
        .record('app_opened', properties: const {'level': 'a2'});

    expect(harness.sink.events, isEmpty);
    expect(harness.sink.identified, isEmpty);
    expect(container.read(telemetryProvider), hasLength(1));
  });

  test('granting consent enables the sink and identifies a v4 UUID', () async {
    final harness = await _harness();
    final container = harness.container;

    await container.read(analyticsConsentProvider.notifier).grantConsent();

    expect(container.read(analyticsConsentProvider), isTrue);
    expect(harness.sink.enabled, isTrue);
    expect(harness.sink.identified, hasLength(1));
    expect(harness.sink.identified.single, matches(_uuidV4));
    expect(harness.sink.events.single.name, 'analytics_consent_granted');
    expect(harness.prefs.loadAnalyticsConsent(), isTrue);
    expect(harness.prefs.analyticsDistinctId(), harness.sink.identified.single);
  });

  test('granting later never replays earlier local events', () async {
    final harness = await _harness();
    final container = harness.container;
    final telemetry = container.read(telemetryProvider.notifier);

    await harness.container
        .read(analyticsConsentProvider.notifier)
        .declineConsent();
    await telemetry.record('chapter_started');
    await telemetry.record('chapter_completed');
    expect(harness.sink.events, isEmpty);

    await container.read(analyticsConsentProvider.notifier).grantConsent();
    await telemetry.record('review_started');

    expect(harness.sink.events.map((event) => event.name), [
      'analytics_consent_granted',
      'review_started',
    ]);
  });

  test('revoking consent stops forwarding immediately', () async {
    final harness = await _harness();
    final container = harness.container;
    final telemetry = container.read(telemetryProvider.notifier);

    await container.read(analyticsConsentProvider.notifier).grantConsent();
    await telemetry.record('chapter_started');
    await container.read(analyticsConsentProvider.notifier).declineConsent();
    await telemetry.record('chapter_completed');

    expect(harness.sink.events.map((event) => event.name), [
      'analytics_consent_granted',
      'chapter_started',
    ]);
    expect(harness.sink.enabled, isFalse);
    expect(harness.prefs.loadAnalyticsConsent(), isFalse);
  });

  test('sink failures are swallowed and the local record survives', () async {
    final harness = await _harness();
    final container = harness.container;
    harness.sink.throwOnTrack = true;

    await expectLater(
      container.read(analyticsConsentProvider.notifier).grantConsent(),
      completes,
    );
    await expectLater(
      container.read(telemetryProvider.notifier).record('app_opened'),
      completes,
    );

    expect(container.read(analyticsConsentProvider), isTrue);
    expect(container.read(telemetryProvider), hasLength(2));
  });

  test('without a token the sink is a no-op', () async {
    SharedPreferences.setMockInitialValues({});
    final shared = await SharedPreferences.getInstance();
    final container = ProviderContainer(
      overrides: [
        prefsRepositoryProvider.overrideWithValue(PrefsRepository(shared)),
        telemetryRepositoryProvider.overrideWithValue(
          TelemetryRepository(shared),
        ),
      ],
    );
    addTearDown(container.dispose);

    expect(container.read(analyticsSinkProvider), isA<NoopAnalyticsSink>());
    await container.read(analyticsConsentProvider.notifier).grantConsent();
    await container.read(telemetryProvider.notifier).record('app_opened');
    expect(container.read(telemetryProvider), hasLength(2));
  });

  test('a persisted consent is applied at startup', () async {
    final harness = await _harness(initial: {PrefsKeys.analyticsConsent: true});

    expect(harness.container.read(analyticsConsentProvider), isTrue);
    expect(harness.sink.enabled, isTrue);
    expect(harness.sink.identified.single, matches(_uuidV4));

    await harness.container
        .read(telemetryProvider.notifier)
        .record('app_opened');
    expect(harness.sink.events.single.name, 'app_opened');
  });

  test(
    'distinct id round-trips and personal properties are scrubbed',
    () async {
      final harness = await _harness();
      final first = harness.prefs.analyticsDistinctId();
      await Future<void>.delayed(Duration.zero);
      expect(harness.prefs.analyticsDistinctId(), first);
      expect(first, matches(_uuidV4));

      await harness.container
          .read(analyticsConsentProvider.notifier)
          .grantConsent();
      await harness.container
          .read(telemetryProvider.notifier)
          .record(
            'chapter_started',
            properties: const {
              'chapterId': 'chapter-01',
              'email': 'reader@example.com',
              'phoneNumber': '+221700000000',
              'userId': 'account-id',
              'text': 'Ichabod opened the door.',
              'definition': 'a definition',
              'distinct_id': 'device-id',
              'nested': {'x': 1},
            },
          );

      final forwarded = harness.sink.events.last;
      expect(forwarded.name, 'chapter_started');
      expect(forwarded.properties, {'chapterId': 'chapter-01'});
      expect(sanitizeTelemetryProperties(forwarded.properties), {
        'chapterId': 'chapter-01',
      });
    },
  );
}
