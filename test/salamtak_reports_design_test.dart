import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:safe_campus/my_reports_screen.dart';
import 'package:safe_campus/screens/salamtak_login_screen.dart';
import 'package:safe_campus/widgets/campus_design.dart';

Map<String, dynamic> demoReport(String id, String title, String status) => {
  'ReportID': id,
  'ProblemDescription': title,
  'CurrentStatus': status,
  'RiskLevel': 'Medium',
  'SubmissionDate': '2026-12-28T11:00:00Z',
  'category': {'CategoryName': 'مختبرات'},
  'location': {
    'BuildingName': 'كلية تكنولوجيا المعلومات',
    'FloorLevel': 'الطابق الأول',
    'RoomOrDetails': 'B2',
  },
};

Future<void> showPage(
  WidgetTester tester,
  Widget page, {
  double width = 390,
  double scale = 1,
}) async {
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = Size(width, 720);
  addTearDown(tester.view.resetDevicePixelRatio);
  addTearDown(tester.view.resetPhysicalSize);
  await tester.pumpWidget(
    MaterialApp(
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context).copyWith(
          textScaler: TextScaler.linear(scale),
          disableAnimations: true,
        ),
        child: Directionality(textDirection: TextDirection.rtl, child: child!),
      ),
      home: page,
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('Filters use real loaded statuses and do not refetch catalog', (
    tester,
  ) async {
    var calls = 0;
    await showPage(
      tester,
      MyReportsScreen(
        studentId: 'sample-student',
        loadReports: ({String? studentId, String? status}) async {
          calls++;
          expect(studentId, 'sample-student');
          expect(status, isNull);
          return [
            demoReport('one', 'بلاغ أول', 'Pending'),
            demoReport('two', 'بلاغ ثان', 'In Progress'),
            demoReport('three', 'بلاغ ثالث', 'Resolved'),
          ];
        },
      ),
      width: 320,
      scale: 1.25,
    );
    expect(find.text('بلاغ أول'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('report_filter_pending')));
    await tester.pumpAndSettle();
    expect(find.text('بلاغ أول'), findsOneWidget);
    expect(find.text('بلاغ ثان'), findsNothing);
    await tester.tap(find.byKey(const ValueKey('report_filter_in_progress')));
    await tester.pumpAndSettle();
    expect(find.text('بلاغ ثان'), findsOneWidget);
    expect(find.text('بلاغ أول'), findsNothing);
    await tester.tap(find.byKey(const ValueKey('report_filter_resolved')));
    await tester.pumpAndSettle();
    expect(find.text('بلاغ ثالث'), findsOneWidget);
    expect(calls, 1);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Report cards still open full report details', (tester) async {
    await showPage(
      tester,
      MyReportsScreen(
        loadReports: ({String? studentId, String? status}) async => [
          demoReport(
            'REP-00001-very-long-identifier',
            'تسرب مادة خطيرة داخل المختبر',
            'Pending',
          ),
        ],
      ),
      width: 320,
      scale: 1.3,
    );
    await tester.tap(
      find.byKey(const ValueKey('report_card_#REP-00001-very-long-identifier')),
    );
    await tester.pumpAndSettle();
    expect(find.text('الفئة: '), findsOneWidget);
    expect(find.text('تاريخ الإرسال: '), findsOneWidget);
    expect(find.text('إغلاق'), findsOneWidget);
    await tester.tap(find.text('إغلاق'));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });

  testWidgets('Empty results have a full-width footer at viewport bottom', (
    tester,
  ) async {
    await showPage(
      tester,
      MyReportsScreen(
        loadReports: ({String? studentId, String? status}) async => [],
      ),
    );
    expect(find.text('لا توجد بلاغات في هذا القسم'), findsOneWidget);
    final footer = tester.getRect(find.byType(CampusFooter));
    expect(footer.left, closeTo(0, .01));
    expect(footer.right, closeTo(390, .01));
    expect(footer.bottom, closeTo(720, .01));
    expect(tester.takeException(), isNull);
  });

  testWidgets('Failed load has a working retry', (tester) async {
    var calls = 0;
    await showPage(
      tester,
      MyReportsScreen(
        loadReports: ({String? studentId, String? status}) async {
          calls++;
          if (calls == 1) throw Exception('offline');
          return [demoReport('one', 'بلاغ محمّل', 'Pending')];
        },
      ),
    );
    await tester.tap(find.text('إعادة المحاولة'));
    await tester.pumpAndSettle();
    expect(calls, 2);
    expect(find.text('بلاغ محمّل'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Long list reaches full-width footer without covering cards', (
    tester,
  ) async {
    await showPage(
      tester,
      MyReportsScreen(
        loadReports: ({String? studentId, String? status}) async =>
            List.generate(
              18,
              (i) => demoReport('report-$i', 'بلاغ رقم $i', 'Pending'),
            ),
      ),
    );
    final scrollable = find.byType(Scrollable);
    await tester.scrollUntilVisible(
      find.byType(CampusFooter),
      300,
      scrollable: scrollable,
      maxScrolls: 40,
    );
    final position = tester.state<ScrollableState>(scrollable).position;
    position.jumpTo(position.maxScrollExtent);
    await tester.pumpAndSettle();
    final footer = tester.getRect(find.byType(CampusFooter));
    expect(footer.left, closeTo(0, .01));
    expect(footer.right, closeTo(390, .01));
    expect(footer.bottom, closeTo(720, .01));
    final lastCard = tester.getRect(
      find.byKey(const ValueKey('report_card_#report-17')),
    );
    expect(lastCard.bottom, lessThanOrEqualTo(footer.top));
    expect(tester.takeException(), isNull);
  });

  testWidgets('Login uses the identical responsive landscape footer', (
    tester,
  ) async {
    await showPage(
      tester,
      EnhancedLoginScreen(isArabic: true, onToggleLanguage: () {}),
      width: 320,
    );
    final scrollable = find.byType(Scrollable);
    final scroll = find.descendant(
      of: find.byType(CampusPageScroll),
      matching: find.byType(CustomScrollView),
    );
    expect(scroll, findsOneWidget);
    final footer = find.byType(CampusFooter);
    await tester.scrollUntilVisible(
      footer,
      200,
      scrollable: find.descendant(of: scroll, matching: scrollable).first,
    );
    await tester.pumpAndSettle();
    final viewportScrollable = find
        .descendant(of: scroll, matching: scrollable)
        .first;
    final pos = tester.state<ScrollableState>(viewportScrollable).position;
    pos.jumpTo(pos.maxScrollExtent);
    await tester.pumpAndSettle();
    final rect = tester.getRect(footer);
    expect(rect.left, closeTo(0, .01));
    expect(rect.right, closeTo(320, .01));
    expect(rect.bottom, closeTo(720, .01));
    expect(tester.takeException(), isNull);
  });
}
