import 'package:flutter_test/flutter_test.dart';
import 'package:storylingo/features/content/domain/catalogue.dart';
import 'package:storylingo/features/library/application/start_book_provider.dart';
import 'package:storylingo/features/onboarding/domain/user_level.dart';

CatalogueBook _book(
  String id, {
  UserLevel level = UserLevel.a2,
  List<String> genres = const [],
}) {
  return CatalogueBook(
    id: id,
    title: id,
    titleFr: id,
    author: 'auteur',
    level: level,
    descriptionFr: 'description',
    packVersion: '1.0.0',
    chapterCount: 1,
    totalMinutes: 5,
    newWordCount: 1,
    isFree: true,
    manifestUrl: '/v1/books/$id',
    genres: genres,
  );
}

List<String> _ids(List<CatalogueBook> books) => [
  for (final book in books) book.id,
];

void main() {
  test('no book at all yields no selection', () {
    expect(
      selectStartBook(
        books: const [],
        level: UserLevel.b1,
        interests: const ['mystery', 'gothic'],
      ),
      isNull,
    );
  });

  test('exact level wins over lower and higher levels', () {
    final selected = selectStartBook(
      books: [
        _book('harder', level: UserLevel.b2),
        _book('exact', level: UserLevel.b1),
        _book('easier', level: UserLevel.a2),
      ],
      level: UserLevel.b1,
      interests: const [],
    );

    expect(selected!.id, 'exact');
  });

  test('closest lower level is used when nothing matches the level', () {
    final selected = selectStartBook(
      books: [
        _book('far', level: UserLevel.a2),
        _book('close', level: UserLevel.b1),
      ],
      level: UserLevel.b2,
      interests: const [],
    );

    expect(selected!.id, 'close');
  });

  test('shared genres break ties before catalogue order', () {
    final selected = selectStartBook(
      books: [
        _book('generic', level: UserLevel.b1),
        _book('mystery', level: UserLevel.b1, genres: ['mystery']),
        _book('both', level: UserLevel.b1, genres: ['mystery', 'gothic']),
      ],
      level: UserLevel.b1,
      interests: const ['gothic', 'mystery'],
    );

    expect(selected!.id, 'both');
  });

  test('catalogue order breaks remaining ties', () {
    final selected = selectStartBook(
      books: [
        _book('first', level: UserLevel.b1),
        _book('second', level: UserLevel.b1),
      ],
      level: UserLevel.b1,
      interests: const [],
    );

    expect(selected!.id, 'first');
  });

  test('the pilot remains the fallback for a harder level', () {
    final selected = selectStartBook(
      books: [_book('sleepy-hollow')],
      level: UserLevel.b2,
      interests: const ['mystery', 'gothic'],
    );

    expect(selected!.id, 'sleepy-hollow');
  });

  test('for-you order keeps every book and ranks by rule', () {
    final ordered = booksForYou(
      books: [
        _book('higher', level: UserLevel.b2),
        _book('farLower', level: UserLevel.a2),
        _book('close', level: UserLevel.b1, genres: ['mystery']),
        _book('exact', level: UserLevel.b1, genres: ['gothic']),
      ],
      level: UserLevel.b1,
      interests: const ['gothic'],
    );

    expect(_ids(ordered), ['exact', 'close', 'farLower', 'higher']);
  });

  test('an empty interests list still returns the whole catalogue', () {
    final books = [
      _book('a', level: UserLevel.b2, genres: ['mystery']),
      _book('b', level: UserLevel.a2, genres: ['gothic']),
    ];

    final ordered = booksForYou(
      books: books,
      level: UserLevel.a2,
      interests: const [],
    );

    expect(ordered, hasLength(books.length));
    expect(_ids(ordered), ['b', 'a']);
  });
}
