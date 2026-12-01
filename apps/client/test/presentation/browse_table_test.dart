import 'package:flutter_test/flutter_test.dart';
import 'package:memuki/presentation/browse/browse_table.dart';

void main() {
  const shown = [BrowseColumn.sortField, BrowseColumn.card, BrowseColumn.deck];
  const content = {'sortField': 100.0, 'card': 60.0, 'deck': 120.0};

  test('keeps content widths within each column\'s range', () {
    final w = fitColumns(shown, available: 500, content: content, chosen: {});
    // card is raised to its minimum; spare room widens the others in
    // proportion, and the sort field takes the rest.
    expect(w['card'], greaterThanOrEqualTo(BrowseColumn.card.minWidth));
    expect(w.values.fold(0.0, (a, b) => a + b), closeTo(500, 0.01));
  });

  test('caps the other columns on wide tables, leaving the rest to the sort '
      'field', () {
    final w = fitColumns(shown, available: 2000, content: content, chosen: {});
    expect(w['card'], BrowseColumn.card.maxWidth);
    expect(w['deck'], BrowseColumn.deck.maxWidth);
    expect(w['sortField'], 2000 - 220 - 260);
  });

  test('keeps chosen widths and shrinks on narrow tables', () {
    final wide = fitColumns(
      shown,
      available: 2000,
      content: content,
      chosen: {'deck': 150},
    );
    expect(wide['deck'], 150);
    final narrow = fitColumns(
      shown,
      available: 300,
      content: content,
      chosen: {},
    );
    expect(narrow['sortField'], BrowseColumn.minSortFieldWidth);
  });
}
