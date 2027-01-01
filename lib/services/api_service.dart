import 'dart:convert';
import 'dart:io';

import 'package:http/http.dart' as http;
import 'package:http_parser/http_parser.dart';
import 'package:image_picker/image_picker.dart' show XFile;

import 'campus_client.dart';
import 'session.dart';

// تبقى واجهة الشاشات موحّدة. المسارات والحقول تختلف بين نسختَي الخادم.
class ApiService {
  static String get baseUrl => api.baseUrl;
  static bool get usesCatalog => !api.legacy;
  static Future<Json> checkHealth() => api.checkHealth();

  static Future<String> uploadImage(XFile imageFile) {
    return api.uploadImage(imageFile);
  }

  static Future<Json> login({
    required String identifier,
    required String password,
    required String role,
  }) async {
    final user = await api.login(
      identifier: identifier,
      password: password,
      role: role,
    );
    return {
      'role': user.role.name,
      'user': {
        'id': user.id,
        'fullName': user.name,
        'name': user.name,
        if (user.adminLevel != null) 'adminLevel': user.adminLevel,
      },
    };
  }

  static Future<void> logout() => signOut();

  static String _clean(String id) {
    final raw = id.trim().replaceFirst(RegExp(r'^#'), '');
    if (raw.isEmpty || raw == '.' || raw == '..') {
      throw const ApiException('Invalid ID');
    }
    return Uri.encodeComponent(raw);
  }

  static void _ensureSame(CampusUser? owner) {
    if (owner == null || !identical(owner, api.user)) {
      throw const ApiException('Session changed');
    }
  }

  static Json _report(Json r) {
    final categoryName =
        (r['category'] is Map
            ? (r['category'] as Map)['CategoryName']
            : null) ??
        r['CategoryName'] ??
        r['categoryName'];

    return {
      ...r,
      if (categoryName != null) 'CategoryName': categoryName,
      'location':
          r['location'] ??
          {
            for (final f in ['BuildingName', 'FloorLevel', 'RoomOrDetails'])
              f: r[f],
          },
      'category': r['category'] ?? {'CategoryName': categoryName},
    };
  }

  static Future<List<Json>> getReports({
    String? studentId,
    String? status,
    bool? isEmergency,
  }) async {
    final u = api.user;
    if (api.legacy) {
      final id = u?.role == CampusRole.student ? u!.id : studentId;
      final rows = await api.fetchRows(
        '/reports',
        query: {
          if (id != null && id.isNotEmpty) 'studentId': id,
          if (status != null && status.isNotEmpty) 'status': status,
          if (isEmergency != null) 'isEmergency': isEmergency.toString(),
        },
      );
      return rows
          .where((r) {
            final owner = r['studentId'] ?? r['StudentID'];
            return u?.role != CampusRole.student ||
                owner == null ||
                owner.toString() == u?.id;
          })
          .map(_report)
          .toList();
    }
    final reports = await api.getReports(
      status: status,
      isEmergency: isEmergency,
    );
    return reports.map(_report).toList();
  }

  static Future<List<Json>> getCategories() => api.getCategories();
  static Future<List<Json>> getLocations() => api.getLocations();

  static Future<Object?> createReport({
    String? studentId,
    int? locationId,
    int? categoryId,
    required String buildingName,
    required String floorLevel,
    required String roomOrDetails,
    required String categoryName,
    required String problemDescription,
    String riskLevel = 'Medium',
    bool isEmergency = false,
    required double latitude,
    required double longitude,
    List<String> imageUrls = const [],
  }) {
    if (api.user?.role != CampusRole.student) {
      throw const ApiException('Student sign-in required');
    }
    if (!api.legacy && (locationId == null || categoryId == null)) {
      throw const ApiException('اختر موقعًا وفئة من بيانات الجامعة.');
    }
    if (!api.legacy) {
      return api.createReport(
        locationId: locationId!,
        categoryId: categoryId!,
        description: problemDescription,
        floorLevel: floorLevel,
        roomOrDetails: roomOrDetails,
        riskLevel: riskLevel,
        isEmergency: isEmergency,
        latitude: latitude,
        longitude: longitude,
        photoUrls: imageUrls,
      );
    }
    return api.request(
      'POST',
      '/reports',
      body: {
        'buildingName': buildingName,
        'floorLevel': floorLevel,
        'roomOrDetails': roomOrDetails,
        'categoryName': categoryName,
        'problemDescription': problemDescription,
        'riskLevel': riskLevel,
        'isEmergency': isEmergency,
        'latitude': latitude,
        'longitude': longitude,
        if (imageUrls.isNotEmpty) 'imageUrls': imageUrls,
      },
    );
  }

<<<<<<< Updated upstream
  static Future<void> separateLinkedReport(String primaryId, String childId) async {
    final owner = api.user;
    await api.request(
      'POST',
      '/reports/${_clean(primaryId)}/duplicates/${_clean(childId)}/separate',
      body: <String, dynamic>{},
    );
    _ensureSame(owner);
=======
  static Future<Json> sendSosAlert({
    required String alertType,
    double? latitude,
    double? longitude,
    String? message,
  }) async {
    if (api.user?.role != CampusRole.student) {
      throw const ApiException('Student sign-in required');
    }
    final normalized = alertType.trim().toLowerCase();
    final payload = <String, dynamic>{
      'alertType': normalized,
      if (latitude != null) 'latitude': latitude,
      if (longitude != null) 'longitude': longitude,
      if (message != null && message.trim().isNotEmpty)
        'message': message.trim(),
    };

    final res = await api.request('POST', '/sos', body: payload);
    if (res is Map<String, dynamic>) return res;
    if (res is Map) return Map<String, dynamic>.from(res);
    return {'data': res};
  }

  static Future<List<Json>> getSosAlerts({bool activeOnly = true}) async {
    final res = await api.request(
      'GET',
      '/sos',
      query: {'activeOnly': activeOnly.toString()},
    );
    if (res is List) {
      return res
          .whereType()
          .map((e) => _report(Map<String, dynamic>.from(e)))
          .toList();
    }
    if (res is Map && res['items'] is List) {
      return (res['items'] as List)
          .whereType()
          .map((e) => _report(Map<String, dynamic>.from(e)))
          .toList();
    }
    return const [];
>>>>>>> Stashed changes
  }

  static Future<Object?> updateReportStatus({
    required String reportId,
    required String status,
  }) {
    if (!api.legacy) {
      return api.updateReportStatus(
        reportId: reportId.replaceFirst('#', ''),
        status: status,
      );
    }
    return api.request(
      'PATCH',
      '/reports/${_clean(reportId)}/status',
      body: {'status': status},
    );
  }

  static Future<List<Json>> getMaintenanceTasks({
    String? employeeId,
    String? supervisorId,
    String? status,
  }) async {
    final owner = api.user;
    if (api.legacy) {
      final employee = owner?.role == CampusRole.technician
          ? owner!.id
          : employeeId;
      return api.fetchRows(
        '/maintenance/tasks',
        query: {
          if (employee != null && employee.isNotEmpty) 'employeeId': employee,
          if (supervisorId != null && supervisorId.isNotEmpty)
            'supervisorId': supervisorId,
          if (status != null && status.isNotEmpty) 'status': status,
        },
      );
    }
    final tasks = await api.getMaintenanceTasks();
    _ensureSame(owner);
    final withParts = tasks
        .where((t) => t['NoPartsUsed'] != true && t['TaskStatus'] != 'Assigned')
        .toList();
    for (var i = 0; i < withParts.length; i += 4) {
      _ensureSame(owner);
      await Future.wait(
        withParts.skip(i).take(4).map((task) async {
          final id = _clean(task['TaskID'].toString());
          task['consumedParts'] = await api.fetchRows('/tasks/$id/parts');
        }),
      );
    }
    _ensureSame(owner);
    final details = <String, Json>{};
    if (tasks.isNotEmpty && owner?.role == CampusRole.technician) {
      for (final r in await api.getReports()) {
        details[r['ReportID'].toString()] = _report(r);
      }
    }
    return [
      for (final t in tasks)
        if ((employeeId == null || employeeId == t['EmployeeID']?.toString()) &&
            (supervisorId == null ||
                supervisorId == t['SupervisorID']?.toString()) &&
            (status == null || status == t['TaskStatus']))
          {...t, 'report': details[t['ReportID'].toString()] ?? _report(t)},
    ];
  }

  static Future<List<Json>> getDashboardReports() async {
    if (api.legacy) return getReports();
    final lists = await Future.wait([getReports(), getMaintenanceTasks()]);
    final byReport = <String, List<Json>>{};
    for (final task in lists.last) {
      (byReport[task['ReportID'].toString()] ??= []).add(task);
    }
    return [
      for (final row in lists.first)
        {
          ...row,
          'maintenanceTasks': byReport[row['ReportID'].toString()] ?? <Json>[],
        },
    ];
  }

  static Future<List<Json>> getMaintenanceWorkers() => api.legacy
      ? api.fetchRows('/maintenance/technicians')
      : getMaintenanceTasks();

  static Future<Object?> assignMaintenanceTask({
    required String reportId,
    required String employeeId,
    required String supervisorId,
    required String deadlineIso,
    String? maintenanceNotes,
  }) {
    if (!api.legacy) {
      return api.assignMaintenanceTask(
        reportId: reportId.replaceFirst('#', ''),
        employeeId: employeeId,
        deadlineIso: deadlineIso,
      );
    }
    return api.request(
      'POST',
      '/maintenance/tasks',
      body: {
        'reportId': reportId,
        'employeeId': employeeId,
        'deadline': deadlineIso,
        if (maintenanceNotes != null && maintenanceNotes.trim().isNotEmpty)
          'maintenanceNotes': maintenanceNotes.trim(),
      },
    );
  }

  static Future<Object?> editMaintenanceAssignment({
    required String taskId,
    required String employeeId,
    required String deadlineIso,
    required String assignmentNotes,
  }) {
    if (!api.legacy) {
      throw const ApiException(
        'Assignment editing is not supported by this server',
      );
    }
    return api.request(
      'PATCH',
      '/maintenance/tasks/${_clean(taskId)}/assignment',
      body: {
        'employeeId': employeeId,
        'deadline': deadlineIso,
        'assignmentNotes': assignmentNotes,
      },
    );
  }

  static Future<Object?> acceptMaintenanceTask({
    required String taskId,
    String? employeeId,
    String? maintenanceNotes,
  }) {
    final id = _clean(taskId);
    if (!api.legacy) {
      return api.request(
        'PATCH',
        '/tasks/$id',
        body: {
          'status': 'In Progress',
          if (maintenanceNotes != null) 'notes': maintenanceNotes,
        },
      );
    }
    return api.request(
      'PATCH',
      '/maintenance/tasks/$id/complete',
      body: {
        'taskStatus': 'In Progress',
        if (maintenanceNotes != null) 'maintenanceNotes': maintenanceNotes,
      },
    );
  }

  static Future<Object?> completeMaintenanceTask({
    required String taskId,
    required String status,
    String? maintenanceNotes,
    bool noPartsConsumed = false,
    List<dynamic> consumedParts = const [],
    List<String> photoUrls = const [],
    String? technicianSignature,
  }) async {
    final id = _clean(taskId);
    final cleanSig =
        (technicianSignature != null && technicianSignature.trim().isNotEmpty)
        ? technicianSignature.trim()
        : null;

    if (api.legacy) {
      return api.request(
        'PATCH',
        '/maintenance/tasks/$id/complete',
        body: {
          'taskStatus': status,
          'noPartsUsed': noPartsConsumed,
          if (maintenanceNotes != null) 'maintenanceNotes': maintenanceNotes,
          'consumedParts': noPartsConsumed ? [] : consumedParts,
          'photoUrls': photoUrls,
          if (cleanSig != null) 'technicianSignature': cleanSig,
        },
      );
    }
    final owner = api.user;
    _ensureSame(owner);

    return api.request(
      'PATCH',
      '/maintenance/tasks/$id/complete',
      body: {
        'taskStatus': status,
        'noPartsUsed': noPartsConsumed,
        if (maintenanceNotes != null) 'maintenanceNotes': maintenanceNotes,
        'consumedParts': noPartsConsumed ? [] : consumedParts,
        'photoUrls': photoUrls,
        if (cleanSig != null) 'technicianSignature': cleanSig,
      },
    );
  }

  static Future<Object?> inspectMaintenanceTask({
    required String taskId,
    required String supervisorId,
    required String finalDecision,
    required bool isSiteSafe,
    required bool isFullyRepaired,
    required bool noRemainingHazards,
    required bool photosMatch,
    required bool partsVerified,
    required String evidenceBase64,
    required String evidenceMime,
    String? inspectionNotes,
    String? rejectionNotes,
    String? reassignEmployeeId,
    String? reassignmentDeadline,
    String? supervisorSignature,
  }) {
    if (!api.legacy) {
      throw const ApiException(
        'Evidence inspection is not supported by this server',
      );
    }
    return api.request(
      'POST',
      '/maintenance/tasks/${_clean(taskId)}/inspect',
      body: {
        'isSiteSafe': isSiteSafe,
        'isFullyRepaired': isFullyRepaired,
        'noRemainingHazards': noRemainingHazards,
        'photosMatch': photosMatch,
        'partsVerified': partsVerified,
        'finalDecision': finalDecision,
        'evidence': {'mimeType': evidenceMime, 'base64': evidenceBase64},
        if (supervisorSignature != null)
          'supervisorSignature': supervisorSignature,
        if (inspectionNotes != null) 'inspectionNotes': inspectionNotes,
        if (rejectionNotes != null) 'rejectionNotes': rejectionNotes,
        if (reassignEmployeeId != null)
          'reassignEmployeeId': reassignEmployeeId,
        if (reassignmentDeadline != null)
          'reassignmentDeadline': reassignmentDeadline,
      },
    );
  }

  static Future<Json> getInspectionPhoto({
    required String taskId,
    required int inspectionId,
  }) async {
    final data = await api.request(
      'GET',
      '/maintenance/tasks/${_clean(taskId)}/inspections/$inspectionId/photo',
    );
    if (data is! Json) {
      throw const ApiException('Invalid inspection photo response');
    }
    return data;
  }

  static Future<List<Json>> getIncidentReports({
    String? supervisorId,
    String? status,
  }) async {
    if (api.legacy) {
      return api.fetchRows(
        '/operations/incidents',
        query: {
          if (supervisorId != null) 'supervisorId': supervisorId,
          if (status != null) 'status': status,
        },
      );
    }
    final owner = api.user;
    final reports = await getReports();
    final result = <Json>[];
    for (var i = 0; i < reports.length; i += 4) {
      _ensureSame(owner);
      final batch = await Future.wait(
        reports.skip(i).take(4).map((r) async {
          final detail = await api.getReport(r['ReportID'].toString());
          final list = detail['incidentReports'] as List;
          final task = (detail['tasks'] as List).firstOrNull;
          final incident = list.firstOrNull;
          final categoryName =
              r['CategoryName'] ??
              (r['category'] is Map
                  ? (r['category'] as Map)['CategoryName']
                  : null);
          final approvedAt = incident?['ApprovedAt'];
          final techSig =
              (incident?['TechnicianSignature'] ?? task?['TechnicianSignature'])
                  ?.toString();
          final supSig = incident?['SupervisorSignature']?.toString();
          return <String, dynamic>{
            ...r,
            if (categoryName != null) 'CategoryName': categoryName,
            'status': incident?['ReportStatus'] ?? 'Draft',
            'rootCause': incident?['RootCause'],
            'summaryActions': incident?['ActionsTaken'],
            'impactAssessment': incident?['ImpactAssessment'],
            'preventiveRecommendations': incident?['PreventiveRecommendations'],
            'reportDate': r['SubmissionDate'],
            'closingDate': approvedAt ?? task?['CompletionDate'] ?? '—',
            'ApprovedAt': approvedAt,
            'maintenanceNotes': task?['MaintenanceNotes'] ?? '',
            'assignedWorker': task?['EmployeeID'],
            if (techSig != null && techSig.trim().isNotEmpty)
              'TechnicianSignature': techSig,
            if (supSig != null && supSig.trim().isNotEmpty)
              'SupervisorSignature': supSig,
            'consumedParts': [
              for (final p in (task?['parts'] ?? []))
                "${p['PartName']} (${p['Quantity']})",
            ],
          };
        }),
      );
      result.addAll(
        batch.where((r) => status == null || r['status'] == status),
      );
    }
    return result;
  }

  static Future<Object?> saveIncidentReport({required Json payload}) async {
    final techSig = payload['technicianSignature']?.toString().trim();
    final supSig = payload['supervisorSignature']?.toString().trim();
    final cleanBody = <String, dynamic>{
      'reportId': payload['reportId'].toString(),
      'rootCause': (payload['rootCause'] ?? '').toString().trim(),
      'actionsTaken':
          (payload['actionsTaken'] ?? payload['summaryActions'] ?? '')
              .toString()
              .trim(),
      'impactAssessment': (payload['impactAssessment'] ?? '').toString().trim(),
      'preventiveRecommendations': (payload['preventiveRecommendations'] ?? '')
          .toString()
          .trim(),
      if (api.legacy && payload['reportStatus'] != null)
        'reportStatus': payload['reportStatus'],
      if (api.legacy && techSig != null && techSig.isNotEmpty)
        'technicianSignature': techSig,
      if (api.legacy &&
          payload['reportStatus'] == 'Approved' &&
          supSig != null &&
          supSig.isNotEmpty)
        'supervisorSignature': supSig,
    };

    if (api.legacy) {
      return api.request('POST', '/operations/incidents', body: cleanBody);
    }

    final owner = api.user;
    final reportId = cleanBody['reportId'].toString();
    final data = await api.getReport(reportId);
    final row = (data['incidentReports'] as List).firstOrNull;
    if (row?['ReportStatus'] == 'Approved') {
      throw const ApiException('التقرير معتمد مسبقاً');
    }
    _ensureSame(owner);
    return api.request(
      row == null ? 'POST' : 'PATCH',
      row == null ? '/incidents' : '/incidents/${row["IncidentReportID"]}',
      body: cleanBody,
    );
  }

  static Future<Object?> approveIncidentReport({
    required String reportId,
    required String supervisorId,
  }) async {
    final effectiveSupervisorId = supervisorId.trim().isNotEmpty
        ? supervisorId.trim()
        : api.user!.id;
    if (api.legacy) {
      return api.request(
        'PATCH',
        '/operations/incidents/${_clean(reportId)}/approve',
        body: {'supervisorId': effectiveSupervisorId},
      );
    }
    final owner = api.user;
    final data = await api.getReport(reportId);
    final row = (data['incidentReports'] as List).firstOrNull;
    if (row == null) throw const ApiException('احفظ تقرير الحادث قبل الاعتماد');
    _ensureSame(owner);
    return api.request(
      'PATCH',
      '/incidents/${row["IncidentReportID"]}',
      body: {'status': 'Approved'},
    );
  }

  static Future<List<Json>> getNotifications({
    required String receiverId,
    bool unreadOnly = false,
  }) {
    if (api.legacy) {
      return api.fetchRows(
        '/notifications',
        query: {
          'receiverId': api.user!.id,
          'unreadOnly': unreadOnly.toString(),
        },
      );
    }
    return api.getNotifications(unreadOnly: unreadOnly);
  }
<<<<<<< Updated upstream

  // ==========================================
  // SOS Emergency Alerts
  // ==========================================

  static Uri _sosVoiceUri() {
    final normalizedBase = baseUrl.endsWith('/')
        ? baseUrl.substring(0, baseUrl.length - 1)
        : baseUrl;
    if (normalizedBase.endsWith('/api')) {
      return Uri.parse('$normalizedBase/sos/voice');
    }
    return Uri.parse('$normalizedBase/api/sos/voice');
  }

  static Uri _sosVoiceConfirmUri(String reportId) {
    final normalizedBase = baseUrl.endsWith('/')
        ? baseUrl.substring(0, baseUrl.length - 1)
        : baseUrl;
    final cleanId = _clean(reportId);
    if (normalizedBase.endsWith('/api')) {
      return Uri.parse('$normalizedBase/sos/voice/$cleanId/confirm');
    }
    return Uri.parse('$normalizedBase/api/sos/voice/$cleanId/confirm');
  }

  static Uri _sosVoiceDraftUri(String reportId) {
    final normalizedBase = baseUrl.endsWith('/')
        ? baseUrl.substring(0, baseUrl.length - 1)
        : baseUrl;
    final cleanId = _clean(reportId);
    if (normalizedBase.endsWith('/api')) {
      return Uri.parse('$normalizedBase/sos/voice/$cleanId/draft');
    }
    return Uri.parse('$normalizedBase/api/sos/voice/$cleanId/draft');
  }

  static MediaType? _audioMediaType(String fileName, String mimeType) {
    final lowerMime = mimeType.toLowerCase();
    if (lowerMime.contains('/')) {
      final parts = lowerMime.split('/');
      return MediaType(parts[0], parts[1]);
    }
    final lowerName = fileName.toLowerCase();
    if (lowerName.endsWith('.wav')) return MediaType('audio', 'wav');
    if (lowerName.endsWith('.ogg')) return MediaType('audio', 'ogg');
    if (lowerName.endsWith('.webm')) return MediaType('audio', 'webm');
    if (lowerName.endsWith('.m4a') || lowerName.endsWith('.mp4')) {
      return MediaType('audio', 'mp4');
    }
    return MediaType('audio', 'mpeg');
  }

  static Future<Json> sendVoiceSos({
    required File audioFile,
    double? latitude,
    double? longitude,
    String? fallbackCategory,
    int? durationSec,
    bool? userConfirmed,
    String mimeType = 'audio/mp4',
    String? bearerToken,
  }) async {
    final bytes = await audioFile.readAsBytes();
    final fileName = audioFile.path.split(Platform.pathSeparator).last;
    return sendVoiceSosBytes(
      bytes: bytes,
      fileName: fileName.isEmpty ? 'sos_audio.m4a' : fileName,
      latitude: latitude,
      longitude: longitude,
      fallbackCategory: fallbackCategory,
      durationSec: durationSec,
      userConfirmed: userConfirmed,
      mimeType: mimeType,
      bearerToken: bearerToken,
    );
  }

  static Future<Json> sendVoiceSosBytes({
    required List<int> bytes,
    required String fileName,
    double? latitude,
    double? longitude,
    String? fallbackCategory,
    int? durationSec,
    bool? userConfirmed,
    String mimeType = 'audio/mp4',
    String? bearerToken,
  }) async {
    final request = http.MultipartRequest('POST', _sosVoiceUri());

    if (bearerToken != null && bearerToken.trim().isNotEmpty) {
      request.headers['Authorization'] = 'Bearer ${bearerToken.trim()}';
    }

    if (latitude != null) request.fields['latitude'] = latitude.toString();
    if (longitude != null) request.fields['longitude'] = longitude.toString();
    if (fallbackCategory != null && fallbackCategory.trim().isNotEmpty) {
      request.fields['fallbackCategory'] = fallbackCategory.trim();
    }
    if (durationSec != null) {
      request.fields['durationSec'] = durationSec.toString();
    }
    if (userConfirmed != null) {
      request.fields['userConfirmed'] = userConfirmed.toString();
    }

    request.files.add(
      http.MultipartFile.fromBytes(
        'audio',
        bytes,
        filename: fileName,
        contentType: _audioMediaType(fileName, mimeType),
      ),
    );

    final streamed = await request.send();
    final responseBody = await streamed.stream.bytesToString();

    if (streamed.statusCode < 200 || streamed.statusCode >= 300) {
      throw ApiException(
        'Voice SOS failed (${streamed.statusCode}): $responseBody',
      );
    }

    if (responseBody.trim().isEmpty) return <String, dynamic>{};
    final decoded = jsonDecode(responseBody);
    if (decoded is Map<String, dynamic>) return decoded;
    if (decoded is Map) return Map<String, dynamic>.from(decoded);
    return <String, dynamic>{'data': decoded};
  }

  static Future<Json> confirmVoiceSos({
    required String reportId,
    required String category,
    required String severity,
    required String location,
    required String summary,
    int? audioDurationSec,
    String? bearerToken,
  }) async {
    final headers = <String, String>{
      'Content-Type': 'application/json',
      if (bearerToken != null && bearerToken.trim().isNotEmpty)
        'Authorization': 'Bearer ${bearerToken.trim()}',
    };

    final res = await http.post(
      _sosVoiceConfirmUri(reportId),
      headers: headers,
      body: jsonEncode({
        'userConfirmed': true,
        'category': category.trim(),
        'severity': severity.trim(),
        'location': location.trim(),
        'summary': summary.trim(),
        if (audioDurationSec != null) 'audioDurationSec': audioDurationSec,
      }),
    );

    if (res.statusCode < 200 || res.statusCode >= 300) {
      throw ApiException(
        'Confirm Voice SOS failed (${res.statusCode}): ${res.body}',
      );
    }

    if (res.body.trim().isEmpty) return <String, dynamic>{};
    final decoded = jsonDecode(res.body);
    if (decoded is Map<String, dynamic>) return decoded;
    if (decoded is Map) return Map<String, dynamic>.from(decoded);
    return <String, dynamic>{'data': decoded};
  }

  static Future<void> deleteVoiceSosDraft({
    required String reportId,
    String? bearerToken,
  }) async {
    final headers = <String, String>{
      if (bearerToken != null && bearerToken.trim().isNotEmpty)
        'Authorization': 'Bearer ${bearerToken.trim()}',
    };

    final res = await http.delete(
      _sosVoiceDraftUri(reportId),
      headers: headers,
    );

    if (res.statusCode < 200 || res.statusCode >= 300) {
      throw ApiException(
        'Delete Voice SOS draft failed (${res.statusCode}): ${res.body}',
      );
    }
  }

  static Future<Object?> sendSosAlert(
    String alertType, {
    double? latitude,
    double? longitude,
  }) {
    return api.request(
      'POST',
      '/sos',
      body: {
        'alertType': alertType,
        if (latitude != null) 'latitude': latitude,
        if (longitude != null) 'longitude': longitude,
      },
    );
  }

  static Future<List<Json>> getActiveSosAlerts() async {
    final res = await api.request('GET', '/sos');
    if (res is Map && res['alerts'] is List) {
      return (res['alerts'] as List)
          .whereType()
          .map((e) => Map<String, dynamic>.from(e))
          .toList();
    }
    if (res is List) {
      return res.whereType().map((e) => Map<String, dynamic>.from(e)).toList();
    }
    return const [];
  }

  static Future<Object?> acknowledgeSosAlert(String id) {
    return api.request('PATCH', '/sos/${_clean(id)}/acknowledge');
  }
}
<<<<<<< HEAD
=======
=======
}
>>>>>>> Stashed changes
>>>>>>> main
