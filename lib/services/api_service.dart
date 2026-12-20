import 'dart:convert';
import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;

class ApiService {
  static const String _definedApiUrl = String.fromEnvironment('API_BASE_URL');

  /// يُضبط بعد تسجيل الدخول الناجح لإرساله تلقائياً في الترويسات
  static String? authToken;

  static String get baseUrl {
    if (_definedApiUrl.isNotEmpty) {
      return _definedApiUrl;
    }
    if (kIsWeb) {
      return 'http://localhost:5000/api';
    }
    if (Platform.isAndroid) {
      return 'http://10.0.2.2:5000/api';
    }
    if (Platform.isIOS) {
      return 'http://localhost:5000/api';
    }
    return 'http://localhost:5000/api';
  }

  static void setAuthToken(String? token) {
    authToken = (token != null && token.trim().isNotEmpty) ? token.trim() : null;
  }

  static void clearSession() {
    authToken = null;
  }

  static Map<String, String> _headers({String? role}) {
    final headers = <String, String>{
      'Content-Type': 'application/json',
    };
    if (role != null && role.isNotEmpty) {
      headers['x-user-role'] = role;
    }
    if (authToken != null && authToken!.isNotEmpty) {
      headers['Authorization'] = 'Bearer $authToken';
    }
    return headers;
  }

  static Future checkHealth() async {
    final response = await http.get(
      Uri.parse('$baseUrl/health'),
      headers: _headers(),
    );
    return _handleResponse(response);
  }

  static Future login({
    required String identifier,
    required String password,
    String? role,
  }) async {
    final response = await http.post(
      Uri.parse('$baseUrl/auth/login'),
      headers: _headers(role: role),
      body: jsonEncode({
        'identifier': identifier,
        'password': password,
        'role': role,
      }),
    );
    final body = _handleResponse(response);
    if (body is Map) {
      final token = body['token'] ??
          body['accessToken'] ??
          (body['data'] is Map ? (body['data'] as Map)['token'] : null);
      if (token != null && token.toString().isNotEmpty) {
        setAuthToken(token.toString());
      }
    }
    return body;
  }

  static Future logout() async {
    try {
      if (authToken != null && authToken!.isNotEmpty) {
        await http.post(
          Uri.parse('$baseUrl/auth/logout'),
          headers: _headers(),
        );
      }
    } catch (_) {
      // تجاهل أخطاء الشبكة عند إنهاء الجلسة محلياً
    } finally {
      clearSession();
    }
  }

  static Future getReports({
    String? studentId,
    String? status,
    bool? isEmergency,
  }) async {
    final queryParams = <String, String>{};
    if (studentId != null && studentId.isNotEmpty) {
      queryParams['studentId'] = studentId;
    }
    if (status != null && status.isNotEmpty) {
      queryParams['status'] = status;
    }
    if (isEmergency != null) {
      queryParams['isEmergency'] = isEmergency.toString();
    }

    final uri = Uri.parse('$baseUrl/reports').replace(
      queryParameters: queryParams.isEmpty ? null : queryParams,
    );
    final response = await http.get(uri, headers: _headers());
    return _handleResponse(response);
  }

  static Future createReport({
    String? studentId,
    required String buildingName,
    required String floorLevel,
    required String roomOrDetails,
    required String categoryName,
    required String problemDescription,
    String riskLevel = 'Medium',
    bool isEmergency = false,
    double latitude = 0.0,
    double longitude = 0.0,
    List<String> imageUrls = const [],
  }) async {
    final response = await http.post(
      Uri.parse('$baseUrl/reports'),
      headers: _headers(role: 'student'),
      body: jsonEncode({
        'studentId': studentId,
        'buildingName': buildingName,
        'floorLevel': floorLevel,
        'roomOrDetails': roomOrDetails,
        'categoryName': categoryName,
        'problemDescription': problemDescription,
        'riskLevel': riskLevel,
        'isEmergency': isEmergency,
        'latitude': latitude,
        'longitude': longitude,
        'imageUrls': imageUrls,
      }),
    );
    return _handleResponse(response);
  }

  static Future updateReportStatus({
    required String reportId,
    required String status,
  }) async {
    final cleanId = Uri.encodeComponent(reportId.replaceFirst('#', ''));
    final response = await http.patch(
      Uri.parse('$baseUrl/reports/$cleanId/status'),
      headers: _headers(role: 'supervisor'),
      body: jsonEncode({'status': status}),
    );
    return _handleResponse(response);
  }

  static Future getMaintenanceTasks({
    String? employeeId,
    String? supervisorId,
    String? status,
  }) async {
    final queryParams = <String, String>{};
    if (employeeId != null && employeeId.isNotEmpty) {
      queryParams['employeeId'] = employeeId;
    }
    if (supervisorId != null && supervisorId.isNotEmpty) {
      queryParams['supervisorId'] = supervisorId;
    }
    if (status != null && status.isNotEmpty) {
      queryParams['status'] = status;
    }

    final uri = Uri.parse('$baseUrl/maintenance/tasks').replace(
      queryParameters: queryParams.isEmpty ? null : queryParams,
    );
    final response = await http.get(uri, headers: _headers());
    return _handleResponse(response);
  }

  /// يجلب بيانات المهام المتضمنة للفنيين لاستخراج قائمة الفنيين الفعليين من قاعدة البيانات
  static Future getMaintenanceWorkers() async {
    final response = await http.get(
      Uri.parse('$baseUrl/maintenance/tasks'),
      headers: _headers(role: 'supervisor'),
    );
    return _handleResponse(response);
  }

  static Future assignMaintenanceTask({
    required String reportId,
    required String employeeId,
    required String supervisorId,
    required String deadlineIso,
    String? maintenanceNotes,
  }) async {
    final response = await http.post(
      Uri.parse('$baseUrl/maintenance/tasks'),
      headers: _headers(role: 'supervisor'),
      body: jsonEncode({
        'reportId': reportId,
        'employeeId': employeeId,
        'supervisorId': supervisorId,
        'deadline': deadlineIso,
        'maintenanceNotes': maintenanceNotes,
      }),
    );
    return _handleResponse(response);
  }

  static Future acceptMaintenanceTask({
    required String taskId,
    String? employeeId,
    String? maintenanceNotes,
  }) async {
    final Map<String, dynamic> payload = {
      'taskStatus': 'In Progress',
    };
    if (employeeId != null && employeeId.isNotEmpty) {
      payload['employeeId'] = employeeId;
    }
    if (maintenanceNotes != null && maintenanceNotes.isNotEmpty) {
      payload['maintenanceNotes'] = maintenanceNotes;
    }

    final cleanTaskId = Uri.encodeComponent(taskId.replaceFirst('#', ''));
    final response = await http.patch(
      Uri.parse('$baseUrl/maintenance/tasks/$cleanTaskId/complete'),
      headers: _headers(role: 'technician'),
      body: jsonEncode(payload),
    );
    return _handleResponse(response);
  }

  static Future completeMaintenanceTask({
    required String taskId,
    required String status,
    String? maintenanceNotes,
    bool noPartsConsumed = false,
    List<dynamic> consumedParts = const [],
    List<String> photoUrls = const [],
  }) async {
    final cleanTaskId = Uri.encodeComponent(taskId.replaceFirst('#', ''));
    final response = await http.patch(
      Uri.parse('$baseUrl/maintenance/tasks/$cleanTaskId/complete'),
      headers: _headers(role: 'technician'),
      body: jsonEncode({
        'taskStatus': status,
        'noPartsUsed': noPartsConsumed,
        'maintenanceNotes': maintenanceNotes,
        'consumedParts': noPartsConsumed ? [] : consumedParts,
        'photoUrls': photoUrls,
      }),
    );
    return _handleResponse(response);
  }

  static Future inspectMaintenanceTask({
    required String taskId,
    required String supervisorId,
    required String finalDecision, // 'Approved' أو 'Rejected'
    bool isSiteSafe = true,
    bool isFullyRepaired = true,
    bool noRemainingHazards = true,
    bool photosMatch = true,
    bool partsVerified = true,
    String? rejectionNotes,
  }) async {
    final cleanTaskId = Uri.encodeComponent(taskId.replaceFirst('#', ''));
    final response = await http.post(
      Uri.parse('$baseUrl/maintenance/tasks/$cleanTaskId/inspect'),
      headers: _headers(role: 'supervisor'),
      body: jsonEncode({
        'supervisorId': supervisorId,
        'isSiteSafe': isSiteSafe,
        'isFullyRepaired': isFullyRepaired,
        'noRemainingHazards': noRemainingHazards,
        'photosMatch': photosMatch,
        'partsVerified': partsVerified,
        'finalDecision': finalDecision,
        'rejectionNotes': rejectionNotes,
      }),
    );
    return _handleResponse(response);
  }

  static Future getIncidentReports({
    String? supervisorId,
    String? status,
  }) async {
    final queryParams = <String, String>{};
    if (supervisorId != null && supervisorId.isNotEmpty) {
      queryParams['supervisorId'] = supervisorId;
    }
    if (status != null && status.isNotEmpty) {
      queryParams['status'] = status;
    }

    final uri = Uri.parse('$baseUrl/operations/incidents').replace(
      queryParameters: queryParams.isEmpty ? null : queryParams,
    );
    final response = await http.get(uri, headers: _headers(role: 'supervisor'));
    return _handleResponse(response);
  }

  static Future saveIncidentReport({
    required Map<String, dynamic> payload,
  }) async {
    final response = await http.post(
      Uri.parse('$baseUrl/operations/incidents'),
      headers: _headers(role: 'supervisor'),
      body: jsonEncode(payload),
    );
    return _handleResponse(response);
  }

  static Future approveIncidentReport({
    required String reportId,
    required String supervisorId,
  }) async {
    final cleanId = Uri.encodeComponent(reportId.replaceFirst('#', ''));
    final response = await http.patch(
      Uri.parse('$baseUrl/operations/incidents/$cleanId/approve'),
      headers: _headers(role: 'supervisor'),
      body: jsonEncode({'supervisorId': supervisorId}),
    );
    return _handleResponse(response);
  }

  static Future getNotifications({
    required String receiverId,
    bool unreadOnly = false,
  }) async {
    final uri = Uri.parse('$baseUrl/notifications').replace(
      queryParameters: {
        'receiverId': receiverId,
        'unreadOnly': unreadOnly.toString(),
      },
    );
    final response = await http.get(uri, headers: _headers());
    return _handleResponse(response);
  }

  static dynamic _handleResponse(http.Response response) {
    dynamic body;
    if (response.body.isNotEmpty) {
      try {
        body = jsonDecode(response.body);
      } catch (_) {
        body = response.body;
      }
    }

    if (response.statusCode >= 200 && response.statusCode < 300) {
      return body;
    }

    throw Exception(
      body is Map && body['message'] != null
          ? body['message'].toString()
          : 'Request failed with status ${response.statusCode}',
    );
  }
}