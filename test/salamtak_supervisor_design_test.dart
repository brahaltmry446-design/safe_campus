import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:safe_campus/supervisor_dashboard_screen.dart';
import 'package:safe_campus/supervisor_incident_report_screen.dart';
import 'package:safe_campus/widgets/supervisor_design.dart';

import 'salamtak_supervisor_navigation_test.dart' show sample;

void main() {
  testWidgets('Dashboard displays real counts and handles narrow iPhone width',
      (tester) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(320, 760);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetPhysicalSize);
    await tester.pumpWidget(MaterialApp(
      home: SupervisorDashboardScreen(
        supervisorId: 'test-supervisor',
        userName: 'مشرف تجريبي',
        loadReports: () async => [
          {
            'ReportID': 'r-1',
            'CurrentStatus': 'pending',
            'RiskLevel': 'high',
            'ProblemDescription': 'بلاغ تجريبي طويل لاختبار قياسات الصفحة',
            'location': {'BuildingName': 'كلية الهندسة'},
          },
          {
            'ReportID': 'r-2',
            'CurrentStatus': 'in progress',
            'RiskLevel': 'medium',
            'ProblemDescription': 'تسرب مياه',
            'maintenanceTasks': [
              {
                'TaskID': 't-2',
                'TaskStatus': 'in progress',
                'EmployeeID': 'tech-1',
                'technician': {'FullName': 'فني تجريبي'},
              }
            ],
          },
        ],
      ),
    ));
    await tester.pumpAndSettle();
    expect(find.byType(SupervisorStatCard), findsNWidgets(3));
    expect(find.byKey(const ValueKey('supervisor_report_r-1')), findsOneWidget);
    expect(find.byKey(const ValueKey('supervisor_details_r-1')), findsOneWidget);
    expect(find.byKey(const ValueKey('supervisor_pdf_r-1')), findsNothing);
    expect(tester.takeException(), isNull);
    await tester.tap(find.byKey(const ValueKey('supervisor_filter_pending')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('supervisor_report_r-1')), findsOneWidget);
    expect(find.byKey(const ValueKey('supervisor_report_r-2')), findsNothing);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('Archive search and status filters retain the report IDs',
      (tester) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(375, 812);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetPhysicalSize);
    IncidentReportData? opened;
    await tester.pumpWidget(MaterialApp(
      home: Directionality(textDirection: TextDirection.rtl,
        child: ReportsArchiveScreen(
          archive: [sample('approved-1', status: 'approved'), sample('draft-1')],
          isArabic: true,
          isLoading: false,
          onRefresh: () async {},
          onViewReport: (r) => opened = r,
        )),
    ));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('supervisor_archive_filter')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('معتمدة').last);
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('archive_report_approved-1')), findsOneWidget);
    expect(find.byKey(const ValueKey('archive_report_draft-1')), findsNothing);
    await tester.tap(find.text('عرض التقرير'));
    await tester.pumpAndSettle();
    expect(opened?.backendId, 'approved-1');
    await tester.enterText(find.byType(TextField), 'not-found');
    await tester.pumpAndSettle();
    expect(find.text('لا توجد تقارير في الأرشيف حالياً'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
