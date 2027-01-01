import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:safe_campus/services/campus_client.dart';
import 'package:safe_campus/services/session.dart';
import 'package:safe_campus/supervisor_incident_report_screen.dart';

IncidentReportData fixture(
  String id, String hazard, String location, String hazardStatus, {
  String status = 'draft',
}) => IncidentReportData(
  id: '#$id', backendId: id, hazardType: hazard, location: location,
  closingDate: '—', rootCause: 'سبب تجريبي', summaryActions: 'إجراءات تجريبية',
  impactAssessment: 'أثر تجريبي', preventiveRecommendations: 'توصيات تجريبية',
  assignedWorker: 'فني تجريبي', approvingSupervisor: 'مشرف تجريبي',
  reportDate: '2026-12-28', status: status, hazardStatus: hazardStatus,
);

void phone(WidgetTester tester, {double width = 320}) {
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = Size(width, 780);
  addTearDown(tester.view.resetDevicePixelRatio);
  addTearDown(tester.view.resetPhysicalSize);
}

const pdfKey = ValueKey('supervisor_archive_pdf');
const approveKey = ValueKey('supervisor_preview_approve');
const filterKey = ValueKey('supervisor_incident_filter');
const statusKey = ValueKey('supervisor_incident_status_filter');
const searchKey = ValueKey('supervisor_incident_search');

Finder result(String id) => find.byKey(ValueKey('supervisor_incident_result_$id'));

void supervisorSession() {
  final original = currentUser.value;
  currentUser.value = const CampusUser('test-supervisor', 'مشرف', CampusRole.supervisor);
  addTearDown(() => currentUser.value = original);
}

void main() {
  test('Hazard status is separate from document approval, including task overrides', () {
    final row = IncidentReportData.fromApiJson({
      'ReportID': 'r1', 'reportStatus': 'Draft', 'CurrentStatus': 'In Progress',
      'maintenanceTasks': [
        {'TaskStatus': 'Completed'},
      ],
    });
    expect(row.status, 'draft');
    expect(row.hazardStatus, 'awaiting_inspection');
    final archived = IncidentReportData.fromApiJson({
      'report': {'ReportID': 'r2', 'CurrentStatus': 'Resolved'},
      'ReportStatus': 'Approved',
    });
    expect(archived.status, 'approved');
    expect(archived.hazardStatus, 'resolved');
    final unknown = IncidentReportData.fromApiJson({'ReportID': 'r3', 'ReportStatus': 'Draft'});
    expect(unknown.hazardStatus, 'unknown');
  });

  testWidgets('Report chooser combines real workflow status and search; selection is explicit', (tester) async {
    phone(tester);
    final reports = [
      fixture('water-1', 'تسرب مياه', 'كلية الهندسة', 'pending'),
      fixture('electric-2', 'كهرباء', 'كلية الهندسة', 'in_progress'),
      fixture('water-3', 'تسرب مياه', 'كلية العلوم', 'resolved', status: 'approved'),
    ];
    final selected = <String>[];
    await tester.pumpWidget(MaterialApp(home: Directionality(
      textDirection: TextDirection.rtl,
      child: CreateIncidentReportScreen(
        options: reports, reportData: reports.first, isArabic: true,
        onSelect: selected.add, onReportSaved: (_) async {},
      ),
    )));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.byKey(filterKey));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(filterKey));
    await tester.pumpAndSettle();
    expect(find.byType(IncidentReportFilterSheet), findsOneWidget);
    expect(result('water-1'), findsOneWidget);
    await tester.tap(find.byKey(statusKey));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(PopupMenuItem<String>, 'قيد العمل'));
    await tester.pumpAndSettle();
    expect(result('water-1'), findsNothing);
    expect(result('electric-2'), findsOneWidget);
    expect(selected, isEmpty);
    await tester.enterText(find.byKey(searchKey), 'لا يوجد');
    await tester.pumpAndSettle();
    expect(find.text('لا توجد بلاغات مطابقة للبحث'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('supervisor_incident_clear_filters')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(searchKey), 'electric-2');
    await tester.pumpAndSettle();
    expect(result('electric-2'), findsOneWidget);
    expect(result('water-1'), findsNothing);
    await tester.tap(result('electric-2'));
    await tester.pumpAndSettle();
    expect(selected, ['electric-2']);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Non-archive preview approves without offering or exporting PDF', (tester) async {
    phone(tester, width: 390);
    supervisorSession();
    final report = fixture('r1', 'كهرباء', 'كلية العلوم', 'resolved');
    var approvals = 0;
    await tester.pumpWidget(MaterialApp(home: PreviewIncidentReportScreen(
      reportData: report, isArabic: true,
      onApproved: () async {
        approvals++;
        report.status = 'approved';
      },
    )));
    await tester.pumpAndSettle();
    expect(find.byKey(pdfKey), findsNothing);
    expect(find.byKey(approveKey), findsOneWidget);
    await tester.tap(find.byKey(approveKey));
    await tester.pumpAndSettle();
    expect(approvals, 1);
    expect(report.status, 'approved');
    expect(find.byKey(pdfKey), findsNothing);
    expect(find.byKey(approveKey), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Saved report can offer PDF only when opened through archive View Report', (tester) async {
    phone(tester, width: 390);
    supervisorSession();
    final report = fixture('archived-1', 'كهرباء', 'كلية العلوم', 'resolved', status: 'approved');
    final workspace = GlobalKey<SupervisorIncidentReportMainScreenState>();
    await tester.pumpWidget(MaterialApp(home: SupervisorIncidentReportMainScreen(
      key: workspace,
      userName: 'مشرف', supervisorId: 'test-supervisor',
      dashboard: const Scaffold(body: Center(child: Text('الرئيسية التجريبية'))),
      loadArchive: () async => [report],
      loadReports: () async => <Map<String, dynamic>>[],
      loadTasks: () async => <Map<String, dynamic>>[],
    )));
    await tester.pumpAndSettle();
    final nav = find.byKey(const ValueKey('supervisor_navigation'));
    Future<void> tab(String label) async {
      await tester.tap(find.descendant(of: nav, matching: find.text(label)));
      await tester.pumpAndSettle();
    }
    expect(find.descendant(of: nav, matching: find.text('البلاغات')), findsNothing);
    // Simulate the existing report-card shortcut rather than the removed tab.
    workspace.currentState!.openTab(1, reportId: report.backendId);
    await tester.pumpAndSettle();
    final preview = find.byTooltip('معاينة التقرير المحفوظ');
    await tester.ensureVisible(preview);
    await tester.pumpAndSettle();
    expect(preview.hitTestable(), findsOneWidget);
    await tester.tap(preview);
    await tester.pumpAndSettle();
    expect(find.byKey(pdfKey), findsNothing);
    expect(tester.widget<PreviewIncidentReportScreen>(
      find.byType(PreviewIncidentReportScreen)).allowPdfExport, isFalse);
    await tester.tap(find.byIcon(Icons.arrow_back_ios_new_rounded).first);
    await tester.pumpAndSettle();
    await tab('الأرشيف');
    final view = find.descendant(
      of: find.byKey(const ValueKey('archive_report_archived-1')),
      matching: find.text('عرض التقرير'),
    );
    await tester.ensureVisible(view);
    await tester.pumpAndSettle();
    await tester.tap(view);
    await tester.pumpAndSettle();
    expect(tester.widget<PreviewIncidentReportScreen>(
      find.byType(PreviewIncidentReportScreen)).allowPdfExport, isTrue);
    expect(find.byKey(pdfKey), findsOneWidget);
    expect(find.byKey(approveKey), findsNothing);
    // Intentionally do not tap PDF: that would call the live API/printing service.
    expect(tester.takeException(), isNull);
  });
}
