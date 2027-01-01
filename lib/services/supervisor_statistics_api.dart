import 'campus_client.dart' show ApiException, Json;
import 'session.dart';

abstract interface class SupervisorStatisticsGateway {
  Future<Json> load(int days);
}

class SupervisorStatisticsApi implements SupervisorStatisticsGateway {
  const SupervisorStatisticsApi();
  @override
  Future<Json> load(int days) async {
    final result = await api.request('GET', '/supervisor-statistics',
      query: {'days': '$days'});
    if (result is! Json ||
        result['period'] is! Json || result['reports'] is! Json ||
        result['quality'] is! Json || result['periodic'] is! Json ||
        result['technicians'] is! List) {
      throw const ApiException('Invalid statistics response', 200);
    }
    return result;
  }
}
