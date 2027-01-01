import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

import '../lib/home_screen.dart';
import '../lib/main.dart';
import '../lib/services/campus_client.dart';
import '../lib/services/api_service.dart';
import '../lib/services/session.dart';
import '../lib/staff_dashboard_screen.dart';
import '../lib/supervisor_dashboard_screen.dart';

import 'package:geolocator/geolocator.dart';
import 'package:geolocator_platform_interface/geolocator_platform_interface.dart';

class _MemoryStore implements TokenStore {
  String? value;
  @override
  Future<void> write(String token) async {
    value = token;
  }

  @override
  Future<String?> read() async => value;
  @override
  Future<void> delete() async {
    value = null;
  }
}

http.Response _reply(Object data, [int code = 200]) => http.Response.bytes(
  utf8.encode(jsonEncode(data)),
  code,
  headers: {'content-type': 'application/json'},
);
Json _account(String role) => {
  'role': role,
  'user': {'id': 'A1', 'name': 'عبود'},
};

class _FakeGeolocatorPlatform extends GeolocatorPlatform {
  @override
  Future<bool> isLocationServiceEnabled() async => true;

  @override
  Future<LocationPermission> checkPermission() async =>
      LocationPermission.whileInUse;

  @override
  Future<LocationPermission> requestPermission() async =>
      LocationPermission.whileInUse;

  @override
  Future<Position> getCurrentPosition({
    LocationSettings? locationSettings,
  }) async {
    return Position(
      longitude: 35.9106,
      latitude: 31.9539,
      timestamp: DateTime.now(),
      accuracy: 10,
      altitude: 800,
      altitudeAccuracy: 1,
      heading: 0,
      headingAccuracy: 1,
      speed: 0,
      speedAccuracy: 0,
    );
  }
}

void main() {
  late _MemoryStore store;
  late CampusUser? user;
  CampusClient create(MockClientHandler handler) {
    final service = CampusClient(
      baseUrl: 'https://example.invalid/api',
      store: store,
      onSessionChanged: (value) => user = value,
      client: MockClient(handler),
    );
    addTearDown(service.close);
    return service;
  }

  setUp(() {
    store = _MemoryStore();
    user = null;
  });

  test(
    'login stores the token, verifies it after restart and clears it on logout',
    () async {
      final first = create((req) async {
        expect(req.url.path, '/api/auth/login');
        expect(req.headers['Authorization'], isNull);
        expect(jsonDecode(req.body)['identifier'], 'A1');
        return _reply({..._account('student'), 'token': 'test-session'});
      });
      await first.login(
        identifier: ' A1 ',
        password: 'test-only',
        role: 'student',
      );
      expect(user!.name, 'عبود');
      expect(store.value, 'test-session');
      final restarted = create((req) async {
        expect(req.url.path, '/api/auth/me');
        expect(req.headers['Authorization'], 'Bearer test-session');
        return _reply(_account('student'));
      });
      expect((await restarted.restoreSession())!.role, CampusRole.student);
      await restarted.logout();
      expect(store.value, isNull);
      expect(user, isNull);
      await expectLater(restarted.getReports(), throwsA(isA<ApiException>()));
    },
  );

  test(
    'an expired token is removed and a network failure keeps a saved token',
    () async {
      store.value = 'saved';
      final offline = create(
        (_) async => throw http.ClientException('offline'),
      );
      await expectLater(offline.restoreSession(), throwsA(isA<ApiException>()));
      expect(store.value, 'saved');
      expect(user, isNull);
      final expired = create((_) async => _reply({'error': 'Expired'}, 401));
      expect(await expired.restoreSession(), isNull);
      expect(store.value, isNull);
    },
  );

  test('unknown and mismatched roles never open a dashboard', () async {
    for (final r in ['admin', 'supervisor']) {
      final bad = create(
        (_) async => _reply({..._account(r), 'token': 'test'}),
      );
      await expectLater(
        bad.login(identifier: 'A1', password: 'test-only', role: 'student'),
        throwsA(isA<ApiException>()),
      );
      expect(user, isNull);
      expect(store.value, isNull);
    }
  });

  test('backend errors and non-JSON failures retain the status', () async {
    for (final response in [
      _reply({'error': 'Invalid credentials'}, 401),
      http.Response('server down', 503),
    ]) {
      final failed = create((_) async => response);
      await expectLater(
        failed.login(identifier: 'A1', password: 'test-only', role: 'student'),
        throwsA(
          isA<ApiException>()
              .having((e) => e.status, 'code', response.statusCode)
              .having(
                (e) => e.message,
                'reason',
                response.statusCode == 401 ? 'Invalid credentials' : 'HTTP 503',
              ),
        ),
      );
    }
  });

  test(
    'protected requests use the expected API paths, fields and session',
    () async {
      store.value = 'active';
      final client = create((req) async {
        expect(req.headers['Authorization'], 'Bearer active');
        expect(req.headers.containsKey('x-user-role'), isFalse);
        switch ('${req.method} ${req.url.path}') {
          case 'GET /api/auth/me':
            return _reply(_account('student'));
          case 'POST /api/reports':
            final body = jsonDecode(req.body);
            expect(body['locationId'], 1);
            expect(body['categoryId'], 2);
            expect(body['description'], 'تجربة');
            expect(body['photoUrls'], isEmpty);
            expect(body.containsKey('studentId'), isFalse);
            return _reply({'ReportID': 'R1'}, 201);
          case 'GET /api/tasks':
            return _reply([]);
          case 'POST /api/tasks':
            return _reply({'TaskID': 'T1'}, 201);
          case 'PATCH /api/reports/R1/status':
            expect(jsonDecode(req.body)['status'], 'In Progress');
            return _reply({'CurrentStatus': 'In Progress'});
          case 'GET /api/notifications':
            return _reply([
              {'IsRead': true},
              {'IsRead': false},
            ]);
          default:
            throw StateError(req.url.toString());
        }
      });
      await client.restoreSession();
      expect(
        (await client.createReport(
          locationId: 1,
          categoryId: 2,
          description: 'تجربة',
        ))['ReportID'],
        'R1',
      );
      expect(await client.getMaintenanceTasks(), isEmpty);
      expect(
        (await client.assignMaintenanceTask(
          reportId: 'R1',
          employeeId: 'E1',
          deadlineIso: '2027-01-01T10:00:00Z',
        ))['TaskID'],
        'T1',
      );
      await client.updateReportStatus(reportId: 'R1', status: 'in_progress');
      expect(await client.getNotifications(unreadOnly: true), hasLength(1));
    },
  );

  test(
    'older response shapes retain the employee ID and map worker to technician',
    () async {
      final c = create((req) async {
        if (req.url.path.endsWith('logout')) return _reply({});
        return _reply({
          'data': {
            'accessToken': 'example',
            'user': {'Role': 'worker', 'FullName': 'فنّي', 'EmployeeID': 17},
          },
        });
      });
      final u = await c.login(
        identifier: '17',
        password: 'test',
        role: 'technician',
      );
      expect(c.legacy, isTrue);
      expect(u.id, '17');
      expect(u.name, 'فنّي');
      expect(u.role, CampusRole.technician);
      await c.logout();
      expect(store.value, isNull);
    },
  );

  test('login response without token cannot start a session', () async {
    final c = create((req) async => _reply(_account('student')));
    await expectLater(
      c.login(identifier: 'A1', password: 'test', role: 'student'),
      throwsA(isA<ApiException>()),
    );
    expect(user, isNull);
  });

    void useServer(MockClientHandler fn) {
    api.replaceClientForTesting(MockClient(fn));
    }

  test(
    'a rejected request clears the active account and persisted session',
    () async {
      final client = create((req) async {
        if (req.url.path.endsWith('/login'))
          return _reply({..._account('student'), 'token': 'short'});
        return _reply({'error': 'Expired'}, 401);
      });
      await client.login(identifier: 'A1', password: 'demo', role: 'student');
      await expectLater(client.getReports(), throwsA(isA<ApiException>()));
      expect(store.value, isNull);
      expect(user, isNull);
    },
  );

  test('legacy task routes send the verified account and preserve the parts payload', () async {
    FlutterSecureStorage.setMockInitialValues({});
    var saved = false;
    useServer((req) async {
      if (req.url.path.endsWith('/login'))
        return _reply({
          'role': 'worker',
          'accessToken': 'sample',
          'user': {'FullName': 'فني', 'EmployeeID': 17},
        });
      expect(req.headers['Authorization'], 'Bearer sample');
      if (req.url.path.endsWith('/logout')) return _reply({});
      expect(req.headers['x-user-role'], 'technician');
      if (req.method == 'GET') {
        expect(req.url.path, '/api/maintenance/tasks');
        expect(req.url.queryParameters['employeeId'], '17');
        return _reply({
          'tasks': [
            {'TaskID': 'T1'},
          ],
        });
      }
      expect(req.url.path, '/api/maintenance/tasks/T1/complete');
      expect(jsonDecode(req.body)['consumedParts'].single['quantity'], 2);
      saved = true;
      return _reply({'ok': true});
    });
    await ApiService.login(
      identifier: '17',
      password: 'test',
      role: 'technician',
    );
    expect(
      (await ApiService.getMaintenanceTasks(employeeId: 'other'))
          .single['TaskID'],
      'T1',
    );
    await ApiService.completeMaintenanceTask(
      taskId: 'T1',
      status: 'Completed',
      consumedParts: [
        {'partName': 'قاطع', 'quantity': 2},
      ],
    );
    expect(saved, isTrue);
    await ApiService.logout();
  });

  testWidgets(
    'restore student, select server category and location, submit Arabic report',
    (tester) async {

      final originalGeolocator = GeolocatorPlatform.instance;
        GeolocatorPlatform.instance = _FakeGeolocatorPlatform();
        addTearDown(() {
        GeolocatorPlatform.instance = originalGeolocator;
      });

      FlutterSecureStorage.setMockInitialValues({});
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      Json? submitted;
      useServer((req) async {
        expect(req.headers['Authorization'], 'Bearer stored');
        switch (req.url.path) {
          case '/api/auth/me':
            return _reply(_account('student'));
          case '/api/categories':
            return _reply([
              {'CategoryID': 71, 'CategoryName': 'كهرباء'},
            ]);
          case '/api/locations':
            return _reply([
              {
                'LocationID': 11,
                'BuildingName': 'الهندسة',
                'FloorLevel': '1',
                'RoomOrDetails': 'A01',
              },
            ]);
          case '/api/reports':
            if (req.method == 'GET') return _reply([]);
            submitted = jsonDecode(req.body) as Json;
            return _reply({'ReportID': 'R1'}, 201);
          default:
            throw StateError(req.url.path);
        }
      });
      await api.store.write('stored');
      addTearDown(() async { if (api.user != null) await ApiService.logout(); });
      await tester.pumpWidget(const SafeCampusPrototypeApp());
      await tester.pump(const Duration(seconds: 2));
      await tester.pump();
      Future<void> press(Finder target) async {
        await tester.pump(const Duration(milliseconds: 400));
        await Scrollable.ensureVisible(tester.element(target), alignment: 0.5);
        await tester.pump();
        await tester.tap(target);
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 600));
        await tester.pump();
      }

      await press(find.text('الإبلاغ عن خطر جديد'));
      await press(find.text('كهرباء'));
      await press(find.text('متابعة'));
      await tester.enterText(find.byType(TextFormField).first, 'عنوان');
      await press(find.byType(DropdownButtonFormField<int>));
      await press(find.textContaining('A01').last);
      await tester.enterText(find.byType(TextFormField).at(1), 'وصف');
      await press(find.text('تحديد موقعي الحالي (GPS)'));
      await press(find.text('إرسال البلاغ'));
      expect(
        submitted?['description'],
        'وصف (تفاصيل الموقع: عنوان)',
      );
      expect(submitted?['categoryId'], 71);
      expect(submitted?['locationId'], 11);
      expect(submitted?.containsKey('studentId'), isFalse);
      expect(find.text('تم إرسال البلاغ بنجاح!'), findsOneWidget);
      await ApiService.logout();
      await tester.pump();
      expect(find.byType(EnhancedLoginScreen), findsOneWidget);
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );

  testWidgets('the three roles open the right screen and can sign out', (
    tester,
  ) async {
    FlutterSecureStorage.setMockInitialValues({});
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    useServer((req) async {
      if (req.method == 'GET') {
        expect(req.headers['Authorization'], startsWith('Bearer synthetic-'));
        expect(req.url.path, anyOf('/api/reports', '/api/tasks'));
        return _reply([]);
      }
      final role = jsonDecode(req.body)['role'] as String;
      return _reply({..._account(role), 'token': 'synthetic-$role'});
    });
    await tester.pumpWidget(const SafeCampusPrototypeApp());
    await tester.pump(const Duration(seconds: 2));
    await tester.pump();
    final roles = <String, Type>{
      'طالب / موظف': StudentHomeScreen,
      'الصيانة': StaffDashboardScreen,
      'مشرف': SupervisorDashboardScreen,
    };
    for (final entry in roles.entries) {
      expect(find.byType(EnhancedLoginScreen), findsOneWidget);
      final role = find.text(entry.key);
      await tester.ensureVisible(role);
      await tester.pumpAndSettle();
      expect(role.hitTestable(), findsOneWidget);
      await tester.tap(role);
      await tester.pumpAndSettle();
      await tester.enterText(find.byKey(const ValueKey('salamtak_login_id')), 'A1');
      await tester.enterText(find.byKey(const ValueKey('salamtak_login_password')), 'synthetic-password');
      FocusManager.instance.primaryFocus?.unfocus();
      final submit = find.byKey(const ValueKey('salamtak_login_submit'));
      await tester.ensureVisible(submit);
      await tester.pumpAndSettle();
      expect(submit.hitTestable(), findsOneWidget);
      await tester.tap(submit);
      await tester.pumpAndSettle();
      expect(find.byType(entry.value), findsOneWidget);
      expect(currentUser.value!.name, 'عبود');
      if (entry.value == StaffDashboardScreen) {
        expect(
          tester
              .widget<StaffDashboardScreen>(find.byType(entry.value))
              .employeeId,
          'A1',
        );
      }
      if (entry.value == SupervisorDashboardScreen) {
        expect(
          tester
              .widget<SupervisorDashboardScreen>(find.byType(entry.value))
              .supervisorId,
          'A1',
        );
      }
      if (entry.value == SupervisorDashboardScreen) {
        // Supervisor retains the header sign-out action.
        final logout = find.byTooltip('تسجيل الخروج');
        expect(logout.hitTestable(), findsOneWidget);
        await tester.tap(logout);
      } else {
        // Student and technician use their current profile navigation.
        final profile = find.byKey(ValueKey(
          entry.value == StudentHomeScreen ? 'student_tab_3' : 'staff_tab_3',
        ));
        expect(profile.hitTestable(), findsOneWidget);
        await tester.tap(profile);
        await tester.pumpAndSettle();
        final logout = find.text('تسجيل الخروج');
        await Scrollable.ensureVisible(tester.element(logout), alignment: .5);
        await tester.pumpAndSettle();
        expect(logout.hitTestable(), findsOneWidget);
        await tester.tap(logout);
        await tester.pumpAndSettle();
        final confirmation = find.descendant(
          of: find.byType(AlertDialog), matching: find.text('خروج'),
        );
        expect(confirmation.hitTestable(), findsOneWidget);
        await tester.tap(confirmation);
      }
      await tester.pumpAndSettle();
      expect(currentUser.value, isNull);
      expect(await api.store.read(), isNull);
    }
    await tester.pumpWidget(const SizedBox.shrink());
  });
}
