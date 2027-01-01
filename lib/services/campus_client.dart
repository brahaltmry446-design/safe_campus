import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;

import 'package:image_picker/image_picker.dart' show XFile;
import 'package:http_parser/http_parser.dart';

typedef Json = Map<String, dynamic>;

enum CampusRole { student, technician, supervisor }

class CampusUser {
  const CampusUser(this.id, this.name, this.role, {this.adminLevel});

  final String id;
  final String name;
  final CampusRole role;
  final String? adminLevel;

  bool get canAccessAdminDashboard =>
      role == CampusRole.supervisor &&
      (adminLevel == 'admin' || adminLevel == 'super_admin');

  factory CampusUser.fromResponse(Json data) {
    final user = data['user'];
    if (user is! Json) {
      throw const ApiException('Invalid user data');
    }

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

    final rawAdminLevel = role == CampusRole.supervisor
        ? user['adminLevel'] ?? user['AdminLevel']
        : null;

    final adminLevel = rawAdminLevel is String
        ? rawAdminLevel.trim().toLowerCase()
        : null;

    return CampusUser(
      _text(id is int ? id.toString() : id),
      _text(name),
      role,
      adminLevel: adminLevel,
    );
  }
}

String _text(Object? value) {
  if (value is String && value.trim().isNotEmpty) return value.trim();
  throw const ApiException('Invalid server response');
}

bool _isPrivateLanHost(String host) {
  final parts = host.split('.');
  if (parts.length != 4) return false;
  final octets = parts.map(int.tryParse).toList();
  if (octets.any((o) => o == null || o < 0 || o > 255)) return false;
  final a = octets[0]!;
  final b = octets[1]!;
  return a == 10 || (a == 172 && b >= 16 && b <= 31) || (a == 192 && b == 168);
}

class ApiException implements Exception {
  const ApiException(this.message, [this.status]);
  final String message;
  final int? status;

  @override
  String toString() => message;
}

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
  http.Client _client;
  String? _token;
  final String mode;
  CampusUser? _user;
  CampusUser? get user => _user;
  bool _legacy = false;
  bool get legacy => _legacy;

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
    if (user.role.name != role) {
      throw const ApiException('Unexpected user role');
    }
    final token = _text(data['token'] ?? data['accessToken']);
    final legacy = _legacyResponse(data);
    await store.write(token);
    _token = token;
    _legacy = legacy;
    _user = user;
    onSessionChanged(user);
    return user;
  }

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
    } catch (_) {}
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
    String floorLevel = '',
    String roomOrDetails = '',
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
        'floorLevel': floorLevel.trim(),
        'roomOrDetails': roomOrDetails.trim(),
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
          data['locations'] ??
          data['categories'] ??
          data['items'] ??
          data['data'];
      if (values is List && values.every((e) => e is Json)) {
        return values.cast<Json>();
      }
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
    if (!public && token == null) {
      throw const ApiException('Please sign in', 401);
    }
    final uri = Uri.parse(
      '$baseUrl$path',
    ).replace(queryParameters: query == null || query.isEmpty ? null : query);
    final isAllowedLocalHttp =
        allowLocalHttp &&
        uri.scheme == 'http' &&
        (const {'localhost', '127.0.0.1', '10.0.2.2'}.contains(uri.host) ||
            _isPrivateLanHost(uri.host));
    if (uri.host.isEmpty ||
        uri.userInfo.isNotEmpty ||
        !(uri.scheme == 'https' || isAllowedLocalHttp)) {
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
          .timeout(const Duration(seconds: 30));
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

  Future<String> uploadImage(XFile imageFile) async {
    final token = _token;

    if (token == null || _user == null) {
      throw const ApiException('Please sign in', 401);
    }

    final uri = Uri.parse('$baseUrl/upload');

    final isAllowedLocalHttp =
        allowLocalHttp &&
        uri.scheme == 'http' &&
        (const {'localhost', '127.0.0.1', '10.0.2.2'}.contains(uri.host) ||
            _isPrivateLanHost(uri.host));

    if (uri.host.isEmpty ||
        uri.userInfo.isNotEmpty ||
        !(uri.scheme == 'https' || isAllowedLocalHttp)) {
      throw const ApiException('A valid server URL is required');
    }

    final request = http.MultipartRequest('POST', uri);

    request.headers['Accept'] = 'application/json';
    request.headers['Authorization'] = 'Bearer $token';

    if (_legacy) {
      request.headers['x-user-role'] = _user!.role.name;
    }

    // القراءة كـ bytes تعمل على الويب والموبايل (fromPath لا يعمل على الويب).
    final mime = imageFile.mimeType ?? '';
    final subtype = mime.startsWith('image/')
        ? mime.substring(6)
        : _imageSubtype(imageFile.name);
    request.files.add(
      http.MultipartFile.fromBytes(
        'image',
        await imageFile.readAsBytes(),
        filename: 'upload.$subtype',
        contentType: MediaType('image', subtype),
      ),
    );

    try {
      final streamedResponse = await _client
          .send(request)
          .timeout(const Duration(seconds: 60));

      final response = await http.Response.fromStream(streamedResponse);

      if (token != _token) {
        throw const ApiException('Session changed');
      }

      if (response.statusCode == 401) {
        await _clear();
      }

      final data = response.body.isNotEmpty ? jsonDecode(response.body) : null;

      if (response.statusCode < 200 || response.statusCode >= 300) {
        final message = data is Map ? data['message'] : null;

        throw ApiException(
          message is String ? message : 'Image upload failed',
          response.statusCode,
        );
      }

      if (data is! Map || data['imageUrl'] is! String) {
        throw const ApiException('Invalid image upload response');
      }

      return data['imageUrl'] as String;
    } on TimeoutException {
      throw const ApiException('Image upload timed out');
    } on http.ClientException {
      throw const ApiException('Cannot reach the server');
    }
  }

  String _imageSubtype(String path) {
    final extension = path.split('.').last.toLowerCase();

    switch (extension) {
      case 'png':
        return 'png';
      case 'webp':
        return 'webp';
      case 'jpg':
      case 'jpeg':
      default:
        return 'jpeg';
    }
  }

  void replaceClientForTesting(http.Client client) {
    _client.close();
    _client = client;
  }

  void close() => _client.close();
}
