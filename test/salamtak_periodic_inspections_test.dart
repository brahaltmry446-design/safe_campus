import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:safe_campus/models/periodic_inspection.dart';
import 'package:safe_campus/screens/periodic_inspections_screen.dart';
import 'package:safe_campus/services/campus_client.dart' show Json;
import 'package:safe_campus/services/periodic_inspection_api.dart';

PeriodicInspection fixture(int id, String frequency) => PeriodicInspection.fromJson({
  'PeriodicID': id, 'InspectionTitle': 'مهمة $id', 'FrequencyType': frequency,
  'Status': 'Scheduled', 'ScheduledDate': '2027-01-10T00:00:00.000Z',
  'TeamID': 10, 'EmployeeID': 'tech-1',
  'team': {'TeamName':'الكهرباء'}, 'technician': {'FullName':'فني تجريبي'},
  'supervisor': {'FullName':'مشرف تجريبي'},
  'location': {'BuildingName':'كلية الهندسة','FloorLevel':'GF','RoomOrDetails':'B2'},
  'checklistItems': [{'ItemID':id*10,'CriteriaName':'تحقق من سلامة الموقع','CheckResult':'Pending'}],
});

class FixtureGateway extends PeriodicInspectionApi {
  int submitted = 0;
  @override
  Future<List<PeriodicInspection>> list() async =>
    [fixture(1,'Weekly'),fixture(2,'Monthly'),fixture(3,'Yearly')];
  @override
  Future<Json> options() async => {
    'locations': [{'LocationID':1,'BuildingName':'كلية الهندسة','FloorLevel':'GF','RoomOrDetails':'B2'}],
    'technicians': [
      {'EmployeeID':'tech-1','FullName':'فني تجريبي','TeamID':10,'team':{'TeamName':'الكهرباء'}},
      {'EmployeeID':'tech-2','FullName':'فني الأمن','TeamID':20,'team':{'TeamName':'الأمن'}},
    ],
  };
  @override
  Future<void> submit(int id, Json data) async { submitted++; }
}

Future<void> openPage(WidgetTester tester, FixtureGateway gateway, bool supervisor) async {
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = const Size(390, 844);
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  await tester.pumpWidget(MaterialApp(home: PeriodicInspectionsScreen(
    isArabic:true, isSupervisor:supervisor, gateway:gateway)));
  await tester.pumpAndSettle();
}

Future<void> click(WidgetTester tester, Finder finder) async {
  expect(finder, findsOneWidget);
  await Scrollable.ensureVisible(tester.element(finder), alignment: .5);
  await tester.pumpAndSettle();
  expect(finder.hitTestable(), findsOneWidget);
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

void main() {
  test('Only weekly, monthly, yearly are supported', () {
    expect(periodicFrequencies, ['Weekly','Monthly','Yearly']);
    expect(fixture(4,'Daily').canExecute, isFalse);
    expect(fixture(4,'Daily').canAssign, isFalse);
  });

  testWidgets('Supervisor can filter each frequency and open create form', (tester) async {
    await openPage(tester, FixtureGateway(), true);
    await click(tester, find.byKey(const ValueKey('periodic_filter_Monthly')));
    expect(find.text('مهمة 2'), findsOneWidget);
    expect(find.text('مهمة 1'), findsNothing);
    expect(find.text('مهمة 3'), findsNothing);
    expect(find.byKey(const ValueKey('periodic_filter_Daily')), findsNothing);
    await click(tester, find.byKey(const ValueKey('periodic_create')));
    final field = find.byKey(const ValueKey('periodic_frequency'));
    expect(field, findsOneWidget);
    final button = tester.widget<DropdownButton<String>>(find.descendant(
      of: field, matching: find.byType(DropdownButton<String>)));
    expect(button.items!.map((e) => e.value).toList(), periodicFrequencies);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Technician cannot create and needs all checks, findings and a photo', (tester) async {
    final gateway = FixtureGateway();
    await openPage(tester, gateway, false);
    expect(find.byKey(const ValueKey('periodic_create')), findsNothing);
    await click(tester, find.byKey(const ValueKey('periodic_open_1')));
    final submit = find.byKey(const ValueKey('periodic_submit'));
    await click(tester, submit);
    expect(find.text('حدد نتيجة جميع نقاط التحقق.'), findsOneWidget);
    await click(tester, find.byKey(const ValueKey('periodic_check_10_Fail')));
    await click(tester, submit);
    expect(find.text('اكتب ملاحظة لكل نقطة غير مطابقة.'), findsOneWidget);
    await click(tester, find.byKey(const ValueKey('periodic_check_10_Pass')));
    await click(tester, submit);
    expect(find.text('التقط صورة حديثة من الموقع.'), findsOneWidget);
    expect(gateway.submitted, 0);
    expect(tester.takeException(), isNull);
  });
}
