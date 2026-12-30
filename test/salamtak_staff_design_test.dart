import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:safe_campus/staff_dashboard_screen.dart';
import 'package:safe_campus/widgets/campus_design.dart';
import 'package:safe_campus/widgets/campus_role_navigation.dart';
import 'package:safe_campus/widgets/staff_accept_slider.dart';

Map<String, dynamic> taskJson(String id, String status, String title) => {
  'TaskID': id,
  'TaskStatus': status,
  'EmployeeID': 'tech-1',
  'report': {
    'ReportID': 'report-$id',
    'ProblemDescription': title,
    'RiskLevel': 'High',
    'SubmissionDate': '2026-12-28T10:30:00Z',
    'location': {
      'BuildingName': 'كلية الهندسة',
      'FloorLevel': 'الطابق الأرضي',
      'RoomOrDetails': 'B2',
    },
    'student': {'FullName': 'مستخدم تجريبي'},
  },
};

StaffReport sample(String status) => StaffReport.fromApiJson(
  taskJson('task-1', status, 'تسرب مياه داخل المختبر'),
);

Future<void> showPage(
  WidgetTester tester,
  Widget page, {
  double width = 320,
  double height = 720,
  double scale = 1.0,
}) async {
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = Size(width, height);
  addTearDown(tester.view.resetDevicePixelRatio);
  addTearDown(tester.view.resetPhysicalSize);
  await tester.pumpWidget(MaterialApp(
    builder: (context, child) => MediaQuery(
      data: MediaQuery.of(context).copyWith(
        textScaler: TextScaler.linear(scale),
        disableAnimations: true,
      ),
      child: child!,
    ),
    home: page,
  ));
  await tester.pumpAndSettle();
}

Finder mainScrollable() => find.descendant(
  of: find.byType(CustomScrollView),
  matching: find.byType(Scrollable),
).first;

Future<void> scrollTo(WidgetTester tester, Finder target) async {
  await tester.scrollUntilVisible(
    target,
    160,
    scrollable: mainScrollable(),
    maxScrolls: 40,
  );
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('Dashboard uses real statuses and filters without another request', (tester) async {
    var calls = 0;
    await showPage(
      tester,
      StaffDashboardScreen(
        userName: 'فني تجريبي',
        userRole: 'worker',
        employeeId: 'tech-1',
        loadTasks: ({String? employeeId}) async {
          calls++;
          expect(employeeId, 'tech-1');
          return [
            taskJson('a', 'Assigned', 'مهمة جديدة'),
            taskJson('b', 'In Progress', 'مهمة جارية'),
            taskJson('c', 'Completed', 'مهمة بانتظار المشرف'),
            taskJson('d', 'Verified', 'مهمة معتمدة'),
          ];
        },
      ),
      width: 390,
      height: 840,
      scale: 1.25,
    );
    expect(find.text('لوحة فريق الصيانة'), findsOneWidget);
    final newFilter = find.byKey(const ValueKey('staff_filter_pending'));
    await tester.ensureVisible(newFilter);
    await tester.tap(newFilter);
    await tester.pumpAndSettle();
    expect(find.text('مهمة جديدة'), findsOneWidget);
    expect(find.text('مهمة جارية'), findsNothing);
    expect(find.text('2026-12-28'), findsOneWidget);
    final resolvedFilter = find.byKey(const ValueKey('staff_filter_resolved'));
    await tester.tap(resolvedFilter);
    await tester.pumpAndSettle();
    expect(find.text('مهمة بانتظار المشرف'), findsOneWidget);
    expect(find.text('مهمة جديدة'), findsNothing);
    expect(calls, 1);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Empty dashboard uses the shared full-width footer', (tester) async {
    await showPage(
      tester,
      StaffDashboardScreen(
        userName: 'فني تجريبي',
        userRole: 'worker',
        loadTasks: ({String? employeeId}) async => [],
      ),
      width: 390,
      height: 800,
    );
    final footer = find.byType(CampusFooter);
    await scrollTo(tester, footer);
    final position = tester.state<ScrollableState>(mainScrollable()).position;
    position.jumpTo(position.maxScrollExtent);
    await tester.pumpAndSettle();
    final rect = tester.getRect(footer);
    expect(rect.left, closeTo(0, .01));
    expect(rect.right, closeTo(390, .01));
    final navigation = tester.getRect(find.byType(CampusRoleNavigation));
    expect(rect.bottom, closeTo(navigation.top, .01));
    expect(navigation.bottom, closeTo(800, .01));
    expect(tester.takeException(), isNull);
  });

  testWidgets('A tap and a short swipe never accept; full swipe accepts once', (tester) async {
    final report = sample('Assigned');
    var accepts = 0;
    var updates = 0;
    await showPage(
      tester,
      StaffReportDetailScreen(
        report: report,
        isArabic: true,
        employeeId: 'tech-1',
        onReportUpdated: () => updates++,
        acceptTask: ({required String taskId, String? employeeId}) async {
          accepts++;
          expect(taskId, 'task-1');
          expect(employeeId, 'tech-1');
          return null;
        },
      ),
      scale: 1.15,
    );
    expect(find.text('تفاصيل المهمة'), findsOneWidget);
    final thumb = find.byKey(const ValueKey('staff_accept_thumb'));
    await scrollTo(tester, thumb);
    await tester.tap(thumb);
    await tester.pumpAndSettle();
    expect(accepts, 0);
    await tester.drag(thumb, const Offset(45, 0));
    await tester.pumpAndSettle();
    expect(accepts, 0);
    expect(report.isAccepted, isFalse);
    final track = tester.getSize(find.byType(StaffAcceptSlider));
    await tester.drag(thumb, Offset(track.width - 28, 0));
    await tester.pumpAndSettle();
    expect(accepts, 1);
    expect(updates, 1);
    expect(report.isAccepted, isTrue);
    expect(report.status, 'in_progress');
    expect(find.text('تنفيذ الصيانة'), findsOneWidget);
    expect(find.byType(StaffAcceptSlider), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Failed acceptance keeps task pending and the slider available', (tester) async {
    final report = sample('Assigned');
    var accepts = 0;
    await showPage(
      tester,
      StaffReportDetailScreen(
        report: report,
        isArabic: true,
        onReportUpdated: () => fail('Failed acceptance must not update the task'),
        acceptTask: ({required String taskId, String? employeeId}) async {
          accepts++;
          throw Exception('offline');
        },
      ),
    );
    final thumb = find.byKey(const ValueKey('staff_accept_thumb'));
    await scrollTo(tester, thumb);
    final track = tester.getSize(find.byType(StaffAcceptSlider));
    await tester.drag(thumb, Offset(track.width - 28, 0));
    await tester.pumpAndSettle();
    expect(accepts, 1);
    expect(report.status, 'pending');
    expect(report.isAccepted, isFalse);
    expect(find.byType(StaffAcceptSlider), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Execution retains part choice, signature and photo requirement', (tester) async {
    await showPage(
      tester,
      StaffReportDetailScreen(
        report: sample('In Progress'),
        isArabic: true,
        onReportUpdated: () {},
      ),
      scale: 1.25,
    );
    expect(find.text('تنفيذ الصيانة'), findsOneWidget);
    final completed = find.byKey(const ValueKey('staff_work_status_completed'));
    await scrollTo(tester, completed);
    await tester.tap(completed);
    await tester.pumpAndSettle();
    final noParts = find.byKey(const ValueKey('staff_no_parts'));
    await scrollTo(tester, noParts);
    await tester.tap(noParts);
    await tester.pumpAndSettle();
    expect(tester.widget<CheckboxListTile>(noParts).value, isTrue);
    expect(find.byType(TechSignaturePadBox), findsOneWidget);
    final submit = find.text('إتمام الإصلاح وإرساله للمشرف');
    await scrollTo(tester, submit);
    await tester.tap(submit);
    await tester.pumpAndSettle();
    expect(find.text('التقط صورة بعد الإصلاح قبل إكمال المهمة.'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Verified and completed tasks remain read-only', (tester) async {
    for (final status in ['Verified', 'Completed']) {
      await showPage(
        tester,
        StaffReportDetailScreen(
          key: ValueKey(status),
          report: sample(status),
          isArabic: true,
          onReportUpdated: () => fail('Locked tasks must not be updated'),
        ),
        width: 390,
      );
      expect(find.byType(StaffAcceptSlider), findsNothing);
      expect(find.byKey(const ValueKey('staff_maintenance_notes')), findsNothing);
      expect(find.text('إتمام الإصلاح وإرساله للمشرف'), findsNothing);
      expect(tester.takeException(), isNull);
    }
  });
}
