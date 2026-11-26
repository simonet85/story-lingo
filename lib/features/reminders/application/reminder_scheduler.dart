import '../data/notification_gateway.dart';
import '../domain/reminder_messages.dart';
import '../domain/reminder_schedule.dart';
import '../domain/reminder_settings.dart';

class ReminderScheduler {
  ReminderScheduler({required this.gateway, required this.now});

  static const String notificationTitle = 'Storylingo';

  final NotificationGateway gateway;
  final DateTime Function() now;

  Future<bool> enable(
    ReminderSettings settings, {
    required bool doneToday,
  }) async {
    final granted = await gateway.requestPermission();
    if (!granted) return false;
    await schedule(settings, doneToday: doneToday);
    return true;
  }

  Future<void> schedule(ReminderSettings settings, {required bool doneToday}) {
    final at = nextReminderAt(settings, now(), doneToday: doneToday);
    return gateway.scheduleDaily(
      title: notificationTitle,
      body: ReminderMessages.forDate(at),
      at: at,
    );
  }

  Future<void> disable() => gateway.cancel();

  Future<void> sendExample() => gateway.showNow(
    title: notificationTitle,
    body: ReminderMessages.forDate(now()),
  );
}
