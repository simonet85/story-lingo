import 'dart:math' as math;

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../library/application/start_book_provider.dart';
import '../../vocabulary/presentation/srs_provider.dart';
import '../data/program_repository.dart';
import '../domain/program_progress.dart';
import '../domain/program_session.dart';

final programRepositoryProvider = Provider<ProgramRepository>(
  (ref) => throw UnimplementedError(
    'programRepositoryProvider must be overridden at app start',
  ),
);

final programProvider =
    NotifierProvider<ProgramController, List<ProgramSession>>(
      ProgramController.new,
    );

final programProgressProvider = Provider<ProgramProgress>((ref) {
  final now = ref.read(nowProvider)();
  return computeProgramProgress(
    ref.watch(programProvider),
    now: now,
    bookId: ref.watch(startBookProvider)?.id,
  );
});

final programProgressForBookProvider = Provider.family<ProgramProgress, String>(
  (ref, bookId) {
    final now = ref.read(nowProvider)();
    return computeProgramProgress(
      ref.watch(programProvider),
      now: now,
      bookId: bookId,
    );
  },
);

/// Stamps the sessions written before the per-book program with the active
/// book, once, then persists the result.
final programLegacyMigrationProvider = FutureProvider<void>((ref) async {
  final activeBook = ref.watch(startBookProvider);
  if (activeBook == null) return;
  final sessions = ref.read(programProvider);
  if (!sessions.any((session) => session.bookId == null)) return;
  await ref.read(programProvider.notifier).adoptLegacySessions(activeBook.id);
});

class ProgramController extends Notifier<List<ProgramSession>> {
  @override
  List<ProgramSession> build() => ref.watch(programRepositoryProvider).load();

  Future<ProgramSession> recordSession({
    required DateTime at,
    required int elapsedSeconds,
    required String bookId,
  }) async {
    final date = startOfLocalDay(at);
    final minutes = math.max(1, math.min(240, (elapsedSeconds / 60).ceil()));

    final next = [...state];
    final index = next.indexWhere(
      (session) =>
          session.bookId == bookId && isSameLocalDay(session.date, date),
    );
    final ProgramSession session;
    if (index >= 0) {
      session = ProgramSession(
        date: date,
        minutes: math.max(next[index].minutes, minutes),
        bookId: bookId,
        updatedAt: at,
      );
      next[index] = session;
    } else {
      session = ProgramSession(
        date: date,
        minutes: minutes,
        bookId: bookId,
        updatedAt: at,
      );
      next.add(session);
    }
    next.sort(_compareSessions);

    await ref.read(programRepositoryProvider).save(next);
    state = List.unmodifiable(next);
    return session;
  }

  Future<void> adoptLegacySessions(String bookId) async {
    if (!state.any((session) => session.bookId == null)) return;
    final next = [
      for (final session in state)
        session.bookId == null ? session.copyWith(bookId: bookId) : session,
    ]..sort(_compareSessions);
    await ref.read(programRepositoryProvider).save(next);
    state = List.unmodifiable(next);
  }
}

int _compareSessions(ProgramSession a, ProgramSession b) {
  final byDate = a.date.compareTo(b.date);
  if (byDate != 0) return byDate;
  return (a.bookId ?? '').compareTo(b.bookId ?? '');
}
