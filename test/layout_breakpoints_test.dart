import 'package:flutter_test/flutter_test.dart';
import 'package:sayuri/core/layout/breakpoints.dart';

void main() {
  group('tablet/wide breakpoints (G49)', () {
    test('Oto-style sw600dp or a 720 dp window switches to the wide layout', () {
      expect(isTabletOrWideSize(shortestSide: 600, width: 600), isTrue);
      expect(isTabletOrWideSize(shortestSide: 420, width: 720), isTrue);
      expect(isTabletOrWideSize(shortestSide: 599, width: 719), isFalse);
    });

    test('grids widen to 3–5 columns on tablets but keep a list a list', () {
      expect(
        gridColumnsFor(baseColumns: 2, shortestSide: 600, width: 600),
        3,
      );
      expect(
        gridColumnsFor(baseColumns: 4, shortestSide: 800, width: 800),
        4,
      );
      expect(
        gridColumnsFor(baseColumns: 1, shortestSide: 800, width: 800),
        1,
      );
      expect(
        gridColumnsFor(baseColumns: 4, shortestSide: 400, width: 400),
        4,
      );
    });
  });
}
