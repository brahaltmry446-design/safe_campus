import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:safe_campus/supervisor_dashboard_screen.dart';
import 'package:safe_campus/widgets/supervisor_workflow.dart';

const departmentKey = ValueKey('supervisor_department_picker');
const technicianKey = ValueKey('supervisor_technician_picker');
const saveKey = ValueKey('supervisor_assignment_save');

final directory = <Map<String, dynamic>>[
  {
    'EmployeeID': 'tech-1',
    'FullName': 'أحمد خالد',
    'TeamID': 10,
    'team': {'TeamName': 'الأمن والسلامة'},
  },
  {
    'EmployeeID': 'tech-2',
    'FullName': 'عمر ناصر',
    'TeamID': 10,
    'team': {'TeamName': 'الأمن والسلامة'},
  },
  {
    'EmployeeID': 'tech-3',
    'FullName': 'يوسف محمود',
    'TeamID': 20,
    'team': {'TeamName': 'الكهرباء'},
  },
];

Map<String, dynamic> report({String? taskStatus}) => {
  'ReportID': 'SOS-test',
  'CurrentStatus': 'Pending',
  'RiskLevel': 'High',
  'IsEmergency': true,
  'SubmissionDate': '2026-12-28T12:10:00Z',
  'ProblemDescription': 'SOS Voice (Security)',
  'category': {'CategoryName': 'SOS Emergency'},
  'location': {'BuildingName': 'كلية الهندسة', 'FloorLevel': 'GF'},
  if (taskStatus != null)
    'maintenanceTasks': [
      {
        'TaskID': 'task-test',
        'EmployeeID': 'tech-3',
        'TaskStatus': taskStatus,
        'Deadline': '2027-01-01T00:00:00Z',
        'technician': directory[2],
        'NoPartsUsed': true,
      },
    ],
};

DropdownButton<String> dropdown(WidgetTester tester, Key key) =>
    tester.widget<DropdownButton<String>>(find.byKey(key));

List<String?> options(WidgetTester tester, Key key) =>
    dropdown(tester, key).items!.map((item) => item.value).toList();

Future<void> choose(WidgetTester tester, Key key, String label) async {
  await tester.ensureVisible(find.byKey(key));
  await tester.tap(find.byKey(key));
  await tester.pumpAndSettle();
  await tester.tap(find.text(label).last);
  await tester.pumpAndSettle();
}

void phone(WidgetTester tester, {double width = 320}) {
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = Size(width, 780);
  addTearDown(tester.view.resetDevicePixelRatio);
  addTearDown(tester.view.resetPhysicalSize);
}

Future<void> dashboard(WidgetTester tester, {String? taskStatus}) async {
  await tester.pumpWidget(
    MaterialApp(
      home: SupervisorDashboardScreen(
        userName: 'مشرف تجريبي',
        supervisorId: 'supervisor-test',
        loadReports: () async => [report(taskStatus: taskStatus)],
        loadWorkers: () async => directory,
      ),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  test('Worker and report parse real team identifiers and names', () {
    final first = SupervisorWorkerOption.fromApiJson(directory.first)!;
    expect(first.teamKey, 'id:10');
    expect(first.departmentLabel(true), 'الأمن والسلامة');
    expect(
      SupervisorWorkerOption.fromApiJson({'technician': directory.last})!
          .employeeId,
      'tech-3',
    );
    final assigned = SupervisorReport.fromApiJson(
      report(taskStatus: 'Assigned'),
    );
    expect(assigned.assignedTeamId, '20');
    expect(assigned.assignedTeamName, 'الكهرباء');
    expect(assigned.isEmergency, isTrue);
    expect(assigned.categoryName, 'SOS Emergency');
    expect(SupervisorReport.fromApiJson(report()).assignedTeamName, isNull);
  });

  testWidgets(
    'Select department, filter workers, reset worker on department change',
    (tester) async {
      phone(tester);
      String? department, employee;
      final workers = directory
          .map((w) => SupervisorWorkerOption.fromApiJson(w)!)
          .toList();
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: StatefulBuilder(
              builder: (context, setState) => Directionality(
                textDirection: TextDirection.rtl,
                child: Padding(
                  padding: const EdgeInsets.all(12),
                  child: SupervisorTechnicianPicker(
                    workers: workers,
                    isArabic: true,
                    department: department,
                    employeeId: employee,
                    onDepartmentChanged: (value) =>
                        setState(() => department = value),
                    onEmployeeChanged: (value) =>
                        setState(() => employee = value),
                  ),
                ),
              ),
            ),
          ),
        ),
      );
      expect(dropdown(tester, technicianKey).onChanged, isNull);
      await choose(tester, departmentKey, 'الأمن والسلامة');
      expect(
        options(tester, technicianKey),
        unorderedEquals(['tech-1', 'tech-2']),
      );
      await choose(tester, technicianKey, 'أحمد خالد (tech-1)');
      expect(employee, 'tech-1');
      await choose(tester, departmentKey, 'الكهرباء');
      expect(employee, isNull);
      expect(dropdown(tester, technicianKey).value, isNull);
      expect(options(tester, technicianKey), ['tech-3']);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'Assignment dialog save requires a technician from the selected team',
    (tester) async {
      phone(tester);
      await dashboard(tester);
      final assignment = find.byKey(
        const ValueKey('supervisor_assign_SOS-test'),
      );
      await tester.ensureVisible(assignment);
      await tester.tap(assignment);
      await tester.pumpAndSettle();
      expect(
        tester.widget<ElevatedButton>(find.byKey(saveKey)).onPressed,
        isNull,
      );
      await choose(tester, departmentKey, 'الكهرباء');
      expect(
        tester.widget<ElevatedButton>(find.byKey(saveKey)).onPressed,
        isNull,
      );
      await choose(tester, technicianKey, 'يوسف محمود');
      expect(
        tester.widget<ElevatedButton>(find.byKey(saveKey)).onPressed,
        isNotNull,
      );
      await choose(tester, departmentKey, 'الأمن والسلامة');
      expect(
        tester.widget<ElevatedButton>(find.byKey(saveKey)).onPressed,
        isNull,
      );
      final cancel = find.byKey(const ValueKey('supervisor_assignment_cancel'));
      await tester.ensureVisible(cancel);
      await tester.tap(cancel);
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );

  testWidgets(
    'Unassigned details use actual data, not a fabricated department',
    (tester) async {
      phone(tester);
      await dashboard(tester);
      final details = find.byKey(const ValueKey('supervisor_details_SOS-test'));
      await tester.ensureVisible(details);
      await tester.tap(details);
      await tester.pumpAndSettle();
      expect(find.text('المعلومات الأساسية'), findsOneWidget);
      expect(find.text('غير محدد'), findsOneWidget);
      expect(find.text('تعديل الإسناد'), findsNothing);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );

  testWidgets('Inspection keeps all five checks and requires an actual photo', (
    tester,
  ) async {
    phone(tester, width: 390);
    await dashboard(tester, taskStatus: 'Completed');
    final inspect = find.text('فحص الإصلاح');
    await tester.ensureVisible(inspect);
    await tester.tap(inspect);
    await tester.pumpAndSettle();
    expect(find.byType(CheckboxListTile), findsNWidgets(5));
    expect(find.text('صورة الفحص (مطلوبة)'), findsOneWidget);
    final submit = find.byKey(const ValueKey('supervisor_inspection_submit'));
    await tester.ensureVisible(submit);
    await tester.pumpAndSettle();
    await tester.tap(submit);
    await tester.pumpAndSettle();
    expect(find.text('التقط صورة من الموقع أولاً.'), findsOneWidget);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox.shrink());
  });
}

