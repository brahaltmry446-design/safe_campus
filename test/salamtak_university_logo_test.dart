import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:safe_campus/screens/salamtak_login_screen.dart';
import 'package:safe_campus/staff_dashboard_screen.dart';
import 'package:safe_campus/screens/voice_sos_screen.dart';
import 'package:safe_campus/widgets/campus_design.dart';
import 'package:safe_campus/widgets/supervisor_design.dart';

final logo = find.byKey(const ValueKey('campus_university_logo'));

void phone(WidgetTester tester, {double width = 320}) {
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = Size(width, 780);
  addTearDown(tester.view.resetDevicePixelRatio);
  addTearDown(tester.view.resetPhysicalSize);
}

void expectLogo(WidgetTester tester) {
  expect(logo, findsOneWidget);
  final widget = tester.widget<Image>(logo);
  final provider = widget.image;
  final original = provider is ResizeImage ? provider.imageProvider : provider;
  expect(original, isA<AssetImage>());
  expect((original as AssetImage).assetName, campusUniversityLogoAsset);
  expect(widget.fit, BoxFit.contain);
  final size = tester.getSize(logo);
  expect(size.width / size.height, closeTo(1093 / 1207, .01));
  final rect = tester.getRect(logo);
  expect(rect.left, greaterThanOrEqualTo(0));
  expect(rect.right, lessThanOrEqualTo(tester.view.physicalSize.width));
  expect(tester.takeException(), isNull);
}

void expectTopRight(WidgetTester tester, {double maxRightGap = 30}) {
  expectLogo(tester);
  final rect = tester.getRect(logo);
  expect(rect.height, lessThanOrEqualTo(40.01));
  expect(rect.height, greaterThanOrEqualTo(35));
  expect(tester.view.physicalSize.width - rect.right,
    inInclusiveRange(0, maxRightGap));
  expect(rect.top, greaterThanOrEqualTo(0));
  expect(rect.bottom, lessThanOrEqualTo(115));
}

void main() {
  testWidgets('University logo asset is registered and shared component fits a compact slot',
    (tester) async {
      phone(tester);
      await tester.runAsync(() async {
        final bytes = await rootBundle.load(campusUniversityLogoAsset);
        expect(bytes.lengthInBytes, greaterThan(0));
      });
      await tester.pumpWidget(const MaterialApp(
        home: Scaffold(body: Center(child: SizedBox(
          width: 40, height: 100, child: CampusEmblem(size: 44),
        ))),
      ));
      await tester.pumpAndSettle();
      expectLogo(tester);
      expect(tester.getRect(logo).width, lessThanOrEqualTo(40));
    });

  for (final isArabic in [true, false]) {
    for (final width in [320.0, 390.0, 1024.0]) {
      testWidgets('Login keeps original central mark and one top-right crest: $isArabic / $width',
        (tester) async {
          phone(tester, width: width);
          await tester.pumpWidget(MaterialApp(
            builder: (context, child) => MediaQuery(
              data: MediaQuery.of(context).copyWith(disableAnimations: true),
              child: Directionality(
                textDirection: isArabic ? TextDirection.rtl : TextDirection.ltr,
                child: child!,
              ),
            ),
            home: EnhancedLoginScreen(isArabic: isArabic, onToggleLanguage: () {}),
          ));
          await tester.pumpAndSettle();
          expectTopRight(tester, maxRightGap: 30);
          final brand = find.byKey(const ValueKey('salamtak_login_brand_mark'));
          expect(brand, findsOneWidget);
          expect(tester.getSize(brand), const Size(85, 85));
          expect(tester.getCenter(brand).dx, closeTo(width / 2, 1));
          expect(tester.getRect(brand).top, greaterThan(tester.getRect(logo).top));
          final language = find.text(isArabic ? 'English' : 'عربي');
          expect(tester.getCenter(language).dx, lessThan(width / 2));
        },
      );
    }

    // Intentionally vary both app directions, not only the Arabic title.
    final direction = isArabic ? TextDirection.rtl : TextDirection.ltr;
    testWidgets('Shared page header stays on the right in $direction', (tester) async {
      phone(tester);
      await tester.pumpWidget(MaterialApp(
        home: Directionality(
          textDirection: direction,
          child: Builder(builder: (context) => Scaffold(
            appBar: campusAppBar(context, title: 'إنشاء بلاغ جديد',
              isArabic: isArabic, illustrated: true),
          )),
        ),
      ));
      await tester.pumpAndSettle();
      expectTopRight(tester);
      expect(find.byType(CampusBackdrop), findsOneWidget);
      final back = find.byTooltip(isArabic ? 'رجوع' : 'Back');
      expect(tester.getCenter(back).dx, lessThan(60));
    });

    testWidgets('Supervisor header retains actions and top-right logo in $direction', (tester) async {
      phone(tester);
      var taps = 0;
      await tester.pumpWidget(MaterialApp(
        home: Directionality(
          textDirection: direction,
          child: Builder(builder: (context) => Scaffold(
            appBar: supervisorHeader(context, title: 'لوحة إشراف السلامة العامة',
              subtitle: 'متابعة البلاغات وإدارة السلامة',
              actions: [
                SupervisorHeaderAction(icon: Icons.refresh, label: 'Refresh', onPressed: () => taps++),
                SupervisorHeaderAction(icon: Icons.language, label: 'Language', onPressed: () {}),
                SupervisorHeaderAction(icon: Icons.logout, label: 'Logout', onPressed: () {}),
              ]),
          )),
        ),
      ));
      await tester.pumpAndSettle();
      expectTopRight(tester);
      expect(find.byType(CampusBackdrop), findsOneWidget);
      await tester.tap(find.byTooltip('Refresh'));
      expect(taps, 1);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('Technician dashboard preserves logo position when switching language', (tester) async {
    phone(tester, width: 390);
    await tester.pumpWidget(MaterialApp(
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context).copyWith(disableAnimations: true),
        child: child!,
      ),
      home: StaffDashboardScreen(
        userName: 'فني تجريبي',
        userRole: 'worker',
        employeeId: 'tech-1',
        loadTasks: ({String? employeeId}) async => [],
      ),
    ));
    await tester.pumpAndSettle();
    expectTopRight(tester);
    await tester.tap(find.byTooltip('تغيير اللغة'));
    await tester.pumpAndSettle();
    expectTopRight(tester);
    expect(find.byTooltip('Change language'), findsOneWidget);
  });

  testWidgets('SOS view uses the university logo without accessing microphone', (tester) async {
    phone(tester);
    await tester.pumpWidget(MaterialApp(home: VoiceSosView(
      isArabic: true, seconds: 0, isRecording: false, isSending: false,
      isChangingRecording: false, hasAudio: false,
      onStart: () {}, onStop: () {}, onSend: () {},
    )));
    await tester.pumpAndSettle();
    expectTopRight(tester);
    expect(find.byKey(const ValueKey('voice_sos_mic')), findsOneWidget);
  });
}
