import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:safe_campus/services/campus_client.dart';
import 'package:safe_campus/services/session.dart';
import 'package:safe_campus/supervisor_incident_report_screen.dart';

const reportId = '#REP-preview-long-7ac2732a-d072-4db0-bb2b-ee9a923280a2';
const pdfKey = ValueKey('supervisor_archive_pdf');
const approveKey = ValueKey('supervisor_preview_approve');
const technicianKey = ValueKey('supervisor_preview_signature_technician');
const supervisorKey = ValueKey('supervisor_preview_signature_supervisor');

IncidentReportData fixture({String status = 'approved'}) => IncidentReportData(
  id: reportId,
  hazardType: 'أعطال مبانٍ',
  location: 'كلية الهندسة - الطابق الثاني - القاعة الطويلة بجانب المدخل الرئيسي',
  closingDate: '2026-12-26T10:00:00Z',
  rootCause: 'سبب الاختبار',
  summaryActions: 'ملخص الاختبار',
  impactAssessment: 'تقييم الاختبار',
  preventiveRecommendations: 'توصيات الاختبار',
  assignedWorker: 'فني تجريبي',
  approvingSupervisor: 'مشرف تجريبي',
  reportDate: '2026-12-25T10:00:00Z',
  status: status,
  // Invalid test fixture, must be shown as unavailable rather than unsigned.
  supervisorSignatureBase64: 'not valid base64!',
);

void session(WidgetTester tester, {double width = 320, double scale = 1}) {
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = Size(width, 780);
  tester.platformDispatcher.textScaleFactorTestValue = scale;
  final original = currentUser.value;
  currentUser.value = const CampusUser('preview-test', 'مشرف', CampusRole.supervisor);
  addTearDown(tester.view.resetDevicePixelRatio);
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
  addTearDown(() => currentUser.value = original);
}

Future<void> open(WidgetTester tester, IncidentReportData report, {
  bool arabic = true,
  bool archive = true,
  Future<void> Function()? approve,
}) async {
  await tester.pumpWidget(MaterialApp(home: PreviewIncidentReportScreen(
    reportData: report,
    isArabic: arabic,
    allowPdfExport: archive,
    onApproved: approve ?? () async {},
  )));
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('Arabic preview preserves real information and fits 320px', (tester) async {
    session(tester);
    final report = fixture();
    await open(tester, report);
    for (final value in [
      'معاينة التقرير', 'تقرير حادث رسمي', 'معتمد', 'معلومات البلاغ',
      reportId, report.location, '2026-12-25', '2026-12-26',
      'سبب الاختبار', 'ملخص الاختبار', 'تقييم الاختبار', 'توصيات الاختبار',
      'لا توجد قطع مسجلة',
    ]) {
      expect(find.text(value), findsOneWidget);
    }
    expect(tester.widget<Text>(find.text(reportId)).textDirection, TextDirection.ltr);
    expect(find.byKey(pdfKey), findsOneWidget);
    expect(find.byKey(approveKey), findsNothing);

    final pdfRect = tester.getRect(find.byKey(pdfKey));
    final signatures = find.byKey(supervisorKey);
    await tester.ensureVisible(signatures);
    await tester.pumpAndSettle();
    expect(find.descendant(of: signatures, matching: find.text('تعذر عرض التوقيع')),
      findsOneWidget);
    expect(find.descendant(of: find.byKey(technicianKey), matching: find.text('غير موقّع')),
      findsOneWidget);
    expect(tester.getRect(find.byKey(pdfKey)), pdfRect);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Large English text wraps long IDs and keeps recorded parts and inspection', (tester) async {
    session(tester, scale: 1.5);
    final report = fixture()
      ..consumedPartsList = ['Water pump × 2']
      ..maintenanceReasonNotes = 'Actual maintenance notes'
      ..problemDescription = 'Original description'
      ..inspectionSummary = 'Actual inspection summary'
      ..closingDate = '';
    await open(tester, report, arabic: false);
    for (final value in [
      'Report information', reportId, 'Water pump × 2',
      'Maintenance notes: Actual maintenance notes',
      'Original description', 'Actual inspection summary',
    ]) {
      expect(find.text(value), findsOneWidget);
    }
    expect(find.text('No parts recorded'), findsNothing);
    expect(find.text('—'), findsOneWidget);
    await tester.ensureVisible(find.byKey(supervisorKey));
    await tester.pumpAndSettle();
    expect(tester.getRect(find.byKey(supervisorKey)).top,
      greaterThan(tester.getRect(find.byKey(technicianKey)).top));
    expect(tester.takeException(), isNull);
  });

  testWidgets('Draft can approve once; non-archive approved preview has no PDF', (tester) async {
    session(tester, width: 390);
    final report = fixture(status: 'draft');
    var approvals = 0;
    await open(tester, report, archive: false, approve: () async {
      approvals++;
      report.status = 'approved';
    });
    expect(find.text('مسودة'), findsOneWidget);
    expect(find.byKey(pdfKey), findsNothing);
    await tester.tap(find.byKey(approveKey));
    await tester.pumpAndSettle();
    expect(approvals, 1);
    expect(find.text('معتمد'), findsOneWidget);
    expect(find.byKey(pdfKey), findsNothing);
    expect(find.byKey(approveKey), findsNothing);
    expect(tester.takeException(), isNull);
  });
}
