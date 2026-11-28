import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/prefs/user_prefs_provider.dart';
import '../../content/data/content_repository.dart';
import '../../content/domain/book_manifest.dart';
import '../../content/domain/catalogue.dart';
import '../../onboarding/domain/user_level.dart';

/// First book proposed by the program: exact level first, then the closest
/// lower level, then shared genres, then catalogue order. Never hides a book:
/// when nothing matches, catalogue order stands and the pilot remains the
/// fallback because it is part of the catalogue.
final startBookProvider = Provider<CatalogueBook?>((ref) {
  final catalogue = ref.watch(catalogueProvider).value;
  if (catalogue == null) return null;
  final prefs = ref.watch(userPrefsProvider);
  return selectStartBook(
    books: catalogue.books,
    level: prefs.level,
    interests: prefs.interests,
  );
});

/// Manifest read by “Aujourd'hui”: the selected book when it is available
/// offline, otherwise the pilot.
final todayManifestProvider = FutureProvider<BookManifest>((ref) async {
  final pilot = await ref.watch(pilotBookProvider.future);
  final selected = ref.watch(startBookProvider);
  if (selected == null || selected.id == pilot.id) return pilot;
  final installed = await ref.watch(installedManifestsProvider.future);
  return installed[selected.id] ?? pilot;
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
