import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:safe_campus/home_screen.dart';
import 'package:safe_campus/my_reports_screen.dart';
import 'package:safe_campus/staff_dashboard_screen.dart';
import 'package:safe_campus/screens/campus_notifications_screen.dart';
import 'package:safe_campus/screens/staff_task_locations_screen.dart';
import 'package:safe_campus/widgets/campus_role_navigation.dart';

Future<void> showPage(WidgetTester tester, Widget page, {
  double width = 390, double height = 840, double scale = 1,
}) async {
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = Size(width, height);
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  await tester.pumpWidget(MaterialApp(
    builder: (context, child) => MediaQuery(
      data: MediaQuery.of(context).copyWith(
        textScaler: TextScaler.linear(scale), disableAnimations: true,
      ),
      child: child!,
    ),
    home: page,
  ));
  await tester.pumpAndSettle();
}

Finder studentTab(int index) => find.byKey(ValueKey('student_tab_$index'));
Finder staffTab(int index) => find.byKey(ValueKey('staff_tab_$index'));

Future<void> tapTab(WidgetTester tester, Finder tab) async {
  await tester.tap(tab);
  await tester.pumpAndSettle();
  expect(tester.takeException(), isNull);
}

Map<String, dynamic> report(String id, String status, String title) => {
  'ReportID': id,
  'StudentID': 'student-1',
  'ProblemDescription': title,
  'CurrentStatus': status,
  'SubmissionDate': '2026-12-28T10:30:00Z',
  'RiskLevel': 'Medium',
  'CategoryID': 3,
  'LocationID': 4,
  'category': {'CategoryName': 'مختبرات', 'CategoryID': 3},
  'location': {'BuildingName': 'كلية الهندسة', 'FloorLevel': 'الأول', 'LocationID': 4},
  'statusHistory': [
    {'StatusName': status, 'UpdatedAt': '2026-12-29T08:00:00Z'},
    {'StatusName': 'Pending', 'UpdatedAt': '2026-12-28T10:30:00Z'},
  ],
};

Map<String, dynamic> task(String id, String status, String title) => {
  'TaskID': id,
  'EmployeeID': 'tech-1',
  'TaskStatus': status,
  'Deadline': DateTime.now().add(const Duration(hours: 8)).toIso8601String(),
  if (status == 'Completed' || status == 'Verified')
    'CompletionDate': '2026-12-29T10:30:00Z',
  'technician': {'team': {'TeamName': 'فريق الكهرباء'}},
  'report': {
    ...report('r-$id', 'Assigned', title),
    'Latitude': '32.0', 'Longitude': '35.7',
  },
  'consumedParts': [
    if (status == 'Verified') {'PartName': 'صمام', 'Quantity': 2},
  ],
};

void main() {
  testWidgets('Student tabs use one real report snapshot and retain filter state', (tester) async {
    var loads = 0;
    await showPage(tester, StudentHomeScreen(
      userName: 'طالب تجريبي', studentId: 'student-1',
      loadReports: ({String? studentId, String? status}) async {
        loads++;
        return [
          report('a', 'Assigned', 'انقطاع كهرباء'),
          report('b', 'Resolved', 'تسرب مياه'),
        ];
      },
    ), width: 320);
    expect(tester.getCenter(studentTab(0)).dx, greaterThan(tester.getCenter(studentTab(3)).dx));
    await tapTab(tester, studentTab(1));
    expect(find.text('انقطاع كهرباء'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('report_filter_resolved')));
    await tester.pumpAndSettle();
    expect(find.text('تسرب مياه'), findsOneWidget);
    expect(find.text('انقطاع كهرباء'), findsNothing);
    await tapTab(tester, studentTab(2));
    expect(find.byKey(const ValueKey('emergency_voice_sos')), findsOneWidget);
    await tapTab(tester, studentTab(3));
    expect(find.text('student-1'), findsOneWidget);
    expect(find.text('طالب تجريبي'), findsOneWidget);
    await tapTab(tester, studentTab(1));
    expect(find.text('تسرب مياه'), findsOneWidget);
    expect(find.text('انقطاع كهرباء'), findsNothing);
    expect(loads, 1);
    expect(find.byKey(const ValueKey('campus_university_logo')), findsOneWidget);
    final logo = tester.getRect(find.byKey(const ValueKey('campus_university_logo')));
    expect(logo.right, greaterThan(280));
  });

  testWidgets('Student report shows actual history and re-report reference', (tester) async {
    ReportItem? repeated;
    await showPage(tester, MyReportsScreen(
      embedded: false,
      snapshot: [report('b', 'Resolved', 'تسرب مياه')],
      onReportAgain: (item) => repeated = item,
    ));
    await tester.tap(find.byKey(const ValueKey('report_card_#b')));
    await tester.pumpAndSettle();
    expect(find.text('مراحل متابعة البلاغ'), findsOneWidget);
    final again = find.byKey(const ValueKey('report_again'));
    await tester.ensureVisible(again);
    await tester.tap(again);
    await tester.pumpAndSettle();
    expect(repeated?.id, '#b');
    expect(repeated?.categoryId, 3);
    expect(repeated?.locationId, 4);
    expect(repeated?.history.map((entry) => entry.status).toList(), ['Pending','Resolved']);
    expect(tester.takeException(), isNull);
  });

  test('Report status does not mislabel awaiting inspection or rejection as resolved', () {
    expect(ReportItem.groupStatus('Awaiting Inspection'), 'in_progress');
    expect(ReportItem.groupStatus('Completed'), 'in_progress');
    expect(ReportItem.groupStatus('Rejected'), 'rejected');
    expect(ReportItem.groupStatus('Resolved'), 'resolved');
  });

  testWidgets('Technician tabs separate active tasks from verified and submitted repairs', (tester) async {
    var loads = 0;
    await showPage(tester, StaffDashboardScreen(
      userName: 'فني تجريبي', userRole: 'worker', employeeId: 'tech-1',
      loadTasks: ({String? employeeId}) async {
        loads++;
        return [
          task('a', 'Assigned', 'مهمة نشطة'),
          task('b', 'Completed', 'إصلاح ينتظر الفحص'),
          task('c', 'Verified', 'إصلاح معتمد'),
          {...task('other', 'Assigned', 'مهمة فني آخر'), 'EmployeeID': 'tech-2'},
        ];
      },
    ));
    await tapTab(tester, staffTab(1));
    expect(find.text('مهمة نشطة'), findsOneWidget);
    expect(find.text('إصلاح معتمد'), findsNothing);
    expect(find.text('مهمة فني آخر'), findsNothing);
    expect(find.textContaining('خلال 24 ساعة:'), findsOneWidget);
    expect(find.byKey(const ValueKey('staff_task_locations')), findsOneWidget);
    await tapTab(tester, staffTab(2));
    expect(find.text('مهمة نشطة'), findsNothing);
    await tester.tap(find.byKey(const ValueKey('staff_filter_resolved')));
    await tester.pumpAndSettle();
    expect(find.text('إصلاح معتمد'), findsOneWidget);
    expect(find.text('إصلاح ينتظر الفحص'), findsNothing);
    await tapTab(tester, staffTab(3));
    expect(find.text('فني تجريبي'), findsOneWidget);
    expect(find.text('tech-1'), findsOneWidget);
    expect(find.text('فريق الكهرباء'), findsOneWidget);
    await tapTab(tester, staffTab(1));
    expect(find.text('مهمة نشطة'), findsOneWidget);
    expect(loads, 1);
  });

  testWidgets('Navigation fits narrow Arabic and English layouts', (tester) async {
    await showPage(tester, StaffDashboardScreen(
      userName: 'Tech', userRole: 'worker', employeeId: 'tech-1',
      loadTasks: ({String? employeeId}) async => [],
    ), width: 320, scale: 1.3);
    expect(tester.getCenter(staffTab(0)).dx, greaterThan(tester.getCenter(staffTab(3)).dx));
    await tester.tap(find.byTooltip('تغيير اللغة'));
    await tester.pumpAndSettle();
    expect(tester.getCenter(staffTab(0)).dx, lessThan(tester.getCenter(staffTab(3)).dx));
    expect(find.byType(CampusRoleNavigation), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Notification inbox filters server messages without mutating read status', (tester) async {
    var loads = 0;
    await showPage(tester, CampusNotificationsScreen(
      isArabic: true, receiverId: 'tech-1',
      loadNotifications: ({required String receiverId, required bool unreadOnly}) async {
        loads++;
        return [
          {'ReceiverID': receiverId, 'Title': 'مهمة جديدة', 'IsRead': false},
          {'ReceiverID': receiverId, 'Title': 'بلاغ قديم', 'IsRead': true},
          {'ReceiverID': 'other', 'Title': 'إشعار للآخرين', 'IsRead': false},
        ];
      },
    ));
    expect(find.text('مهمة جديدة'), findsOneWidget);
    expect(find.text('بلاغ قديم'), findsOneWidget);
    expect(find.text('إشعار للآخرين'), findsNothing);
    await tester.tap(find.byKey(const ValueKey('notifications_unread_only')));
    await tester.pumpAndSettle();
    expect(find.text('مهمة جديدة'), findsOneWidget);
    expect(find.text('بلاغ قديم'), findsNothing);
    expect(loads, 1);
    expect(tester.takeException(), isNull);
  });

  test('Map links use validated GPS only; missing data has no link', () {
    const valid = StaffTaskLocation(title: 'Task', location: 'Lab', latitude: 32, longitude: 35.7);
    expect(valid.mapUri?.host, 'www.google.com');
    expect(valid.mapUri?.queryParameters['query'], '32.0,35.7');
    const missing = StaffTaskLocation(title: 'Task', location: 'Lab', latitude: 0, longitude: 0);
    expect(missing.mapUri, isNull);
  });
}
