import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sayuri/core/widgets/common.dart';

void main() {
  testWidgets('MarqueeText does not scroll when text fits', (tester) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: SizedBox(
            width: 300,
            child: MarqueeText('Short Title'),
          ),
        ),
      ),
    );
    await tester.pump();

    expect(find.text('Short Title'), findsOneWidget);
    expect(find.byType(ShaderMask), findsNothing);
  });

  testWidgets('MarqueeText scrolls horizontally when text overflows',
      (tester) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: SizedBox(
            width: 120,
            child: MarqueeText(
              'A Very Long Song Title That Overflows The Container Width',
              pauseDuration: Duration(milliseconds: 200),
              velocity: 60,
            ),
          ),
        ),
      ),
    );
    await tester.pump();

    expect(find.byType(ShaderMask), findsOneWidget);
    final scroller = tester.widget<SingleChildScrollView>(
      find.descendant(
        of: find.byType(MarqueeText),
        matching: find.byType(SingleChildScrollView),
      ),
    );
    expect(scroller.controller?.offset, 0.0);

    // Advance past the initial pause and into the scroll animation.
    await tester.pump(const Duration(milliseconds: 250));
    await tester.pump(const Duration(milliseconds: 500));

    expect(scroller.controller?.offset, greaterThan(0.0));
  });
}
