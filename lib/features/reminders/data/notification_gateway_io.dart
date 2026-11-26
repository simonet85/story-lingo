import 'dart:async';
import 'dart:io';

import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_timezone/flutter_timezone.dart';
import 'package:timezone/data/latest.dart' as timezone_data;
import 'package:timezone/timezone.dart' as tz;

import 'notification_gateway.dart';

NotificationGateway createNotificationGateway() {
  if (!Platform.isAndroid && !Platform.isIOS) {
    return const NoopNotificationGateway();
  }
  return FlutterNotificationGateway();
}

class FlutterNotificationGateway implements NotificationGateway {
  static const int dailyNotificationId = 1800;
  static const int _exampleNotificationId = 1801;
  static const String _channelId = 'daily_reminder';

  final FlutterLocalNotificationsPlugin _plugin =
      FlutterLocalNotificationsPlugin();
  final StreamController<void> _taps = StreamController<void>.broadcast();

  Future<void>? _ready;

  @override
  Stream<void> get taps => _taps.stream;

  Future<void> _ensureReady() => _ready ??= _initialize();

  Future<void> _initialize() async {
    timezone_data.initializeTimeZones();
    try {
      final local = await FlutterTimezone.getLocalTimezone();
      tz.setLocalLocation(tz.getLocation(local.identifier));
    } catch (_) {
      // Without a zone name the plugin still schedules in UTC wall time.
    }
    await _plugin.initialize(
      settings: const InitializationSettings(
        android: AndroidInitializationSettings('@mipmap/ic_launcher'),
        iOS: DarwinInitializationSettings(
          requestAlertPermission: false,
          requestBadgePermission: false,
          requestSoundPermission: false,
        ),
      ),
      onDidReceiveNotificationResponse: (_) => _emitTap(),
    );
  }

  void _emitTap() {
    if (!_taps.isClosed) _taps.add(null);
  }

  NotificationDetails get _details => const NotificationDetails(
    android: AndroidNotificationDetails(
      _channelId,
      'Rappel quotidien',
      channelDescription:
          'Un rappel doux pour reprendre votre chapitre du jour.',
      importance: Importance.defaultImportance,
      priority: Priority.defaultPriority,
      category: AndroidNotificationCategory.reminder,
    ),
    iOS: DarwinNotificationDetails(presentAlert: true, presentSound: true),
  );

  @override
  Future<bool> requestPermission() async {
    await _ensureReady();
    final android = _plugin
        .resolvePlatformSpecificImplementation<
          AndroidFlutterLocalNotificationsPlugin
        >();
    if (android != null) {
      return await android.requestNotificationsPermission() ?? false;
    }
    final ios = _plugin
        .resolvePlatformSpecificImplementation<
          IOSFlutterLocalNotificationsPlugin
        >();
    if (ios != null) {
      return await ios.requestPermissions(
            alert: true,
            badge: false,
            sound: true,
          ) ??
          false;
    }
    return false;
  }

  @override
  Future<void> scheduleDaily({
    required String title,
    required String body,
    required DateTime at,
  }) async {
    await _ensureReady();
    await _plugin.cancel(id: dailyNotificationId);
    await _plugin.zonedSchedule(
      id: dailyNotificationId,
      title: title,
      body: body,
      scheduledDate: tz.TZDateTime(
        tz.local,
        at.year,
        at.month,
        at.day,
        at.hour,
        at.minute,
      ),
      notificationDetails: _details,
      androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
    );
  }

  @override
  Future<void> cancel() async {
    await _ensureReady();
    await _plugin.cancel(id: dailyNotificationId);
  }

  @override
  Future<void> showNow({required String title, required String body}) async {
    await _ensureReady();
    await _plugin.show(
      id: _exampleNotificationId,
      title: title,
      body: body,
      notificationDetails: _details,
    );
  }

  @override
  Future<bool> consumeLaunchTap() async {
    await _ensureReady();
    final details = await _plugin.getNotificationAppLaunchDetails();
    final launched = details?.didNotificationLaunchApp ?? false;
    if (launched) _emitTap();
    return launched;
  }

  @override
  Future<void> dispose() => _taps.close();
}
