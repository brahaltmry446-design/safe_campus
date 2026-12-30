import '../services/campus_client.dart' show Json;

const periodicFrequencies = ['Weekly', 'Monthly', 'Yearly'];

String periodicDateText(DateTime date) =>
    '${date.year.toString().padLeft(4, '0')}-${date.month.toString().padLeft(2, '0')}-${date.day.toString().padLeft(2, '0')}';

String periodicFrequencyLabel(String frequency, bool ar) => switch (frequency) {
  'Weekly' => ar ? 'أسبوعية' : 'Weekly',
  'Monthly' => ar ? 'شهرية' : 'Monthly',
  'Yearly' => ar ? 'سنوية' : 'Yearly',
  _ => ar ? 'دورية قديمة / غير مدعومة' : 'Legacy / unsupported frequency',
};

String periodicStatusLabel(String status, bool ar) => switch (status) {
  'Scheduled' => ar ? 'مجدولة' : 'Scheduled',
  'Submitted' => ar ? 'بانتظار الاعتماد' : 'Awaiting approval',
  'Returned' => ar ? 'معادة للتفتيش' : 'Returned',
  'Approved' => ar ? 'معتمدة' : 'Approved',
  'Cancelled' => ar ? 'ملغاة' : 'Cancelled',
  _ => status,
};

class PeriodicInspectionItem {
  PeriodicInspectionItem.fromJson(Json json)
    : id = (json['ItemID'] as num).toInt(),
      name = json['CriteriaName'].toString(),
      result = (json['CheckResult'] ?? 'Pending').toString(),
      notes = (json['FindingNotes'] ?? '').toString();
  final int id;
  final String name, result, notes;
}

class PeriodicInspection {
  PeriodicInspection.fromJson(Json json)
    : id = (json['PeriodicID'] as num).toInt(),
      title = (json['InspectionTitle'] ?? '').toString(),
      frequency = (json['FrequencyType'] ?? '').toString(),
      status = (json['Status'] ?? '').toString(),
      due = DateTime.parse(json['ScheduledDate'].toString()).toUtc(),
      submitted = DateTime.tryParse((json['SubmittedDate'] ?? '').toString()),
      approved = DateTime.tryParse((json['ApprovedDate'] ?? '').toString()),
      location = _location(json['location']),
      employeeId = json['EmployeeID']?.toString(),
      teamId = (json['TeamID'] as num?)?.toInt(),
      team = _field(json['team'], 'TeamName'),
      technician = _field(json['technician'], 'FullName'),
      supervisor = _field(json['supervisor'], 'FullName'),
      notes = (json['ExecutionNotes'] ?? '').toString(),
      reviewNotes = (json['ReviewNotes'] ?? '').toString(),
      hasPhoto = json['evidence'] is Map,
      nextDue = json['next'] is Map
          ? DateTime.tryParse((json['next']['ScheduledDate'] ?? '').toString())?.toUtc()
          : null,
      items = (json['checklistItems'] as List? ?? const [])
          .whereType<Map>().map((v) => PeriodicInspectionItem.fromJson(Map<String,dynamic>.from(v))).toList();

  final int id;
  final String title, frequency, status, location, team, technician, supervisor, notes, reviewNotes;
  final String? employeeId;
  final int? teamId;
  final DateTime due;
  final DateTime? submitted, approved, nextDue;
  final bool hasPhoto;
  final List<PeriodicInspectionItem> items;
  int get failures => items.where((item) => item.result == 'Fail').length;
  bool get isSupported => periodicFrequencies.contains(frequency);
  bool get isOpen => status == 'Scheduled' || status == 'Returned';
  bool get isArchived => status == 'Approved' || status == 'Cancelled';
  bool get canExecute => isOpen && isSupported && employeeId != null && items.isNotEmpty;
  bool get canAssign => isOpen && isSupported && items.isNotEmpty;
  bool get overdue => isOpen && periodicDateText(due).compareTo(periodicDateText(DateTime.now())) < 0;

  static String _field(dynamic row, String key) => row is Map ? (row[key] ?? '').toString() : '';
  static String _location(dynamic row) {
    if (row is! Map) return '';
    return ['BuildingName','FloorLevel','RoomOrDetails']
        .map((key) => (row[key] ?? '').toString().trim()).where((v) => v.isNotEmpty).join(' • ');
  }
}
