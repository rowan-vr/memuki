import 'package:flutter_test/flutter_test.dart';
import 'package:memuki/presentation/browse/browse_table.dart';

void main() {
  const shown = [BrowseColumn.sortField, BrowseColumn.card, BrowseColumn.deck];
  const content = {'sortField': 300.0, 'card': 60.0, 'deck': 120.0};

  test('keeps metadata columns at their content width, within range', () {
    final w = fitColumns(shown, available: 1000, content: content, chosen: {});
    expect(w['card'], BrowseColumn.card.minWidth);
    expect(w['deck'], 120);
    expect(w['sortField'], 1000 - BrowseColumn.card.minWidth - 120);
  });

  test('shares spare room among text columns by their content', () {
    final field = FieldColumnFake();
    final w = fitColumns(
      [BrowseColumn.sortField, field, BrowseColumn.deck],
      available: 1000,
      content: {'sortField': 160, field.id: 320, 'deck': 120},
      chosen: {},
    );
    // (320 + 160) / (160 + 160)
    expect(w[field.id]! / w['sortField']!, closeTo(1.5, 0.01));
    expect(w.values.fold(0.0, (a, b) => a + b), closeTo(1000, 0.01));
  });

  test('keeps chosen widths, overflowing rather than squeezing them', () {
    final w = fitColumns(
      shown,
      available: 400,
      content: content,
      chosen: {'deck': 300},
    );
    expect(w['deck'], 300);
    expect(w['sortField'], BrowseColumn.sortField.minWidth);
    expect(w.values.fold(0.0, (a, b) => a + b), greaterThan(400));
  });
}

/// A flexible text column, as a note type's field is.
class FieldColumnFake implements TableColumn {
  @override
  String get id => 'field:back';
  @override
  double get minWidth => 120;
  @override
  double get maxWidth => 480;
  @override
  bool get end => false;
  @override
  bool get flexible => true;
  @override
  String label(_) => 'Back';
}
