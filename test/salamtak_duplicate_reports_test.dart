import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:safe_campus/my_reports_screen.dart';
import 'package:safe_campus/supervisor_dashboard_screen.dart';
import 'package:safe_campus/staff_dashboard_screen.dart';
import 'package:safe_campus/widgets/repair_rating_panel.dart';
import 'salamtak_reports_design_test.dart' show demoReport, showPage;

Map<String, dynamic> root({bool linked = true}) => {
  ...demoReport('root', 'تسرب مياه من سقف المختبر قرب الباب', 'Pending'),
  'student': {'StudentID': 'a', 'FullName': 'طالب أول'},
  'duplicateReports': [
    if (linked)
      {
        'ReportID': 'child',
        'ProblemDescription': 'يوجد تسريب مياه من سقف المختبر قرب الباب',
        'student': {'StudentID': 'b', 'FullName': 'طالب ثان'},
        'SubmissionDate': '2026-12-31T10:00:00Z',
        'DuplicateMatchMethod': 'GEMINI',
        'photos': [],
      },
  ],
};

void main() {
  test('Report-level floor and room override a generic catalog location', () {
    final data = {
      ...root(),
      'FloorLevel': 'الطابق الثاني',
      'RoomOrDetails': 'مختبر 301',
      'location': {
        'BuildingName': 'كلية تكنولوجيا المعلومات',
        'FloorLevel': 'غير محدد',
        'RoomOrDetails': 'موقع عام',
      },
    };
    final supervisor = SupervisorReport.fromApiJson(data);
    final student = ReportItem.fromJson(data);
    final staff = StaffReport.fromApiJson({
      'TaskID': 'catalog-task',
      'TaskStatus': 'Assigned',
      'report': data,
    });
    for (final label in [supervisor.locationAr, student.locationAr, staff.locationAr]) {
      expect(label, contains('الطابق الثاني'));
      expect(label, contains('مختبر 301'));
      expect(label, isNot(contains('موقع عام')));
    }
  });


  test('Supervisor counts submits, student retains own ID and linked flag', () {
    final report = SupervisorReport.fromApiJson(root());
    expect(report.submissionCount, 2);
    expect(report.linkedReports.single['ReportID'], 'child');
    expect(SupervisorReport.fromApiJson(root(linked: false)).submissionCount, 1);
    final student = ReportItem.fromJson({
      ...demoReport('child', 'تسرب مياه', 'Resolved'),
      'isGroupedDuplicate': true,
    });
    expect(student.id, '#child');
    expect(student.isGroupedDuplicate, true);
    expect(student.status, 'resolved');
  });

  testWidgets('Supervisor can review and separate a linked report', (tester) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(390, 920);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetPhysicalSize);
    var separated = false;
    await tester.pumpWidget(MaterialApp(home: SupervisorDashboardScreen(
      userName: 'مشرف',
      supervisorId: 'supervisor-test',
      loadWorkers: () async => [],
      loadReports: () async => [
        root(linked: !separated),
        if (separated) demoReport('child', 'تسرب مياه مستقل', 'Pending'),
      ],
      separateLinkedReport: (primary, child) async {
        expect(primary, 'root');
        expect(child, 'child');
        separated = true;
      },
    )));
    await tester.pumpAndSettle();
    expect(find.text('2 بلاغات عن نفس المشكلة'), findsOneWidget);
    expect(find.byKey(const ValueKey('supervisor_report_child')), findsNothing);
    final details = find.byKey(const ValueKey('supervisor_details_root'));
    await tester.ensureVisible(details);
    await tester.tap(details);
    await tester.pumpAndSettle();
    final linked = find.byKey(const ValueKey('linked_report_child'));
    await tester.ensureVisible(linked);
    await tester.pumpAndSettle();
    await tester.tap(linked);
    await tester.pumpAndSettle();
    final separate = find.byKey(const ValueKey('separate_linked_child'));
    await tester.ensureVisible(separate);
    await tester.pumpAndSettle();
    await tester.tap(separate);
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('confirm_separate_report')), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('confirm_separate_report')));
    await tester.pumpAndSettle();
    expect(separated, true);
    expect(find.text('2 بلاغات عن نفس المشكلة'), findsNothing);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('Linked student sees own submission and shared status, without a second rating', (tester) async {
    await showPage(tester, MyReportsScreen(snapshot: [{
      ...demoReport('child', 'تسرب مياه من سقف المختبر', 'Resolved'),
      'isGroupedDuplicate': true,
    }]), width: 320);
    expect(find.byKey(const ValueKey('student_grouped_#child')), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('report_card_#child')));
    await tester.pumpAndSettle();
    expect(find.text('مرتبط بمشكلة قائمة'), findsOneWidget);
    expect(find.byType(RepairRatingPanel), findsNothing);
    expect(tester.takeException(), isNull);
  });
}
