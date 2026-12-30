import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:safe_campus/widgets/campus_design.dart';

Future<void> showPage(
  WidgetTester tester,
  Widget page, {
  double width = 390,
  TextDirection direction = TextDirection.rtl,
}) async {
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = Size(width, 700);
  addTearDown(tester.view.resetDevicePixelRatio);
  addTearDown(tester.view.resetPhysicalSize);
  await tester.pumpWidget(
    MaterialApp(
      home: Directionality(textDirection: direction, child: page),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('Shield stays square inside a tall narrow slot', (tester) async {
    await showPage(
      tester,
      const Scaffold(
        body: Center(
          child: SizedBox(
            width: 40,
            height: 105,
            child: CampusEmblem(size: 40),
          ),
        ),
      ),
    );
    final paint = find.descendant(
      of: find.byType(CampusEmblem),
      matching: find.byType(CustomPaint),
    );
    expect(paint, findsOneWidget);
    expect(tester.getSize(paint), const Size(40, 40));
    expect(tester.takeException(), isNull);
  });

  for (final direction in [TextDirection.rtl, TextDirection.ltr]) {
    testWidgets('App bar shield remains square in $direction', (tester) async {
      await showPage(
        tester,
        Builder(
          builder: (context) => Scaffold(
            appBar: campusAppBar(
              context,
              title: direction == TextDirection.rtl
                  ? 'الطوارئ وإرشادات السلامة'
                  : 'Emergency & Safety Guide',
              isArabic: direction == TextDirection.rtl,
              illustrated: true,
            ),
          ),
        ),
        direction: direction,
        width: 320,
      );
      final paint = find.descendant(
        of: find.byType(CampusEmblem),
        matching: find.byType(CustomPaint),
      );
      final rect = tester.getRect(paint);
      expect(rect.size, const Size(40, 40));
      final appBar = tester.getRect(find.byType(AppBar));
      expect(rect.top, greaterThanOrEqualTo(appBar.top));
      expect(rect.bottom, lessThan(appBar.bottom));
      expect(tester.takeException(), isNull);
    });
  }

  for (final width in [320.0, 390.0, 800.0]) {
    testWidgets('Short page footer reaches the edges at $width', (tester) async {
      await showPage(
        tester,
        const Scaffold(
          backgroundColor: campusBg,
          body: CampusPageScroll(
            padding: EdgeInsets.all(12),
            child: SizedBox(height: 100),
          ),
        ),
        width: width,
      );
      final rect = tester.getRect(find.byType(CampusFooter));
      expect(rect.left, closeTo(0, 0.01));
      expect(rect.right, closeTo(width, 0.01));
      expect(rect.bottom, closeTo(700, 0.01));
      expect(tester.takeException(), isNull);
    });

    testWidgets('Long page footer is full width after scrolling at $width', (
      tester,
    ) async {
      await showPage(
        tester,
        const Scaffold(
          backgroundColor: campusBg,
          body: CampusPageScroll(
            padding: EdgeInsets.all(12),
            child: SizedBox(height: 900),
          ),
        ),
        width: width,
      );
      final position = tester
          .state<ScrollableState>(find.byType(Scrollable))
          .position;
      expect(position.maxScrollExtent, greaterThan(0));
      position.jumpTo(position.maxScrollExtent);
      await tester.pumpAndSettle();
      final rect = tester.getRect(find.byType(CampusFooter));
      expect(rect.left, closeTo(0, 0.01));
      expect(rect.right, closeTo(width, 0.01));
      expect(rect.bottom, closeTo(700, 0.01));
      expect(tester.takeException(), isNull);
    });
  }
}
