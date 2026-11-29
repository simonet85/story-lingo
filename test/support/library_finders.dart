import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:storylingo/features/library/presentation/catalogue_book_card.dart';

/// The Sleepy Hollow card, used to disambiguate its call to action from the
/// other books rendered in the unified library grid.
Finder pilotBookCard() =>
    find.widgetWithText(CatalogueBookCard, 'The Legend of Sleepy Hollow');

Finder pilotChapterCta(String label) =>
    find.descendant(of: pilotBookCard(), matching: find.text(label));

/// Scrolls the grid until the pilot card is visible, then opens its chapter.
Future<void> tapPilotChapterCta(WidgetTester tester, String label) async {
  final cta = pilotChapterCta(label);
  await tester.scrollUntilVisible(
    cta,
    200,
    scrollable: find.byType(Scrollable).first,
  );
  await tester.ensureVisible(cta);
  await tester.pumpAndSettle();
  await tester.tap(cta);
  await tester.pumpAndSettle();
}
