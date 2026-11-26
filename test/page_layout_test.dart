import 'package:flutter_test/flutter_test.dart';
import 'package:zari/widgets/page_layout.dart';

void main() {
  test('AutoGrid balances rows instead of leaving a lone tile', () {
    // 7 tiles: 5 fit -> 2 rows -> 4 per row (4 + 3), not 5 + 2.
    expect(AutoGrid.columnsFor(7, 5 * 170 + 4 * 12, 170, 12), 4);
    expect(AutoGrid.columnsFor(7, 3000, 170, 12), 7);   // all in one row
    expect(AutoGrid.columnsFor(7, 100, 170, 12), 1);    // narrower than one tile
    expect(AutoGrid.columnsFor(6, 4 * 170 + 3 * 12, 170, 12), 3); // 3 + 3
  });
}
