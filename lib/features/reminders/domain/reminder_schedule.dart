import 'reminder_settings.dart';

/// One occurrence at a time: today when still ahead and the day is open,
/// otherwise tomorrow at the same wall-clock time.
DateTime nextReminderAt(
  ReminderSettings settings,
  DateTime now, {
  required bool doneToday,
}) {
  final hour = settings.minuteOfDay ~/ 60;
  final minute = settings.minuteOfDay % 60;
  final today = DateTime(now.year, now.month, now.day, hour, minute);
  if (!doneToday && today.isAfter(now)) return today;
  return DateTime(now.year, now.month, now.day + 1, hour, minute);
}
