import 'dart:convert';
import 'dart:typed_data';

import 'campus_client.dart' show Json, ApiException;
import 'session.dart';
import '../models/periodic_inspection.dart';

/// Uses the same authenticated client and server origin as reports.
class PeriodicInspectionApi {
  const PeriodicInspectionApi();
  static const _root = '/periodic-inspections';

  Future<List<PeriodicInspection>> list() async {
    final rows = await api.fetchRows(_root);
    return rows.map(PeriodicInspection.fromJson).toList();
  }

  Future<Json> options() async {
    final data = await api.request('GET', '$_root/options');
    if (data is! Json) throw const ApiException('Invalid inspection options');
    return data;
  }

  Future<void> create(Json data) async {
    await api.request('POST', _root, body: data);
  }

  Future<void> assign(int id, int teamId, String employeeId) async {
    await api.request('PATCH', '$_root/$id/assignment',
      body: {'teamId': teamId, 'employeeId': employeeId});
  }

  Future<void> submit(int id, Json data) async {
    await api.request('PATCH', '$_root/$id/submit', body: data);
  }

  Future<void> review(int id, String decision, String notes) async {
    await api.request('PATCH', '$_root/$id/review',
      body: {'decision': decision, 'notes': notes});
  }

  Future<void> cancel(int id, String notes) async {
    await api.request('PATCH', '$_root/$id/cancel', body: {'notes': notes});
  }

  Future<Uint8List> photo(int id) async {
    final data = await api.request('GET', '$_root/$id/photo');
    if (data is! Json || data['base64'] is! String) {
      throw const ApiException('Invalid inspection evidence');
    }
    return base64Decode(data['base64'] as String);
  }
}
