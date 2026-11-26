import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/prefs/user_prefs_provider.dart';
import '../../program/presentation/program_provider.dart';
import '../../telemetry/presentation/telemetry_provider.dart';
import '../../vocabulary/presentation/srs_provider.dart';
import '../application/reminder_scheduler.dart';
import '../data/notification_gateway.dart';
import '../data/notification_gateway_factory.dart';
import '../domain/reminder_settings.dart';

final notificationGatewayProvider = Provider<NotificationGateway>((ref) {
  final gateway = createNotificationGateway();
  ref.onDispose(gateway.dispose);
  return gateway;
});

final reminderSchedulerProvider = Provider<ReminderScheduler>((ref) {
  return ReminderScheduler(
    gateway: ref.watch(notificationGatewayProvider),
    now: () => ref.read(nowProvider)(),
  );
});

final reminderSettingsProvider =
    NotifierProvider<ReminderController, ReminderSettings>(
      ReminderController.new,
    );

class ReminderController extends Notifier<ReminderSettings> {
  bool _bootstrapped = false;

  @override
  ReminderSettings build() {
    return ref.watch(prefsRepositoryProvider).loadReminderSettings();
  }

  bool get _doneToday => ref.read(programProgressProvider).doneToday;

  /// Schedules the next occurrence at startup and re-reads a cold-start tap.
  Future<void> bootstrap() async {
    if (_bootstrapped) return;
    _bootstrapped = true;
    try {
      await ref.read(notificationGatewayProvider).consumeLaunchTap();
    } catch (_) {
      // A missing plugin must not block the first frame.
    }
    await syncSchedule();
  }

  Future<bool> enable() async {
    final bool granted;
    try {
      granted = await ref
          .read(reminderSchedulerProvider)
          .enable(state, doneToday: _doneToday);
    } catch (_) {
      return false;
    }
    if (!granted) return false;

    await _persist(state.copyWith(enabled: true));
    await ref
        .read(telemetryProvider.notifier)
        .record(
          'reminder_enabled',
          properties: {'minuteOfDay': state.minuteOfDay},
        );
    return true;
  }

  Future<void> disable() async {
    await _persist(state.copyWith(enabled: false));
    try {
      await ref.read(reminderSchedulerProvider).disable();
    } catch (_) {
      // An unschedulable platform still keeps the switch off.
    }
  }

  Future<void> setMinuteOfDay(int minute) async {
    final next = state.copyWith(minuteOfDay: minute);
    await _persist(next);
    if (!next.enabled) return;
    await _scheduleOrIgnore(next);
  }

  Future<void> sendExample() async {
    try {
      await ref.read(reminderSchedulerProvider).sendExample();
    } catch (_) {
      // Example notifications are best-effort.
    }
  }

  /// Keeps the single occurrence aligned with the day's objective.
  Future<void> syncSchedule() async {
    if (!state.enabled) return;
    await _scheduleOrIgnore(state);
  }

  Future<void> _scheduleOrIgnore(ReminderSettings settings) async {
    try {
      await ref
          .read(reminderSchedulerProvider)
          .schedule(settings, doneToday: _doneToday);
    } catch (_) {
      // A failed reschedule retries at the next startup or resume.
    }
  }

  Future<void> _persist(ReminderSettings next) async {
    await ref.read(prefsRepositoryProvider).saveReminderSettings(next);
    state = next;
  }
}
