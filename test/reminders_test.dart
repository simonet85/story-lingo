import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:storylingo/app.dart';
import 'package:storylingo/core/prefs/prefs_keys.dart';
import 'package:storylingo/core/prefs/prefs_repository.dart';
import 'package:storylingo/core/prefs/user_prefs_provider.dart';
import 'package:storylingo/features/account/presentation/auth_provider.dart';
import 'package:storylingo/features/program/data/program_repository.dart';
import 'package:storylingo/features/program/presentation/program_provider.dart';
import 'package:storylingo/features/reading/data/reading_progress_repository.dart';
import 'package:storylingo/features/reading/presentation/reading_progress_provider.dart';
import 'package:storylingo/features/reminders/data/notification_gateway.dart';
import 'package:storylingo/features/reminders/domain/reminder_messages.dart';
import 'package:storylingo/features/reminders/domain/reminder_schedule.dart';
import 'package:storylingo/features/reminders/domain/reminder_settings.dart';
import 'package:storylingo/features/reminders/presentation/reminder_providers.dart';
import 'package:storylingo/features/telemetry/data/telemetry_repository.dart';
import 'package:storylingo/features/telemetry/presentation/telemetry_provider.dart';
import 'package:storylingo/features/today/presentation/today_screen.dart';
import 'package:storylingo/features/vocabulary/data/saved_words_repository.dart';
import 'package:storylingo/features/vocabulary/data/srs_repository.dart';
import 'package:storylingo/features/vocabulary/presentation/saved_words_provider.dart';
import 'package:storylingo/features/vocabulary/presentation/srs_provider.dart';

import 'support/in_memory_token_store.dart';

class ScheduledReminder {
  const ScheduledReminder(this.title, this.body, this.at);

  final String title;
  final String body;
  final DateTime at;
}

class FakeNotificationGateway implements NotificationGateway {
  final StreamController<void> _taps = StreamController<void>.broadcast();
  final List<ScheduledReminder> scheduled = [];
  final List<String> shown = [];
  bool permission = true;
  bool launchTap = false;
  int cancelCount = 0;

  @override
  Stream<void> get taps => _taps.stream;

  @override
  Future<bool> requestPermission() async => permission;

  @override
  Future<void> scheduleDaily({
    required String title,
    required String body,
    required DateTime at,
  }) async {
    scheduled.add(ScheduledReminder(title, body, at));
  }

  @override
  Future<void> cancel() async {
    cancelCount++;
  }

  @override
  Future<void> showNow({required String title, required String body}) async {
    shown.add(body);
  }

  @override
  Future<bool> consumeLaunchTap() async {
    if (launchTap) _taps.add(null);
    return launchTap;
  }

  @override
  Future<void> dispose() async {
    if (!_taps.isClosed) await _taps.close();
  }

  void tap() => _taps.add(null);
}

typedef _Harness = ({
  ProviderContainer container,
  FakeNotificationGateway gateway,
  PrefsRepository prefs,
});

Future<_Harness> _harness({
  Map<String, Object> values = const {},
  DateTime? now,
}) async {
  final clock = now ?? DateTime(2026, 11, 26, 10);
  SharedPreferences.setMockInitialValues(values);
  final shared = await SharedPreferences.getInstance();
  final prefs = PrefsRepository(shared);
  final gateway = FakeNotificationGateway();
  final container = ProviderContainer(
    overrides: [
      prefsRepositoryProvider.overrideWithValue(prefs),
      programRepositoryProvider.overrideWithValue(ProgramRepository(shared)),
      telemetryRepositoryProvider.overrideWithValue(
        TelemetryRepository(shared),
      ),
      notificationGatewayProvider.overrideWithValue(gateway),
      nowProvider.overrideWithValue(() => clock),
    ],
  );
  addTearDown(container.dispose);
  return (container: container, gateway: gateway, prefs: prefs);
}

Map<String, Object> _doneTodayValues() => {
  PrefsKeys.onboardingCompleted: true,
  PrefsKeys.programSessions: <String>['{"date":"2026-11-26","minutes":10}'],
};

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('nextReminderAt', () {
    const settings = ReminderSettings(enabled: true, minuteOfDay: 18 * 60);

    test('keeps today when the time is still ahead', () {
      final at = nextReminderAt(
        settings,
        DateTime(2026, 11, 26, 9),
        doneToday: false,
      );
      expect(at, DateTime(2026, 11, 26, 18));
    });

    test('moves to tomorrow once the time has passed', () {
      final at = nextReminderAt(
        settings,
        DateTime(2026, 11, 26, 19),
        doneToday: false,
      );
      expect(at, DateTime(2026, 11, 27, 18));
    });

    test('skips today when the objective is already met', () {
      final at = nextReminderAt(
        settings,
        DateTime(2026, 11, 26, 9),
        doneToday: true,
      );
      expect(at, DateTime(2026, 11, 27, 18));
    });

    test('midnight is only reachable the next day', () {
      final at = nextReminderAt(
        const ReminderSettings(enabled: true, minuteOfDay: 0),
        DateTime(2026, 11, 26, 10),
        doneToday: false,
      );
      expect(at, DateTime(2026, 11, 27));
    });
  });

  group('ReminderMessages', () {
    test('rotates the three messages by day without repeats', () {
      final first = ReminderMessages.forDate(DateTime(2026, 11, 26));
      final second = ReminderMessages.forDate(DateTime(2026, 11, 27));
      final third = ReminderMessages.forDate(DateTime(2026, 11, 28));
      expect({first, second, third}, ReminderMessages.all.toSet());

      final fourth = ReminderMessages.forDate(DateTime(2026, 11, 29));
      expect(fourth, first);
    });
  });

  group('ReminderController', () {
    test(
      'enabling schedules the evening reminder and records the event',
      () async {
        final harness = await _harness();
        final controller = harness.container.read(
          reminderSettingsProvider.notifier,
        );

        expect(await controller.enable(), isTrue);

        final settings = harness.container.read(reminderSettingsProvider);
        expect(settings.enabled, isTrue);
        expect(harness.prefs.loadReminderSettings().enabled, isTrue);

        final scheduled = harness.gateway.scheduled.single;
        expect(scheduled.at, DateTime(2026, 11, 26, 18));
        expect(scheduled.body, ReminderMessages.forDate(scheduled.at));

        final events = harness.container.read(telemetryProvider);
        final event = events.singleWhere((e) => e.name == 'reminder_enabled');
        expect(event.properties, {'minuteOfDay': 18 * 60});
      },
    );

    test('a refused permission keeps the reminder off and silent', () async {
      final harness = await _harness();
      harness.gateway.permission = false;
      final controller = harness.container.read(
        reminderSettingsProvider.notifier,
      );

      expect(await controller.enable(), isFalse);

      expect(harness.container.read(reminderSettingsProvider).enabled, isFalse);
      expect(harness.prefs.loadReminderSettings().enabled, isFalse);
      expect(harness.gateway.scheduled, isEmpty);
      expect(harness.container.read(telemetryProvider), isEmpty);
    });

    test('a completed day moves the reminder to tomorrow', () async {
      final harness = await _harness(values: _doneTodayValues());
      final controller = harness.container.read(
        reminderSettingsProvider.notifier,
      );

      expect(await controller.enable(), isTrue);

      expect(harness.gateway.scheduled.single.at, DateTime(2026, 11, 27, 18));
    });

    test('changing the time reprogrammes the single occurrence', () async {
      final harness = await _harness();
      final controller = harness.container.read(
        reminderSettingsProvider.notifier,
      );
      await controller.enable();

      await controller.setMinuteOfDay(7 * 60 + 30);

      expect(harness.container.read(reminderSettingsProvider).minuteOfDay, 450);
      expect(harness.prefs.loadReminderSettings().minuteOfDay, 450);
      expect(harness.gateway.scheduled, hasLength(2));
      expect(harness.gateway.scheduled.last.at, DateTime(2026, 11, 27, 7, 30));
    });

    test('disabling cancels the pending reminder', () async {
      final harness = await _harness();
      final controller = harness.container.read(
        reminderSettingsProvider.notifier,
      );
      await controller.enable();

      await controller.disable();

      expect(harness.container.read(reminderSettingsProvider).enabled, isFalse);
      expect(harness.prefs.loadReminderSettings().enabled, isFalse);
      expect(harness.gateway.cancelCount, 1);
    });

    test('the example shows today’s rotating message', () async {
      final harness = await _harness();
      final controller = harness.container.read(
        reminderSettingsProvider.notifier,
      );
      await controller.enable();

      await controller.sendExample();

      expect(
        harness.gateway.shown.single,
        ReminderMessages.forDate(DateTime(2026, 11, 26, 10)),
      );
    });

    test('bootstrap schedules only an already enabled reminder', () async {
      final off = await _harness();
      await off.container.read(reminderSettingsProvider.notifier).bootstrap();
      expect(off.gateway.scheduled, isEmpty);

      final on = await _harness(
        values: {
          PrefsKeys.remindersEnabled: true,
          PrefsKeys.remindersMinuteOfDay: 1080,
        },
      );
      await on.container.read(reminderSettingsProvider.notifier).bootstrap();
      expect(on.gateway.scheduled.single.at, DateTime(2026, 11, 26, 18));
    });
  });

  group('reminder taps', () {
    Future<(SharedPreferences, FakeNotificationGateway)> pumpApp(
      WidgetTester tester, {
      bool launchTap = false,
    }) async {
      SharedPreferences.setMockInitialValues({
        PrefsKeys.onboardingCompleted: true,
        PrefsKeys.analyticsConsent: false,
        PrefsKeys.userLevel: 'b1',
        PrefsKeys.userInterests: <String>['mystery'],
      });
      final shared = await SharedPreferences.getInstance();
      final repository = PrefsRepository(shared);
      await repository.ensureSchemaVersion();
      final gateway = FakeNotificationGateway()..launchTap = launchTap;

      tester.view.physicalSize = const Size(1170, 2532);
      tester.view.devicePixelRatio = 3;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            prefsRepositoryProvider.overrideWithValue(repository),
            readingProgressRepositoryProvider.overrideWithValue(
              ReadingProgressRepository(shared),
            ),
            savedWordsRepositoryProvider.overrideWithValue(
              SavedWordsRepository(shared),
            ),
            srsRepositoryProvider.overrideWithValue(SrsRepository(shared)),
            programRepositoryProvider.overrideWithValue(
              ProgramRepository(shared),
            ),
            telemetryRepositoryProvider.overrideWithValue(
              TelemetryRepository(shared),
            ),
            notificationGatewayProvider.overrideWithValue(gateway),
            tokenStoreProvider.overrideWithValue(InMemoryTokenStore()),
            nowProvider.overrideWithValue(() => DateTime(2026, 11, 26, 10)),
          ],
          child: const StorylingoApp(),
        ),
      );
      await tester.pumpAndSettle();
      return (shared, gateway);
    }

    testWidgets('a tap opens Today and records reminder_opened', (
      tester,
    ) async {
      final (shared, gateway) = await pumpApp(tester);

      await tester.tap(find.byTooltip('Réglages'));
      await tester.pumpAndSettle();
      expect(find.text('Réglages'), findsOneWidget);

      gateway.tap();
      await tester.pumpAndSettle();

      expect(find.byType(TodayScreen), findsOneWidget);
      final events = TelemetryRepository(shared).load();
      expect(
        events.where((event) => event.name == 'reminder_opened'),
        hasLength(1),
      );
    });

    testWidgets('a cold start counts the double tap only once', (tester) async {
      final (shared, gateway) = await pumpApp(tester, launchTap: true);

      // The platform reports the same cold-start tap through both the launch
      // details and the response callback.
      gateway.tap();
      await tester.pumpAndSettle();

      expect(find.byType(TodayScreen), findsOneWidget);
      final events = TelemetryRepository(shared).load();
      expect(
        events.where((event) => event.name == 'reminder_opened'),
        hasLength(1),
      );
    });
  });
}
