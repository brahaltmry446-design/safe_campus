import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:safe_campus/my_reports_screen.dart';
import 'salamtak_reports_design_test.dart' show showPage, demoReport;

void main() {
  testWidgets('details use shared campus identity, actual long history and visible close', (tester) async {
    await showPage(tester, MyReportsScreen(
      snapshot: [{
        ...demoReport('long', 'وصف خطر طويل جداً داخل الحرم الجامعي', 'Resolved'),
        'statusHistory': List.generate(12, (i) => {
          'StatusName': i == 11 ? 'Resolved' : 'In Progress',
          'UpdatedAt': '2026-12-${(i + 1).toString().padLeft(2, '0')}T08:00:00Z',
        }),
      }],
    ), width: 320, scale: 1.3);
    await tester.tap(find.byKey(const ValueKey('report_card_#long')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('student_report_details_sheet')), findsOneWidget);
    expect(find.text('تفاصيل البلاغ'), findsOneWidget);
    expect(find.text('مراحل متابعة البلاغ'), findsOneWidget);
    expect(find.text('جاري المعالجة'), findsWidgets);
    expect(find.byKey(const ValueKey('student_report_details_close')).hitTestable(), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('student_report_details_close')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('student_report_details_sheet')), findsNothing);
    expect(tester.takeException(), isNull);
  });
}
