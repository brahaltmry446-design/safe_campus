import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:safe_campus/staff_dashboard_screen.dart';
import 'package:safe_campus/supervisor_dashboard_screen.dart';

void main() {
  test('Only assigned or reassigned tasks may edit their assignment', () {
    for (final status in [
      'Assigned', 'Reassigned', 'In Progress', 'Completed', 'Verified',
    ]) {
      final report = SupervisorReport.fromApiJson({
        'ReportID': 'merge-test',
        'CurrentStatus': 'Pending',
        'ProblemDescription': 'Merge test',
        'maintenanceTasks': [
          {
            'TaskID': 'task-test',
            'EmployeeID': 'tech-test',
            'TaskStatus': status,
          },
        ],
      });
      expect(report.taskId, 'task-test');
      expect(report.canEditAssignment,
          status == 'Assigned' || status == 'Reassigned',
          reason: status);
    }
  });

  testWidgets('After-repair documentation is shown only when completing',
      (tester) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(390, 840);
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final report = StaffReport.fromApiJson({
      'TaskID': 'task-test',
      'TaskStatus': 'In Progress',
      'EmployeeID': 'tech-test',
      'report': {
        'ReportID': 'merge-test',
        'ProblemDescription': 'Merge test',
        'RiskLevel': 'High',
      },
    });
    await tester.pumpWidget(MaterialApp(
      home: StaffReportDetailScreen(
        report: report, isArabic: true, onReportUpdated: () {},
      ),
    ));
    await tester.pumpAndSettle();

    final photo = find.text('توثيق بعد الإصلاح', skipOffstage: false);
    expect(photo, findsNothing);
    final completed = find.byKey(const ValueKey('staff_work_status_completed'));
    await tester.ensureVisible(completed);
    await tester.tap(completed);
    await tester.pumpAndSettle();
    expect(photo, findsOneWidget);
    final inProgress = find.byKey(const ValueKey('staff_work_status_in_progress'));
    await tester.ensureVisible(inProgress);
    await tester.tap(inProgress);
    await tester.pumpAndSettle();
    expect(photo, findsNothing);
    expect(tester.takeException(), isNull);
  });
}
