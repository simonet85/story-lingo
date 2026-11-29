import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import '../../../core/prefs/prefs_keys.dart';
import '../domain/program_session.dart';

class ProgramRepository {
  ProgramRepository(this._prefs);

  final SharedPreferences _prefs;

  List<ProgramSession> load() {
    final raw = _prefs.get(PrefsKeys.programSessions);
    if (raw is! List) return const [];
    final byDayAndBook = <String, ProgramSession>{};
    for (final item in raw) {
      if (item is! String) continue;
      final Object? decoded;
      try {
        decoded = jsonDecode(item);
      } on FormatException {
        continue;
      }
      final session = ProgramSession.fromJson(decoded);
      if (session == null) continue;
      final key = '${session.bookId ?? ''}|${formatProgramDay(session.date)}';
      final existing = byDayAndBook[key];
      if (existing == null || session.minutes > existing.minutes) {
        byDayAndBook[key] = session;
      }
    }
    final sessions = byDayAndBook.values.toList()..sort(_compareSessions);
    return List.unmodifiable(sessions);
  }

  Future<void> save(List<ProgramSession> sessions) {
    final sorted = [...sessions]..sort(_compareSessions);
    return _prefs.setStringList(PrefsKeys.programSessions, [
      for (final session in sorted) jsonEncode(session.toJson()),
    ]);
  }
}

int _compareSessions(ProgramSession a, ProgramSession b) {
  final byDate = a.date.compareTo(b.date);
  if (byDate != 0) return byDate;
  return (a.bookId ?? '').compareTo(b.bookId ?? '');
}
