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
  testWidgets('University crest keeps its aspect ratio inside a tall narrow slot', (tester) async {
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
    final logo = find.descendant(
      of: find.byType(CampusEmblem),
      matching: find.byKey(const ValueKey('campus_university_logo')),
    );
    expect(logo, findsOneWidget);
    final size = tester.getSize(logo);
    expect(size.height, closeTo(40, .01));
    expect(size.width, closeTo(40 * 1093 / 1207, .01));
    expect(tester.widget<Image>(logo).fit, BoxFit.contain);
    expect(tester.takeException(), isNull);
  });

  for (final direction in [TextDirection.rtl, TextDirection.ltr]) {
    testWidgets('App bar crest retains its proportions in $direction', (tester) async {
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
      final logo = find.descendant(
        of: find.byType(CampusEmblem),
        matching: find.byKey(const ValueKey('campus_university_logo')),
      );
      expect(logo, findsOneWidget);
      final rect = tester.getRect(logo);
      expect(rect.height, closeTo(40, .01));
      expect(rect.width, closeTo(40 * 1093 / 1207, .01));
      expect(tester.widget<Image>(logo).fit, BoxFit.contain);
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
