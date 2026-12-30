import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:safe_campus/supervisor_incident_report_screen.dart';
import 'package:safe_campus/widgets/supervisor_design.dart';

IncidentReportData sample(String id, {String status = 'draft'}) =>
    IncidentReportData(
      id: '#$id',
      backendId: id,
      hazardType: 'خطر $id',
      location: 'كلية الهندسة',
      closingDate: '—',
      rootCause: '',
      summaryActions: '',
      impactAssessment: '',
      preventiveRecommendations: '',
      assignedWorker: 'فني تجريبي',
      approvingSupervisor: 'مشرف تجريبي',
      reportDate: '2026-12-28',
      status: status,
    );

Finder bar() => find.byKey(const ValueKey('supervisor_navigation'));

Future<void> tapTab(WidgetTester tester, String label) async {
  final tab = find.descendant(of: bar(), matching: find.text(label));
  expect(tab, findsOneWidget);
  await tester.tap(tab);
  await tester.pumpAndSettle();
}

Future<void> show(
  WidgetTester tester, {
  GlobalKey<SupervisorIncidentReportMainScreenState>? key,
  required Future<List<IncidentReportData>> Function() loadArchive,
  VoidCallback? onLogout,
  ValueChanged<int>? onTabChanged,
}) async {
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = const Size(390, 840);
  addTearDown(tester.view.resetDevicePixelRatio);
  addTearDown(tester.view.resetPhysicalSize);
  await tester.pumpWidget(MaterialApp(
    home: SupervisorIncidentReportMainScreen(
      key: key,
      userName: 'مشرف تجريبي',
      supervisorId: 'supervisor-test',
      dashboard: Scaffold(
        appBar: AppBar(title: const Text('لوحة المشرف التجريبية')),
        body: const Center(child: Text('قائمة البلاغات الرئيسية')),
      ),
      loadArchive: loadArchive,
      loadReports: () async => <Map<String, dynamic>>[],
      loadTasks: () async => <Map<String, dynamic>>[],
      onLogout: onLogout,
      onTabChanged: onTabChanged,
    ),
  ));
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('Four destinations share a single bar and home loads lazily',
      (tester) async {
    var loads = 0;
    final changes = <int>[];
    await show(tester, loadArchive: () async {
      loads++;
      return [sample('report-1')];
    }, onTabChanged: changes.add);
    expect(find.text('لوحة المشرف التجريبية'), findsOneWidget);
    expect(find.byType(SupervisorNavigationBar), findsOneWidget);
    expect(loads, 0);
    await tapTab(tester, 'البلاغات');
    expect(find.byType(CreateIncidentReportScreen), findsOneWidget);
    expect(loads, 1);
    await tapTab(tester, 'الأرشيف');
    expect(find.text('أرشيف التقارير'), findsOneWidget);
    await tapTab(tester, 'الملف الشخصي');
    expect(find.text('مشرف تجريبي'), findsOneWidget);
    await tapTab(tester, 'الرئيسية');
    expect(find.text('لوحة المشرف التجريبية'), findsOneWidget);
    expect(loads, 1);
    expect(changes, [1, 2, 3, 0]);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Unsaved report text survives switching between tabs',
      (tester) async {
    await show(tester, loadArchive: () async => [sample('report-1')]);
    await tapTab(tester, 'البلاغات');
    final field = find.descendant(
      of: find.byType(CreateIncidentReportScreen),
      matching: find.byType(TextField),
    ).first;
    await tester.ensureVisible(field);
    await tester.enterText(field, 'ملاحظات محفوظة في النموذج');
    await tester.pumpAndSettle();
    await tapTab(tester, 'الأرشيف');
    await tapTab(tester, 'الملف الشخصي');
    await tapTab(tester, 'الرئيسية');
    await tapTab(tester, 'البلاغات');
    expect(tester.widget<TextField>(field).controller!.text,
        'ملاحظات محفوظة في النموذج');
    expect(tester.takeException(), isNull);
  });

  testWidgets('Exact report shortcut never opens a different report', (tester) async {
    final key = GlobalKey<SupervisorIncidentReportMainScreenState>();
    await show(tester, key: key, loadArchive: () async => [
      sample('report-1'),
      sample('report-2'),
    ]);
    key.currentState!.openTab(1, reportId: 'report-2');
    await tester.pumpAndSettle();
    expect(
      tester.widget<CreateIncidentReportScreen>(
        find.byType(CreateIncidentReportScreen),
      ).reportData.backendId,
      'report-2',
    );
    await tapTab(tester, 'الرئيسية');
    key.currentState!.openTab(1, reportId: 'missing-report');
    await tester.pumpAndSettle();
    expect(find.byType(CreateIncidentReportScreen), findsNothing);
    expect(find.text('البلاغ المحدد غير متاح'), findsOneWidget);
    expect(bar(), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Profile and navigation remain available when archive fails',
      (tester) async {
    await show(tester, loadArchive: () async => throw Exception('offline'));
    await tapTab(tester, 'الأرشيف');
    expect(find.text('تعذّر تحميل الأرشيف. إعادة المحاولة'), findsOneWidget);
    await tapTab(tester, 'الملف الشخصي');
    expect(find.text('مشرف تجريبي'), findsOneWidget);
    expect(bar(), findsOneWidget);
    await tapTab(tester, 'الرئيسية');
    expect(find.text('قائمة البلاغات الرئيسية'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('No reports still allows all destinations and back to dashboard',
      (tester) async {
    await show(tester, loadArchive: () async => []);
    await tapTab(tester, 'البلاغات');
    expect(find.text('لا توجد بلاغات حالياً'), findsOneWidget);
    await tapTab(tester, 'الأرشيف');
    expect(find.text('لا توجد تقارير في الأرشيف حالياً'), findsOneWidget);
    await tester.tap(find.byIcon(Icons.arrow_back_ios_new_rounded));
    await tester.pumpAndSettle();
    expect(find.text('لوحة المشرف التجريبية'), findsOneWidget);
    await tapTab(tester, 'الملف الشخصي');
    expect(find.text('مشرف تجريبي'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
