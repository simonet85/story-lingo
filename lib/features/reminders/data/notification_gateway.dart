import 'dart:async';

/// Platform boundary for local notifications.
///
/// Every call may fail silently on unsupported platforms: reminders must never
/// block reading, so callers only depend on the boolean permission result.
abstract interface class NotificationGateway {
  /// Fires when the person taps the daily reminder, including a cold start.
  Stream<void> get taps;

  Future<bool> requestPermission();

  Future<void> scheduleDaily({
    required String title,
    required String body,
    required DateTime at,
  });

  Future<void> cancel();

  Future<void> showNow({required String title, required String body});

  /// Re-emits a tap when the app was launched from the reminder.
  Future<bool> consumeLaunchTap();

  Future<void> dispose();
}

class NoopNotificationGateway implements NotificationGateway {
  const NoopNotificationGateway();

  @override
  Stream<void> get taps => const Stream<void>.empty();

  @override
  Future<bool> requestPermission() async => false;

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
  Future<void> dispose() async {}
}
