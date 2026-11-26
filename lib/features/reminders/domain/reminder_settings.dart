import 'package:flutter/foundation.dart';

const int minReminderMinuteOfDay = 0;
const int maxReminderMinuteOfDay = 23 * 60 + 59;
const int defaultReminderMinuteOfDay = 18 * 60;

@immutable
class ReminderSettings {
  const ReminderSettings({required this.enabled, required this.minuteOfDay})
    : assert(
        minuteOfDay >= minReminderMinuteOfDay &&
            minuteOfDay <= maxReminderMinuteOfDay,
      );

  static const ReminderSettings defaults = ReminderSettings(
    enabled: false,
    minuteOfDay: defaultReminderMinuteOfDay,
  );

  final bool enabled;
  final int minuteOfDay;

  static int clampMinuteOfDay(int minute) =>
      minute.clamp(minReminderMinuteOfDay, maxReminderMinuteOfDay);

  ReminderSettings copyWith({bool? enabled, int? minuteOfDay}) {
    return ReminderSettings(
      enabled: enabled ?? this.enabled,
      minuteOfDay: clampMinuteOfDay(minuteOfDay ?? this.minuteOfDay),
    );
  }

  @override
  bool operator ==(Object other) {
    return other is ReminderSettings &&
        other.enabled == enabled &&
        other.minuteOfDay == minuteOfDay;
  }

  @override
  int get hashCode => Object.hash(enabled, minuteOfDay);
}
