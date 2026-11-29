import 'dart:math' as math;

import 'program_session.dart';

const int programLength = 28;

class ProgramProgress {
  const ProgramProgress({
    required this.daysCompleted,
    required this.currentDay,
    required this.doneToday,
    required this.streak,
    required this.shieldAvailable,
    required this.bestStreak,
    required this.totalMinutes,
    required this.totalSessions,
  });

  final int daysCompleted;
  final int currentDay;
  final bool doneToday;
  final int streak;
  final bool shieldAvailable;
  final int bestStreak;
  final int totalMinutes;
  final int totalSessions;

  bool get programComplete => daysCompleted >= programLength;
}

/// Day progression of [bookId] (the whole programme when null); streak and
/// minutes stay global so reading another book keeps the habit alive.
ProgramProgress computeProgramProgress(
  List<ProgramSession> sessions, {
  required DateTime now,
  String? bookId,
}) {
  final bookSessions = bookId == null
      ? sessions
      : sessions.where((session) => session.bookId == bookId).toList();
  final today = startOfLocalDay(now);
  final days = <DateTime>{
    for (final session in bookSessions) startOfLocalDay(session.date),
  }.toList()..sort();

  final allDays = <DateTime>{
    for (final session in sessions) startOfLocalDay(session.date),
  }.toList()..sort();

  final doneToday = days.any((day) => isSameLocalDay(day, today));
  final daysCompleted = math.min(days.length, programLength);
  final bestStreak = _bestStreak(allDays);
  final streak = _currentStreak(allDays, today);

  final programComplete = daysCompleted >= programLength;
  final currentDay = programComplete
      ? programLength
      : doneToday
      ? math.max(daysCompleted, 1)
      : math.min(daysCompleted + 1, programLength);

  return ProgramProgress(
    daysCompleted: daysCompleted,
    currentDay: currentDay,
    doneToday: doneToday,
    streak: streak.streak,
    shieldAvailable: streak.shieldAvailable,
    bestStreak: bestStreak,
    totalMinutes: sessions.fold(0, (sum, session) => sum + session.minutes),
    totalSessions: sessions.length,
  );
}

({int streak, bool shieldAvailable}) _currentStreak(
  List<DateTime> days,
  DateTime today,
) {
  var streak = 0;
  var shieldAvailable = true;
  if (days.isEmpty) return (streak: streak, shieldAvailable: shieldAvailable);
  final gap = daysBetweenLocalDays(days.last, today);
  final alive = gap <= 1;
  final shielded = gap == 2;
  if (!alive && !shielded) {
    return (streak: streak, shieldAvailable: shieldAvailable);
  }
  streak = 1;
  shieldAvailable = !shielded;
  for (var i = days.length - 1; i > 0; i--) {
    final diff = daysBetweenLocalDays(days[i - 1], days[i]);
    if (diff == 1) {
      streak++;
    } else if (diff == 2 && shieldAvailable) {
      shieldAvailable = false;
      streak++;
    } else {
      break;
    }
  }
  return (streak: streak, shieldAvailable: shieldAvailable);
}

int _bestStreak(List<DateTime> days) {
  if (days.isEmpty) return 0;
  var best = 1;
  var run = 1;
  var shieldAvailable = true;
  for (var i = 1; i < days.length; i++) {
    final diff = daysBetweenLocalDays(days[i - 1], days[i]);
    if (diff == 1) {
      run++;
    } else if (diff == 2 && shieldAvailable) {
      shieldAvailable = false;
      run++;
    } else {
      run = 1;
      shieldAvailable = true;
    }
    best = math.max(best, run);
  }
  return best;
}
