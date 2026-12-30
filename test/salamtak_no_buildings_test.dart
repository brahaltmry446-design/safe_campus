// The former "no buildings" test is replaced because v10 restores the original campus art.
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:safe_campus/screens/salamtak_login_screen.dart';
import 'package:safe_campus/supervisor_incident_report_screen.dart';
import 'package:safe_campus/widgets/campus_design.dart';
import 'package:safe_campus/widgets/supervisor_design.dart';

const campusAsset = 'assets/images/salamtak_login_campus.jpg';

Finder campusImages() => find.byWidgetPredicate((widget) {
  if (widget is! Image) return false;
  final provider = widget.image;
  return provider is AssetImage && provider.assetName == campusAsset;
});

void phone(WidgetTester tester, {double width = 375}) {
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = Size(width, 812);
  addTearDown(tester.view.resetDevicePixelRatio);
  addTearDown(tester.view.resetPhysicalSize);
}

void main() {
  testWidgets('Original campus image is registered and used by shared and supervisor headers',
      (tester) async {
    phone(tester);
    await tester.runAsync(() async {
      final bytes = await rootBundle.load(campusAsset);
      expect(bytes.lengthInBytes, greaterThan(0));
    });
    await tester.pumpWidget(MaterialApp(
      home: Builder(builder: (context) {
        return Scaffold(
          appBar: supervisorHeader(context, title: 'لوحة المشرف'),
          body: const Column(children: [
            SizedBox(width: double.infinity, height: 120, child: CampusBackdrop()),
            SizedBox(width: double.infinity, height: 100, child: CampusBackdrop(mirror: true, waves: false)),
            CampusFooter(),
            SupervisorFooter(),
          ]),
        );
      }),
    ));
    await tester.pumpAndSettle();

    expect(campusImages(), findsNWidgets(3));
    expect(find.descendant(of: find.byType(AppBar), matching: campusImages()), findsOneWidget);
    expect(find.byType(CampusBackdrop), findsNWidgets(3));
    expect(find.byType(CampusEmblem), findsOneWidget);
    expect(find.byType(CampusFooter), findsNWidgets(2));
    final footers = find.byType(CampusFooter);
    for (var i = 0; i < 2; i++) {
      final rect = tester.getRect(footers.at(i));
      expect(rect.left, closeTo(0, .01));
      expect(rect.right, closeTo(375, .01));
    }
    expect(tester.takeException(), isNull);
  });

  testWidgets('Login restores original image and keeps shared footer', (tester) async {
    phone(tester, width: 320);
    await tester.pumpWidget(MaterialApp(
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context).copyWith(disableAnimations: true),
        child: Directionality(textDirection: TextDirection.rtl, child: child!),
      ),
      home: EnhancedLoginScreen(isArabic: true, onToggleLanguage: () {}),
    ));
    await tester.pumpAndSettle();
    expect(campusImages(), findsOneWidget);
    expect(find.byKey(const ValueKey('salamtak_login_password')), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Incident preview uses the same supervisor campus header', (tester) async {
    phone(tester, width: 390);
    final data = IncidentReportData(
      id: '#test-report', backendId: 'test-report',
      hazardType: 'كهرباء', location: 'كلية الهندسة',
      closingDate: '—', rootCause: 'سبب تجريبي', summaryActions: 'إصلاح',
      impactAssessment: '—', preventiveRecommendations: '—',
      assignedWorker: 'فني', approvingSupervisor: 'مشرف',
      reportDate: '2026-12-28', status: 'approved',
    );
    await tester.pumpWidget(MaterialApp(
      home: PreviewIncidentReportScreen(
        reportData: data, isArabic: true, onApproved: () async {},
      ),
    ));
    await tester.pumpAndSettle();
    expect(find.descendant(of: find.byType(AppBar), matching: campusImages()), findsOneWidget);
    expect(find.byType(CampusEmblem), findsOneWidget);
    expect(find.byTooltip('رجوع'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
