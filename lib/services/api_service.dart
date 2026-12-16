import 'dart:convert';
import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;

class ApiService {
  // استبدلي <YOUR_PC_IP> بعنوان IPv4 الخاص بلابتوبكِ عند الاختبار على iPhone حقيقي عبر Wi-Fi
  static const String lanIp = 'http://<YOUR_PC_IP>:5000/api';

  static String get baseUrl {
    if (kIsWeb) {
      return 'http://localhost:5000/api';
    }
    if (Platform.isAndroid) {
      return 'http://10.0.2.2:5000/api';
    }
    if (Platform.isIOS) {
      return lanIp;
    }
    return 'http://localhost:5000/api';
  }

  static Future checkHealth() async {
    final response = await http.get(Uri.parse('$baseUrl/health'));
    return _handleResponse(response);
  }

  static Future login({
    required String identifier,
    required String password,
    String? role,
  }) async {
    final response = await http.post(
      Uri.parse('$baseUrl/auth/login'),
      headers: {'Content-Type': 'application/json'},
      body: jsonEncode({
        'identifier': identifier,
        'password': password,
        'role': role,
      }),
    );
    return _handleResponse(response);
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
    final response = await http.get(uri);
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
      headers: {'Content-Type': 'application/json'},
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
    final response = await http.patch(
      Uri.parse('$baseUrl/reports/$reportId/status'),
      headers: {'Content-Type': 'application/json'},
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
    if (employeeId != null) queryParams['employeeId'] = employeeId;
    if (supervisorId != null) queryParams['supervisorId'] = supervisorId;
    if (status != null) queryParams['status'] = status;

    final uri = Uri.parse('$baseUrl/maintenance/tasks').replace(
      queryParameters: queryParams.isEmpty ? null : queryParams,
    );
    final response = await http.get(uri);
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
      headers: {
        'Content-Type': 'application/json',
        'x-user-role': 'supervisor',
      },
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
    final response = await http.get(uri);
    return _handleResponse(response);
  }

  static dynamic _handleResponse(http.Response response) {
    final body = response.body.isNotEmpty ? jsonDecode(response.body) : null;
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