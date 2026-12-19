import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;

typedef Json = Map<String, dynamic>;

enum CampusRole { student, technician, supervisor }

class CampusUser {
  const CampusUser(this.id, this.name, this.role);
  final String id;
  final String name;
  final CampusRole role;

  factory CampusUser.fromResponse(Json data) {
    final user = data['user'];
    if (user is! Json) throw const ApiException('Invalid user data');
    final raw = data['role'] ?? user['role'] ?? user['Role'];
    final role = switch (raw?.toString().trim().toLowerCase()) {
      'student' => CampusRole.student,
      'technician' || 'worker' => CampusRole.technician,
      'supervisor' => CampusRole.supervisor,
      _ => throw const ApiException('Unknown user role'),
    };
    final id =
        switch (role) {
          CampusRole.student => user['StudentID'] ?? user['studentId'],
          CampusRole.technician => user['EmployeeID'] ?? user['employeeId'],
          CampusRole.supervisor =>
            user['SupervisorID'] ??
                user['supervisorId'] ??
                user['EmployeeID'] ??
                user['employeeId'],
        } ??
        user['id'];
    final name = user['name'] ?? user['fullName'] ?? user['FullName'];
    return CampusUser(_text(id is int ? id.toString() : id), _text(name), role);
  }
}

String _text(Object? value) {
  if (value is String && value.trim().isNotEmpty) return value.trim();
  throw const ApiException('Invalid server response');
}

class ApiException implements Exception {
  const ApiException(this.message, [this.status]);
  final String message;
  final int? status;

  @override
  String toString() => message;
}

// تخزين الرمز منفصل عن طلبات HTTP حتى نقدر نختبر الاتصال دون جهاز.
abstract interface class TokenStore {
  Future<String?> read();
  Future<void> write(String token);
  Future<void> delete();
}

class CampusClient {
  CampusClient({
    required this.baseUrl,
    required this.store,
    required this.onSessionChanged,
    this.allowLocalHttp = false,
    this.mode = const String.fromEnvironment('API_MODE', defaultValue: 'auto'),
    http.Client? client,
  }) : _client = client ?? http.Client();

  final String baseUrl;
  final bool allowLocalHttp;
  final TokenStore store;
  final void Function(CampusUser?) onSessionChanged;
  final http.Client _client;
  String? _token;
  final String mode;
  CampusUser? _user;
  CampusUser? get user => _user;
  bool _legacy = false;
  bool get legacy => _legacy;

  // اختيار المسارات مرة واحدة من رد المصادقة. لا نكرر طلب كتابة على مسار آخر.
  bool _legacyResponse(Json data) {
    final record = data['user'];
    return switch (mode) {
      'legacy' => true,
      'v2' => false,
      'auto' =>
        !(record is Json &&
            record['id'] != null &&
            record['name'] != null &&
            data['role'] != null),
      _ => throw const ApiException('Invalid API_MODE'),
    };
  }

  Json _account(Json payload) {
    final nested = payload['data'];
    return nested is Json ? {...payload, ...nested} : payload;
  }

  Future<CampusUser> login({
    required String identifier,
    required String password,
    required String role,
  }) async {
    final data = _account(
      await _object(
        'POST',
        '/auth/login',
        public: true,
        body: {
          'identifier': identifier.trim(),
          'password': password,
          'role': role,
        },
      ),
    );
    final user = CampusUser.fromResponse(data);
    if (user.role.name != role)
      throw const ApiException('Unexpected user role');
    final token = _text(data['token'] ?? data['accessToken']);
    final legacy = _legacyResponse(data);
    // لا نحفظ كلمة المرور أو بيانات يكتبها المستخدم بدل اسم الحساب.
    await store.write(token);
    _token = token;
    _legacy = legacy;
    _user = user;
    onSessionChanged(user);
    return user;
  }

  // لا نفتح لوحة المستخدم قبل التحقق من الرمز المحفوظ لدى السيرفر.
  Future<CampusUser?> restoreSession() async {
    final saved = await store.read();
    if (saved == null || saved.isEmpty) return null;
    _token = saved;
    try {
      final data = _account(await _object('GET', '/auth/me'));
      final user = CampusUser.fromResponse(data);
      if (_token != saved) return null;
      _legacy = _legacyResponse(data);
      _user = user;
      onSessionChanged(user);
      return user;
    } on ApiException catch (e) {
      if (e.status == 401) return null;
      if (e.status == 404 || e.status == 403) {
        await _clear();
        return null;
      }
      _token = null;
      rethrow;
    }
  }

  Future<void> logout() async {
    // V2 لا يحتوي على مسار logout. نلغي الجلسة محلياً في كل الأحوال.
    final old = _token;
    if (_legacy && old != null) {
      unawaited(_notifyLogout(old));
    }
    await _clear();
  }

  Future<void> _notifyLogout(String token) async {
    try {
      final request = http.Request('POST', Uri.parse('$baseUrl/auth/logout'))
        ..followRedirects = false
        ..headers['Authorization'] = 'Bearer $token';
      await _client
          .send(request)
          .then(http.Response.fromStream)
          .timeout(const Duration(seconds: 4));
    } catch (_) {
      // Server unavailable. Local sign-out is independent of this request.
    }
  }

  Future<void> _clear() async {
    _token = null;
    _user = null;
    _legacy = false;
    try {
      await store.delete();
    } finally {
      onSessionChanged(null);
    }
  }

  Future<Json> checkHealth() => _object('GET', '/health', public: true);
  Future<List<Json>> getLocations() => fetchRows('/locations');
  Future<List<Json>> getCategories() => fetchRows('/categories');

  Future<List<Json>> getReports({String? status, bool? isEmergency}) async {
    final rows = await fetchRows(
      '/reports',
      query: {
        if (status != null && status.trim().isNotEmpty)
          'status': _status(status),
      },
    );
    // السيرفر الحالي يتجاهل فلتر الطوارئ. نفلتر الصفحة التي أرجعها.
    return isEmergency == null
        ? rows
        : rows.where((r) => r['IsEmergency'] == isEmergency).toList();
  }

  Future<Json> getReport(String reportId) =>
      _object('GET', '/reports/${Uri.encodeComponent(reportId)}');

  Future<Json> createReport({
    required int locationId,
    required int categoryId,
    required String description,
    String riskLevel = 'Medium',
    bool isEmergency = false,
    double? latitude,
    double? longitude,
    List<String> photoUrls = const [],
  }) {
    if ((latitude == null) != (longitude == null)) {
      throw const ApiException('Both coordinates are required together');
    }
    return _object(
      'POST',
      '/reports',
      body: {
        'locationId': locationId,
        'categoryId': categoryId,
        'description': description.trim(),
        'riskLevel': riskLevel,
        'isEmergency': isEmergency,
        if (latitude != null) 'latitude': latitude,
        if (longitude != null) 'longitude': longitude,
        'photoUrls': photoUrls,
      },
    );
  }

  Future<Json> updateReportStatus({
    required String reportId,
    required String status,
  }) => _object(
    'PATCH',
    '/reports/${Uri.encodeComponent(reportId)}/status',
    body: {'status': _status(status)},
  );

  Future<List<Json>> getMaintenanceTasks() => fetchRows('/tasks');

  Future<Json> assignMaintenanceTask({
    required String reportId,
    required String employeeId,
    required String deadlineIso,
  }) => _object(
    'POST',
    '/tasks',
    body: {
      'reportId': reportId,
      'employeeId': employeeId,
      'deadline': deadlineIso,
    },
  );

  Future<List<Json>> getNotifications({bool unreadOnly = false}) async {
    final rows = await fetchRows('/notifications');
    return unreadOnly ? rows.where((n) => n['IsRead'] == false).toList() : rows;
  }

  static String _status(String value) {
    final key = value.trim().toLowerCase().replaceAll('_', ' ');
    const valid = [
      'Pending',
      'Under Review',
      'Assigned',
      'In Progress',
      'Resolved',
      'Closed',
      'Rejected',
    ];
    return valid.firstWhere(
      (s) => s.toLowerCase() == key,
      orElse: () => throw const ApiException('Invalid status'),
    );
  }

  Future<List<Json>> fetchRows(
    String path, {
    Map<String, String>? query,
  }) async {
    final data = await request('GET', path, query: query);
    if (data is Json) {
      final values =
          data['reports'] ??
          data['tasks'] ??
          data['incidentReports'] ??
          data['incidents'] ??
          data['items'] ??
          data['data'];
      if (values is List && values.every((e) => e is Json))
        return values.cast<Json>();
    }
    if (data is! List || data.any((item) => item is! Json)) {
      throw const ApiException('Expected a list');
    }
    return data.cast<Json>();
  }

  Future<Json> _object(
    String method,
    String path, {
    Json? body,
    bool public = false,
  }) async {
    final data = await request(method, path, body: body, public: public);
    if (data is! Json) throw const ApiException('Expected a JSON object');
    return data;
  }

  Future<Object?> request(
    String method,
    String path, {
    Json? body,
    Map<String, String>? query,
    bool public = false,
  }) async {
    final token = public ? null : _token;
    if (token != null && _user == null && path != '/auth/me') {
      throw const ApiException('Session not verified');
    }
    if (!public && token == null)
      throw const ApiException('Please sign in', 401);
    final uri = Uri.parse(
      '$baseUrl$path',
    ).replace(queryParameters: query == null || query.isEmpty ? null : query);
    if (uri.host.isEmpty ||
        uri.userInfo.isNotEmpty ||
        !(uri.scheme == 'https' ||
            (allowLocalHttp &&
                uri.scheme == 'http' &&
                const {
                  'localhost',
                  '127.0.0.1',
                  '10.0.2.2',
                }.contains(uri.host)))) {
      throw const ApiException('A valid HTTPS server URL is required');
    }
    final req = http.Request(method, uri)..followRedirects = false;
    req.headers['Accept'] = 'application/json';
    if (token != null) req.headers['Authorization'] = 'Bearer $token';
    if (_legacy && token != null && _user != null) {
      req.headers['x-user-role'] = _user!.role.name;
    }
    if (body != null) {
      req.headers['Content-Type'] = 'application/json; charset=utf-8';
      req.bodyBytes = utf8.encode(jsonEncode(body));
    }
    final http.Response response;
    try {
      response = await _client
          .send(req)
          .then(http.Response.fromStream)
          .timeout(const Duration(seconds: 12));
    } on TimeoutException {
      throw const ApiException('Connection timed out');
    } on http.ClientException {
      throw const ApiException('Cannot reach the server');
    }
    if (token != null && token != _token) {
      throw const ApiException('Session changed');
    }
    final code = response.statusCode;
    if (code == 401 && token != null) await _clear();
    final ok = code >= 200 && code < 300;
    Object? data;
    if (response.bodyBytes.isNotEmpty) {
      try {
        data = jsonDecode(utf8.decode(response.bodyBytes));
      } on FormatException {
        if (ok) throw ApiException('Invalid server response', code);
      }
    }
    if (!ok) {
      final error = data is Map ? data['error'] ?? data['message'] : null;
      throw ApiException(error is String ? error : 'HTTP $code', code);
    }
    return data;
  }

  void close() => _client.close();
}
