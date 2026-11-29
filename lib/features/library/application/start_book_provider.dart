import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/prefs/user_prefs_provider.dart';
import '../../billing/application/book_access_provider.dart';
import '../../content/data/content_repository.dart';
import '../../content/domain/book_manifest.dart';
import '../../content/domain/catalogue.dart';
import '../../onboarding/domain/user_level.dart';
import 'active_book_provider.dart';

/// Book currently followed on “Aujourd'hui”: the explicit choice when it is
/// still in the catalogue, otherwise the ranked recommendation.
final startBookProvider = Provider<CatalogueBook?>((ref) {
  final catalogue = ref.watch(catalogueProvider).value;
  if (catalogue == null) return null;
  final activeId = ref.watch(activeBookIdProvider);
  if (activeId != null) {
    for (final book in catalogue.books) {
      if (book.id == activeId) return book;
    }
  }
  final prefs = ref.watch(userPrefsProvider);
  return selectStartBook(
    books: catalogue.books,
    level: prefs.level,
    interests: prefs.interests,
  );
});

enum TodayBookStatus { ready, notInstalled, locked }

/// Resolution of the active book for the Today screen: its manifest when it
/// can be read offline, or the reason it cannot yet be opened.
class TodayBook {
  const TodayBook({required this.book, required this.status, this.manifest});

  final CatalogueBook book;
  final TodayBookStatus status;
  final BookManifest? manifest;
}

final todayBookProvider = FutureProvider<TodayBook?>((ref) async {
  final selected = ref.watch(startBookProvider);
  if (selected == null) return null;
  final installed = await ref.watch(installedManifestsProvider.future);
  final downloaded = installed[selected.id];
  if (downloaded != null) {
    return TodayBook(
      book: selected,
      status: TodayBookStatus.ready,
      manifest: downloaded,
    );
  }
  final embedded = await ref.watch(embeddedManifestsProvider.future);
  for (final manifest in embedded) {
    if (manifest.id == selected.id) {
      return TodayBook(
        book: selected,
        status: TodayBookStatus.ready,
        manifest: manifest,
      );
    }
  }
  if (ref.watch(bookAccessProvider(selected.id)) == BookAccess.locked) {
    return TodayBook(book: selected, status: TodayBookStatus.locked);
  }
  return TodayBook(book: selected, status: TodayBookStatus.notInstalled);
});

/// Manifest of the active book once it is readable on this device; null when
/// it must first be downloaded or unlocked.
final todayManifestProvider = FutureProvider<BookManifest?>((ref) async {
  final today = await ref.watch(todayBookProvider.future);
  return today?.manifest;
});

CatalogueBook? selectStartBook({
  required List<CatalogueBook> books,
  required UserLevel level,
  required List<String> interests,
}) {
  if (books.isEmpty) return null;
  return booksForYou(books: books, level: level, interests: interests).first;
}

/// Stable “for you” ordering; the input order breaks every tie.
List<CatalogueBook> booksForYou({
  required List<CatalogueBook> books,
  required UserLevel level,
  required List<String> interests,
}) {
  final indexed = books.indexed.toList(growable: false);
  indexed.sort((a, b) {
    final byLevel = _levelRank(a.$2, level).compareTo(_levelRank(b.$2, level));
    if (byLevel != 0) return byLevel;
    final byGenres = _commonGenres(
      b.$2,
      interests,
    ).compareTo(_commonGenres(a.$2, interests));
    if (byGenres != 0) return byGenres;
    return a.$1.compareTo(b.$1);
  });
  return [for (final (_, book) in indexed) book];
}

int _levelRank(CatalogueBook book, UserLevel level) {
  final delta = book.level.index - level.index;
  if (delta == 0) return 0;
  // Any book at or below the level comes before a harder one; the closest
  // lower level leads.
  if (delta < 0) return -delta;
  return 10 + delta;
}

int _commonGenres(CatalogueBook book, List<String> interests) {
  if (interests.isEmpty || book.genres.isEmpty) return 0;
  final selected = interests.toSet();
  return book.genres.where(selected.contains).length;
}
