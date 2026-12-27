import 'campus_client.dart';
import 'session.dart';

// تبقى واجهة الشاشات موحّدة. المسارات والحقول تختلف بين نسختَي الخادم.
class ApiService {
  static String get baseUrl => api.baseUrl;
  static bool get usesCatalog => !api.legacy;
  static Future<Json> checkHealth() => api.checkHealth();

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
      'user': {'id': user.id, 'fullName': user.name, 'name': user.name},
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
    final categoryName = (r['category'] is Map
        ? (r['category'] as Map)['CategoryName']
        : null) ??
        r['CategoryName'] ??
        r['categoryName'];

    return {
      ...r,
      if (categoryName != null) 'CategoryName': categoryName,
      'location': r['location'] ??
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
    double latitude = 0,
    double longitude = 0,
    List<String> imageUrls = const [],
  }) {
    if (api.user?.role != CampusRole.student) {
      throw const ApiException('Student sign-in required');
    }
    if (!api.legacy && (locationId == null || categoryId == null)) {
      throw const ApiException('اختر موقعًا وفئة من بيانات الجامعة.');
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
      final employee =
      owner?.role == CampusRole.technician ? owner!.id : employeeId;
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
    final desired = <String, int>{};
    if (!noPartsConsumed) {
      for (final part in consumedParts) {
        final name = part['partName']?.toString().trim() ?? '';
        final count = int.tryParse(part['quantity'].toString()) ?? 0;
        if (name.isEmpty || count < 1 || count > 100000) {
          throw const ApiException('تحقق من اسم القطعة والكمية');
        }
        desired[name] = (desired[name] ?? 0) + count;
      }
    }
    if (desired.isNotEmpty || noPartsConsumed) {
      final existing = await api.fetchRows('/tasks/$id/parts');
      for (final row in existing) {
        final name = row['PartName'].toString();
        final qty = int.parse(row['Quantity'].toString());
        if (noPartsConsumed ||
            (desired.containsKey(name) && desired[name]! < qty)) {
          throw const ApiException(
            'توجد قطع مسجلة على الخادم. راجع الكميات قبل الحفظ.',
          );
        }
        if (desired.containsKey(name)) desired[name] = desired[name]! - qty;
      }
      for (final item in desired.entries.where((p) => p.value > 0)) {
        _ensureSame(owner);
        await api.request(
          'POST',
          '/tasks/$id/parts',
          body: {'name': item.key, 'quantity': item.value},
        );
      }
    }
    _ensureSame(owner);
    return api.request(
      'PATCH',
      '/tasks/$id',
      body: {
        'status': status,
        if (maintenanceNotes != null) 'notes': maintenanceNotes,
        'noPartsUsed': noPartsConsumed,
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
          final categoryName = r['CategoryName'] ??
              (r['category'] is Map
                  ? (r['category'] as Map)['CategoryName']
                  : null);
          final approvedAt = incident?['ApprovedAt'];
          final techSig = (incident?['TechnicianSignature'] ??
              task?['TechnicianSignature'])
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
      'impactAssessment':
      (payload['impactAssessment'] ?? '').toString().trim(),
      'preventiveRecommendations':
      (payload['preventiveRecommendations'] ?? '').toString().trim(),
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
      return api.request(
        'POST',
        '/operations/incidents',
        body: cleanBody,
      );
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
    final effectiveSupervisorId =
    supervisorId.trim().isNotEmpty ? supervisorId.trim() : api.user!.id;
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
}