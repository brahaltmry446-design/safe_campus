import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:safe_campus/location_service.dart';
import 'package:safe_campus/safety_guide_screen.dart';
import 'package:safe_campus/widgets/campus_design.dart';
import 'package:safe_campus/widgets/emergency_alert_box.dart';

Future<void> showPage(WidgetTester tester, Widget page, {double scale = 1}) async {
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = const Size(320, 640);
  addTearDown(tester.view.resetDevicePixelRatio);
  addTearDown(tester.view.resetPhysicalSize);
  await tester.pumpWidget(MaterialApp(
    builder: (context, child) => MediaQuery(
      data: MediaQuery.of(context).copyWith(
        disableAnimations: true,
        textScaler: TextScaler.linear(scale),
      ),
      child: Directionality(textDirection: TextDirection.rtl, child: child!),
    ),
    home: page,
  ));
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('Emergency category and confirmation use the original alert type', (tester) async {
    final sent = <String>[];
    await showPage(tester, Scaffold(body: SingleChildScrollView(
      padding: const EdgeInsets.all(12),
      child: EmergencyAlertCard(
        attachLocation: false,
        onSendEmergency: (type, {latitude, longitude}) async {
          sent.add(type);
          expect(latitude, isNull);
          expect(longitude, isNull);
        },
      ),
    )));
    await tester.tap(find.text('حريق / إخلاء'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('إرسال نداء طوارئ فوري'));
    await tester.pumpAndSettle();
    expect(sent, isEmpty);
    await tester.tap(find.text('إلغاء'));
    await tester.pumpAndSettle();
    expect(sent, isEmpty);
    await tester.tap(find.text('إرسال نداء طوارئ فوري'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('إرسال الآن'));
    await tester.pumpAndSettle();
    expect(sent, ['fire']);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Safety guide fits a small display and keeps demo call behavior', (tester) async {
    await showPage(tester, const SafetyGuideScreen(), scale: 1.25);
    final contact = find.text('الأمن الجامعي (الطوارئ)');
    await tester.ensureVisible(contact);
    await tester.pumpAndSettle();
    await tester.tap(contact);
    await tester.pumpAndSettle();
    expect(find.text('عرض تجريبي، لم يتم الاتصال'), findsOneWidget);
    await tester.tap(find.text('إغلاق'));
    await tester.pumpAndSettle();
    final guideline = find.text('عند اندلاع حريق أو شم رائحة دخان');
    await tester.ensureVisible(guideline);
    await tester.pumpAndSettle();
    await tester.tap(guideline);
    await tester.pumpAndSettle();
    expect(find.text('لا تستخدم المصاعد نهائياً، واستخدم سلالم الطوارئ.'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('GPS placeholder waits for coordinates before displaying the real map', (tester) async {
    await showPage(tester, const Scaffold(body: SingleChildScrollView(
      padding: EdgeInsets.all(12), child: MiniLocationMapCard(position: null),
    )), scale: 1.3);
    expect(find.text('بانتظار تحديد الموقع'), findsOneWidget);
    expect(find.text('حدد موقعك باستخدام GPS لعرض الخريطة'), findsOneWidget);
    expect(find.byType(FlutterMap), findsNothing);
    expect(find.byType(MarkerLayer), findsNothing);
    expect(find.text('اضغط على الخريطة لفتح الاتجاهات'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Disabled shared button does not execute an action', (tester) async {
    var taps = 0;
    await showPage(tester, Scaffold(body: Column(children:[
      CampusAction(label:'متابعة', onPressed:null),
      CampusAction(label:'إرسال', onPressed:()=>taps++),
    ])));
    await tester.tap(find.text('متابعة'));
    await tester.pumpAndSettle();
    expect(taps, 0);
    await tester.tap(find.text('إرسال'));
    await tester.pumpAndSettle();
    expect(taps, 1);
    expect(tester.takeException(), isNull);
  });
}
