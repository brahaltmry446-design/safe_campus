import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:safe_campus/screens/statistics_screen.dart';
import 'package:safe_campus/services/campus_client.dart' show ApiException, Json;
import 'package:safe_campus/services/supervisor_statistics_api.dart';
import 'package:safe_campus/widgets/supervisor_design.dart';
import 'package:safe_campus/supervisor_dashboard_screen.dart';

Json dataFor(int days, {int total = 8}) => {
  'period': {'days': days, 'start': '2026-12-01', 'end': '2026-12-30'},
  'reports': {
    'total': total, 'resolved': total == 0 ? 0 : 4, 'emergency': total == 0 ? 0 : 2,
    'resolutionRate': total == 0 ? null : 50.0,
    'averageRepairHours': total == 0 ? null : 12.5,
    'repairSamples': total == 0 ? 0 : 4,
    'statuses': [{'label': 'Resolved', 'count': total == 0 ? 0 : 4}],
    'severity': [{'label': 'High', 'count': total == 0 ? 0 : 2}],
    'buildings': [{'label': 'كلية الهندسة', 'count': total == 0 ? 0 : 4}],
    'categories': [{'label': 'مبانٍ', 'count': total == 0 ? 0 : 4}],
    'trend': [{'start': '2026-12-01', 'end': '2026-12-07',
      'count': total, 'resolved': total == 0 ? 0 : 4}],
  },
  'quality': {'count': total == 0 ? 0 : 2, 'average': total == 0 ? null : 4.5,
    'stars': [{'stars': 4, 'count': total == 0 ? 0 : 1}, {'stars': 5, 'count': total == 0 ? 0 : 1}]},
  'technicians': total == 0 ? [] : [
    {'name': 'فني تجريبي', 'team': 'الصيانة', 'totalTasks': 4, 'verifiedTasks': 3,
      'awaitingInspection': 1, 'ratings': 2, 'averageRating': 4.5}
  ],
  'periodic': {'total': total == 0 ? 0 : 4, 'due': total == 0 ? 0 : 4,
    'approved': total == 0 ? 0 : 2, 'overdue': total == 0 ? 0 : 1,
    'completionRate': total == 0 ? null : 50.0,
    'statuses': [{'label': 'Approved', 'count': total == 0 ? 0 : 2}]},
};

class FakeStats implements SupervisorStatisticsGateway {
  final calls = <int>[];
  bool fail = false;
  bool empty = false;
  int? failureStatus;
  Json? response;
  final pending = <int, Completer<Json>>{};

  @override
  Future<Json> load(int days) async {
    calls.add(days);
    if (fail) throw ApiException('Offline', failureStatus);
    if (pending.containsKey(days)) return pending[days]!.future;
    if (response != null) return response!;
    return dataFor(days, total: empty ? 0 : days == 7 ? 7 : 8);
  }
}

Future<void> open(WidgetTester tester, FakeStats fake,
    {double width = 320, bool isArabic = true}) async {
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = Size(width, 780);
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  await tester.pumpWidget(MaterialApp(
    builder: (context, child) => MediaQuery(
      data: MediaQuery.of(context).copyWith(textScaler: const TextScaler.linear(1.25)),
      child: child!,
    ),
    home: SupervisorStatisticsScreen(isArabic: isArabic, gateway: fake),
  ));
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('actual snapshot and chart cards fit 320-wide display', (tester) async {
    final fake = FakeStats();
    await open(tester, fake);
    expect(fake.calls, [30]);
    expect(find.text('إجمالي البلاغات'), findsOneWidget);
    expect(find.text('12.5 س'), findsOneWidget);
    expect(find.byKey(const ValueKey('statistics_trend')), findsOneWidget);
    final quality = find.byKey(const ValueKey('statistics_quality'));
    await tester.ensureVisible(quality);
    await tester.pumpAndSettle();
    expect(find.text('4.5 / 5'), findsOneWidget);
    final periodic = find.byKey(const ValueKey('statistics_periodic'));
    await tester.ensureVisible(periodic);
    await tester.pumpAndSettle();
    expect(find.text('متأخرة: 1'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('period filter requests fresh server data', (tester) async {
    final fake = FakeStats();
    await open(tester, fake);
    await tester.tap(find.byKey(const ValueKey('statistics_days_7')));
    await tester.pumpAndSettle();
    expect(fake.calls, [30, 7]);
    final cards = tester.widgetList<SupervisorStatCard>(find.byType(SupervisorStatCard));
    expect(cards.first.value, '7');
    expect(tester.takeException(), isNull);
  });

  testWidgets('error has retry; no made-up metrics', (tester) async {
    final fake = FakeStats()..fail = true;
    await open(tester, fake);
    expect(find.byType(SupervisorStatCard), findsNothing);
    expect(find.text('تعذر تحميل الإحصائيات من الخادم.'), findsOneWidget);
    fake.fail = false;
    await tester.tap(find.text('إعادة المحاولة'));
    await tester.pumpAndSettle();
    expect(find.byType(SupervisorStatCard), findsNWidgets(6));
  });

  testWidgets('empty data does not represent zero ratings or percentages', (tester) async {
    await open(tester, FakeStats()..empty = true);
    final cards = tester.widgetList<SupervisorStatCard>(find.byType(SupervisorStatCard)).toList();
    expect(cards[0].value, '0');
    expect(cards[1].value, '—');
    expect(cards[3].value, '—');
    expect(cards[4].value, '—');
    expect(cards[5].value, '—');
  });

  testWidgets('late older data cannot overwrite new period', (tester) async {
    final fake = FakeStats();
    await open(tester, fake, width: 390);
    fake.pending[7] = Completer<Json>();
    await tester.tap(find.byKey(const ValueKey('statistics_days_7')));
    await tester.pump();
    await tester.tap(find.byKey(const ValueKey('statistics_days_90')));
    await tester.pumpAndSettle();
    fake.pending[7]!.complete(dataFor(7, total: 7));
    await tester.pumpAndSettle();
    expect(fake.calls, [30, 7, 90]);
    final cards = tester.widgetList<SupervisorStatCard>(find.byType(SupervisorStatCard));
    expect(cards.first.value, '8');
  });

  testWidgets('404 includes actionable endpoint diagnosis', (tester) async {
    await open(tester, FakeStats()..fail = true..failureStatus = 404);
    expect(find.textContaining('(404)'), findsOneWidget);
    expect(find.byType(SupervisorStatCard), findsNothing);
  });

  testWidgets('unavailable modules do not conceal core report data', (tester) async {
    final data = dataFor(30);
    data['availability'] = {'repairs': false, 'quality': false, 'periodic': false};
    data['reports']['averageRepairHours'] = null;
    data['reports']['repairSamples'] = null;
    data['quality'] = {'count': null, 'average': null, 'stars': []};
    data['periodic'] = {'total': null, 'completionRate': null, 'statuses': []};
    data['technicians'] = [];
    await open(tester, FakeStats()..response = data);
    final cards = tester.widgetList<SupervisorStatCard>(find.byType(SupervisorStatCard)).toList();
    expect(cards.first.value, '8');
    expect(cards[3].value, '—');
    expect(cards[4].value, '—');
    expect(cards[5].value, '—');
    expect(find.textContaining('بعض المؤشرات غير متاحة'), findsOneWidget);
    expect(find.text('تعذر تحميل بيانات هذا القسم حالياً.'), findsNWidgets(3));
    expect(tester.takeException(), isNull);
  });

  testWidgets('dashboard exposes the analytics destination', (tester) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(390, 780);
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(MaterialApp(home: SupervisorDashboardScreen(
      supervisorId: 'supervisor', userName: 'مشرف', loadReports: () async => [],
    )));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('supervisor_statistics')), findsNothing);
    expect(find.byKey(const ValueKey('supervisor_periodic_inspections')), findsNothing);
    expect(find.byKey(const ValueKey('supervisor_tab_4')), findsOneWidget);
    expect(find.byKey(const ValueKey('supervisor_tab_5')), findsOneWidget);
    expect(find.byKey(const ValueKey('supervisor_tab_1')), findsNothing);
    await tester.pumpWidget(const SizedBox.shrink());
  });
}
