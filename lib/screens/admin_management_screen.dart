import 'package:flutter/material.dart';

import '../services/session.dart';

class AdminManagementScreen extends StatefulWidget {
  const AdminManagementScreen({super.key, required this.isArabic});

  final bool isArabic;

  @override
  State<AdminManagementScreen> createState() => _AdminManagementScreenState();
}

class _AdminManagementScreenState extends State<AdminManagementScreen>
    with SingleTickerProviderStateMixin {
  late final TabController _tabs;
  bool _loading = true;
  String? _error;
  String _search = '';

  List<Map<String, dynamic>> _supervisors = [];
  List<Map<String, dynamic>> _technicians = [];
  List<Map<String, dynamic>> _locations = [];
  List<Map<String, dynamic>> _teams = [];

  bool get _isSuperAdmin => activeUser?.adminLevel == 'super_admin';

  String t(String ar, String en) => widget.isArabic ? ar : en;

  @override
  void initState() {
    super.initState();
    _tabs = TabController(length: 4, vsync: this);
    _tabs.addListener(() {
      if (!mounted) return;

      if (!_tabs.indexIsChanging && _search.isNotEmpty) {
        setState(() {
          _search = '';
        });
      }
    });
    _loadAll();
  }

  @override
  void dispose() {
    _tabs.dispose();
    super.dispose();
  }

  Future<void> _loadAll({bool showLoading = true}) async {
    if (!canAccessAdminDashboard) {
      setState(() {
        _loading = false;
        _error = t('ليس لديك صلاحية الوصول.', 'Access denied.');
      });
      return;
    }

    if (showLoading) {
      setState(() {
        _loading = true;
        _error = null;
      });
    } else {
      setState(() {
        _error = null;
      });
    }

    try {
      final results = await Future.wait([
        api.request('GET', '/admin/supervisors'),
        api.request('GET', '/admin/technicians'),
        api.request('GET', '/admin/locations'),
        api.request('GET', '/admin/maintenance-teams'),
      ]);

      List<Map<String, dynamic>> readList(Object? response, String key) {
        if (response is! Map || response[key] is! List) {
          throw Exception('Invalid $key response');
        }
        return (response[key] as List)
            .whereType<Map>()
            .map((item) => Map<String, dynamic>.from(item))
            .toList();
      }

      if (!mounted) return;
      setState(() {
        _supervisors = readList(results[0], 'supervisors');
        _technicians = readList(results[1], 'technicians');
        _locations = readList(results[2], 'locations');
        _teams = readList(results[3], 'teams');
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e.toString();
        _loading = false;
      });
    }
  }

  void _message(String message) {
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(message)));
  }

  Future<void> _disposeDialogControllers(
    List<TextEditingController> controllers,
  ) async {
    // ننتظر انتهاء حركة إغلاق نافذة الحوار.
    await Future<void>.delayed(const Duration(milliseconds: 350));

    for (final controller in controllers) {
      controller.dispose();
    }
  }

  List<Map<String, dynamic>> _filter(
    List<Map<String, dynamic>> source,
    List<String> fields,
  ) {
    final query = _search.trim().toLowerCase();
    if (query.isEmpty) return source;
    return source.where((item) {
      return fields.any(
        (field) => '${item[field] ?? ''}'.toLowerCase().contains(query),
      );
    }).toList();
  }

  Future<String?> _textDialog({
    required String title,
    required String label,
    String initial = '',
    String saveLabel = 'Save',
    bool obscure = false,
    int minLength = 1,
  }) async {
    final controller = TextEditingController(text: initial);
    final key = GlobalKey<FormState>();
    final result = await showDialog<String>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(title),
        content: Form(
          key: key,
          child: TextFormField(
            controller: controller,
            obscureText: obscure,
            autofocus: true,
            decoration: InputDecoration(labelText: label),
            validator: (value) {
              final text = value ?? '';
              if (text.trim().length < minLength) {
                return t(
                  minLength == 8
                      ? 'يجب أن تكون 8 أحرف على الأقل'
                      : 'هذا الحقل مطلوب',
                  minLength == 8
                      ? 'Must be at least 8 characters'
                      : 'This field is required',
                );
              }
              if (text.length > 72) {
                return t('كلمة المرور طويلة جدًا', 'Value is too long');
              }
              return null;
            },
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: Text(t('إلغاء', 'Cancel')),
          ),
          ElevatedButton(
            onPressed: () {
              if (key.currentState!.validate()) {
                Navigator.pop(dialogContext, controller.text.trim());
              }
            },
            child: Text(t('حفظ', saveLabel)),
          ),
        ],
      ),
    );
    await _disposeDialogControllers([controller]);
    return result;
  }

  Future<void> _changePassword(String id, String endpoint) async {
    final password = await _textDialog(
      title: t('تغيير كلمة المرور', 'Change password'),
      label: t('كلمة المرور الجديدة', 'New password'),
      obscure: true,
      minLength: 8,
    );
    if (password == null) return;

    try {
      await api.request(
        'PATCH',
        '$endpoint/$id/password',
        body: {'password': password},
      );
      if (mounted)
        _message(t('تم تغيير كلمة المرور بنجاح', 'Password updated'));
    } catch (e) {
      if (mounted) _message(e.toString());
    }
  }

  Future<void> _addSupervisor() async {
    final id = await _textDialog(
      title: t('إضافة مشرف', 'Add supervisor'),
      label: t('رقم المشرف', 'Supervisor ID'),
    );
    if (id == null) return;

    final name = await _textDialog(
      title: t('إضافة مشرف', 'Add supervisor'),
      label: t('الاسم الكامل', 'Full name'),
    );
    if (name == null) return;

    final username = await _textDialog(
      title: t('إضافة مشرف', 'Add supervisor'),
      label: t('اسم المستخدم', 'Username'),
    );
    if (username == null) return;

    final password = await _textDialog(
      title: t('إضافة مشرف', 'Add supervisor'),
      label: t('كلمة المرور', 'Password'),
      obscure: true,
      minLength: 8,
    );
    if (password == null) return;

    try {
      await api.request(
        'POST',
        '/admin/supervisors',
        body: {
          'SupervisorID': id,
          'FullName': name,
          'Username': username,
          'Password': password,
        },
      );

      await _loadAll(showLoading: false);

      if (mounted) {
        _message(t('تمت إضافة المشرف بنجاح', 'Supervisor added successfully'));
      }
    } catch (e) {
      if (mounted) _message(e.toString());
    }
  }

  Future<void> _deleteSupervisor(Map<String, dynamic> item) async {
    final id = '${item['SupervisorID']}';

    if (id == '1015') {
      _message(
        t('لا يمكن حذف حساب السوبر أدمن.', 'Super Admin cannot be deleted.'),
      );
      return;
    }

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(t('حذف المشرف؟', 'Delete supervisor?')),
        content: Text(
          t(
            'هل أنت متأكد من حذف المشرف ${item['FullName']}؟',
            'Are you sure you want to delete ${item['FullName']}?',
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: Text(t('إلغاء', 'Cancel')),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: Colors.red,
              foregroundColor: Colors.white,
            ),
            onPressed: () => Navigator.pop(dialogContext, true),
            child: Text(t('حذف', 'Delete')),
          ),
        ],
      ),
    );

    if (confirmed != true) return;

    try {
      await api.request('DELETE', '/admin/supervisors/$id');
      await _loadAll(showLoading: false);

      if (mounted) {
        _message(t('تم حذف المشرف بنجاح', 'Supervisor deleted successfully'));
      }
    } catch (e) {
      if (mounted) _message(e.toString());
    }
  }

  Future<void> _editSupervisor(Map<String, dynamic> item) async {
    final id = '${item['SupervisorID']}';
    if (id == '1015') {
      _message(
        t('حساب السوبر أدمن محمي.', 'The Super Admin account is protected.'),
      );
      return;
    }

    final name = await _textDialog(
      title: t('تعديل اسم المشرف', 'Edit supervisor name'),
      label: t('الاسم الكامل', 'Full name'),
      initial: '${item['FullName'] ?? ''}',
    );
    if (name == null) return;

    final username = await _textDialog(
      title: t('تعديل اسم المستخدم', 'Edit username'),
      label: t('اسم المستخدم', 'Username'),
      initial: '${item['Username'] ?? ''}',
    );
    if (username == null) return;

    try {
      await api.request(
        'PUT',
        '/admin/supervisors/$id',
        body: {'FullName': name, 'Username': username},
      );
      await _loadAll(showLoading: false);
      if (mounted) _message(t('تم تحديث بيانات المشرف', 'Supervisor updated'));
    } catch (e) {
      if (mounted) _message(e.toString());
    }
  }

  Future<void> _setAdminLevel(Map<String, dynamic> item) async {
    if (!_isSuperAdmin) return;
    final id = '${item['SupervisorID']}';
    if (id == '1015') return;

    final current = '${item['AdminLevel'] ?? 'supervisor'}';
    final selected = await showDialog<String>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(t('صلاحيات المشرف', 'Supervisor privileges')),
        content: DropdownButtonFormField<String>(
          value: current == 'admin' ? 'admin' : 'supervisor',
          items: [
            DropdownMenuItem(
              value: 'supervisor',
              child: Text(t('مشرف عادي', 'Supervisor')),
            ),
            DropdownMenuItem(value: 'admin', child: Text('Admin')),
          ],
          onChanged: (value) => Navigator.pop(dialogContext, value),
          decoration: InputDecoration(
            labelText: t('مستوى الصلاحية', 'Access level'),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: Text(t('إلغاء', 'Cancel')),
          ),
        ],
      ),
    );
    if (selected == null) return;

    try {
      await api.request(
        'PATCH',
        '/admin/supervisors/$id/admin-level',
        body: {'adminLevel': selected},
      );
      await _loadAll(showLoading: false);
      if (mounted) _message(t('تم تحديث الصلاحية', 'Privileges updated'));
    } catch (e) {
      if (mounted) _message(e.toString());
    }
  }

  Future<int?> _selectTeam() async {
    if (_teams.isEmpty) {
      _message(
        t('يجب إضافة فريق صيانة أولاً.', 'Add a maintenance team first.'),
      );
      return null;
    }

    return showDialog<int>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(t('اختيار فريق الصيانة', 'Select maintenance team')),
        content: DropdownButtonFormField<int>(
          value: null,
          decoration: InputDecoration(
            labelText: t('فريق الصيانة', 'Maintenance team'),
          ),
          items: _teams.map((team) {
            final teamId = int.parse('${team['TeamID']}');
            return DropdownMenuItem<int>(
              value: teamId,
              child: Text('${team['TeamName']}'),
            );
          }).toList(),
          onChanged: (value) {
            if (value != null) {
              Navigator.pop(dialogContext, value);
            }
          },
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: Text(t('إلغاء', 'Cancel')),
          ),
        ],
      ),
    );
  }

  Future<void> _addTechnician() async {
    final id = await _textDialog(
      title: t('إضافة فني', 'Add technician'),
      label: t('الرقم الوظيفي', 'Employee ID'),
    );
    if (id == null) return;

    final name = await _textDialog(
      title: t('إضافة فني', 'Add technician'),
      label: t('الاسم الكامل', 'Full name'),
    );
    if (name == null) return;

    final password = await _textDialog(
      title: t('إضافة فني', 'Add technician'),
      label: t('كلمة المرور', 'Password'),
      obscure: true,
      minLength: 8,
    );
    if (password == null) return;

    final teamId = await _selectTeam();
    if (teamId == null) return;

    try {
      await api.request(
        'POST',
        '/admin/technicians',
        body: {
          'EmployeeID': id,
          'FullName': name,
          'Password': password,
          'TeamID': teamId,
        },
      );

      await _loadAll(showLoading: false);

      if (mounted) {
        _message(t('تمت إضافة الفني بنجاح', 'Technician added successfully'));
      }
    } catch (e) {
      if (mounted) _message(e.toString());
    }
  }

  Future<void> _deleteTechnician(Map<String, dynamic> item) async {
    final id = '${item['EmployeeID']}';

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(t('حذف الفني؟', 'Delete technician?')),
        content: Text(
          t(
            'هل أنت متأكد من حذف الفني ${item['FullName']}؟',
            'Are you sure you want to delete ${item['FullName']}?',
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: Text(t('إلغاء', 'Cancel')),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: Colors.red,
              foregroundColor: Colors.white,
            ),
            onPressed: () => Navigator.pop(dialogContext, true),
            child: Text(t('حذف', 'Delete')),
          ),
        ],
      ),
    );

    if (confirmed != true) return;

    try {
      await api.request('DELETE', '/admin/technicians/$id');
      await _loadAll(showLoading: false);

      if (mounted) {
        _message(t('تم حذف الفني بنجاح', 'Technician deleted successfully'));
      }
    } catch (e) {
      if (mounted) _message(e.toString());
    }
  }

  Future<void> _editTechnician(Map<String, dynamic> item) async {
    final id = '${item['EmployeeID']}';
    final nameController = TextEditingController(
      text: '${item['FullName'] ?? ''}',
    );
    int? selectedTeam = int.tryParse('${item['TeamID'] ?? ''}');
    final key = GlobalKey<FormState>();

    final result = await showDialog<Map<String, dynamic>>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (context, dialogSetState) => AlertDialog(
          title: Text(t('تعديل بيانات الفني', 'Edit technician')),
          content: Form(
            key: key,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextFormField(
                  controller: nameController,
                  decoration: InputDecoration(
                    labelText: t('الاسم الكامل', 'Full name'),
                  ),
                  validator: (value) => value == null || value.trim().isEmpty
                      ? t('أدخل الاسم', 'Enter a name')
                      : null,
                ),
                const SizedBox(height: 12),
                DropdownButtonFormField<int>(
                  value:
                      _teams.any(
                        (team) =>
                            int.tryParse('${team['TeamID']}') == selectedTeam,
                      )
                      ? selectedTeam
                      : null,
                  decoration: InputDecoration(
                    labelText: t('فريق الصيانة', 'Maintenance team'),
                  ),
                  items: _teams.map((team) {
                    final teamId = int.parse('${team['TeamID']}');
                    return DropdownMenuItem<int>(
                      value: teamId,
                      child: Text('${team['TeamName'] ?? teamId}'),
                    );
                  }).toList(),
                  onChanged: (value) =>
                      dialogSetState(() => selectedTeam = value),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext),
              child: Text(t('إلغاء', 'Cancel')),
            ),
            ElevatedButton(
              onPressed: () {
                if (key.currentState!.validate()) {
                  Navigator.pop(dialogContext, {
                    'FullName': nameController.text.trim(),
                    if (selectedTeam != null) 'TeamID': selectedTeam,
                  });
                }
              },
              child: Text(t('حفظ', 'Save')),
            ),
          ],
        ),
      ),
    );
    await _disposeDialogControllers([nameController]);
    if (result == null) return;

    try {
      await api.request('PUT', '/admin/technicians/$id', body: result);

      if (!mounted) return;

      setState(() {
        final index = _technicians.indexWhere(
          (technician) => '${technician['EmployeeID']}' == id,
        );

        if (index != -1) {
          _technicians[index] = {..._technicians[index], ...result};
        }
      });

      _message(t('تم تحديث بيانات الفني', 'Technician updated'));

      // تحديث البيانات من الخادم بعد انتهاء إطار الواجهة الحالي.
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) {
          _loadAll(showLoading: false);
        }
      });
    } catch (e) {
      if (mounted) _message(e.toString());
    }
  }

  Future<void> _editLocation(Map<String, dynamic> item) async {
    final id = '${item['LocationID']}';
    final building = TextEditingController(
      text: '${item['BuildingName'] ?? ''}',
    );
    final key = GlobalKey<FormState>();

    final result = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(t('تعديل اسم المكان', 'Edit location name')),
        content: Form(
          key: key,
          child: TextFormField(
            controller: building,
            autofocus: true,
            decoration: InputDecoration(
              labelText: t('اسم المبنى أو المكان', 'Building or location name'),
            ),
            validator: (value) => value == null || value.trim().isEmpty
                ? t('هذا الحقل مطلوب', 'This field is required')
                : null,
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: Text(t('إلغاء', 'Cancel')),
          ),
          ElevatedButton(
            onPressed: () {
              if (key.currentState!.validate()) {
                Navigator.pop(dialogContext, true);
              }
            },
            child: Text(t('حفظ', 'Save')),
          ),
        ],
      ),
    );

    if (result == true) {
      try {
        await api.request(
          'PUT',
          '/admin/locations/$id',
          body: {'BuildingName': building.text.trim()},
        );

        await _loadAll(showLoading: false);

        if (mounted) {
          _message(t('تم تحديث اسم المكان', 'Location name updated'));
        }
      } catch (e) {
        if (mounted) _message(e.toString());
      }
    }

    await _disposeDialogControllers([building]);
  }

  Future<void> _addLocation() async {
    final building = TextEditingController();
    final key = GlobalKey<FormState>();

    final result = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(t('إضافة مكان جديد', 'Add new location')),
        content: Form(
          key: key,
          child: TextFormField(
            controller: building,
            autofocus: true,
            decoration: InputDecoration(
              labelText: t('اسم المبنى أو المكان', 'Building or location name'),
            ),
            validator: (value) => value == null || value.trim().isEmpty
                ? t('هذا الحقل مطلوب', 'This field is required')
                : null,
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: Text(t('إلغاء', 'Cancel')),
          ),
          ElevatedButton(
            onPressed: () {
              if (key.currentState!.validate()) {
                Navigator.pop(dialogContext, true);
              }
            },
            child: Text(t('إضافة', 'Add')),
          ),
        ],
      ),
    );

    if (result == true) {
      try {
        await api.request(
          'POST',
          '/admin/locations',
          body: {'BuildingName': building.text.trim()},
        );

        await _loadAll(showLoading: false);

        if (mounted) {
          _message(t('تمت إضافة المكان بنجاح', 'Location added successfully'));
        }
      } catch (e) {
        if (mounted) _message(e.toString());
      }
    }

    await _disposeDialogControllers([building]);
  }

  Future<void> _deleteLocation(Map<String, dynamic> item) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(t('حذف الموقع؟', 'Delete location?')),
        content: Text(
          t(
            'هل أنت متأكد من حذف هذا الموقع؟ إذا كان مرتبطًا ببلاغات أو تفتيش فلن يسمح النظام بحذفه.',
            'Are you sure? Locations linked to reports or inspections cannot be deleted.',
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: Text(t('إلغاء', 'Cancel')),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: Colors.red),
            onPressed: () => Navigator.pop(dialogContext, true),
            child: Text(t('حذف', 'Delete')),
          ),
        ],
      ),
    );
    if (confirmed != true) return;

    try {
      await api.request('DELETE', '/admin/locations/${item['LocationID']}');
      await _loadAll(showLoading: false);
      if (mounted) _message(t('تم حذف الموقع', 'Location deleted'));
    } catch (e) {
      if (mounted) _message(e.toString());
    }
  }

  Future<String?> _teamNameDialog({
    String initial = '',
    required String title,
  }) async {
    final controller = TextEditingController(text: initial);
    final key = GlobalKey<FormState>();

    final result = await showDialog<String>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(title),
        content: Form(
          key: key,
          child: TextFormField(
            controller: controller,
            autofocus: true,
            decoration: InputDecoration(
              labelText: t('اسم الفريق', 'Team name'),
            ),
            validator: (value) => value == null || value.trim().isEmpty
                ? t('أدخل اسم الفريق', 'Enter team name')
                : null,
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: Text(t('إلغاء', 'Cancel')),
          ),
          ElevatedButton(
            onPressed: () {
              if (key.currentState!.validate()) {
                Navigator.pop(dialogContext, controller.text.trim());
              }
            },
            child: Text(t('حفظ', 'Save')),
          ),
        ],
      ),
    );

    await _disposeDialogControllers([controller]);
    return result;
  }

  Future<void> _addTeam() async {
    final name = await _teamNameDialog(
      title: t('إضافة فريق صيانة', 'Add maintenance team'),
    );

    if (name == null) return;

    try {
      await api.request(
        'POST',
        '/admin/maintenance-teams',
        body: {'TeamName': name},
      );

      await _loadAll(showLoading: false);

      if (mounted) {
        _message(t('تمت إضافة الفريق بنجاح', 'Team added successfully'));
      }
    } catch (e) {
      if (mounted) _message(e.toString());
    }
  }

  Future<void> _editTeam(Map<String, dynamic> item) async {
    final id = '${item['TeamID']}';

    final name = await _teamNameDialog(
      title: t('تعديل فريق الصيانة', 'Edit maintenance team'),
      initial: '${item['TeamName'] ?? ''}',
    );

    if (name == null) return;

    try {
      await api.request(
        'PUT',
        '/admin/maintenance-teams/$id',
        body: {'TeamName': name},
      );

      await _loadAll(showLoading: false);

      if (mounted) {
        _message(t('تم تحديث الفريق', 'Team updated'));
      }
    } catch (e) {
      if (mounted) _message(e.toString());
    }
  }

  Future<void> _deleteTeam(Map<String, dynamic> item) async {
    final id = '${item['TeamID']}';

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(t('حذف فريق الصيانة؟', 'Delete maintenance team?')),
        content: Text(
          t(
            'هل أنت متأكد من حذف الفريق "${item['TeamName']}"؟ لا يمكن حذف فريق مرتبط بفنيين أو فحوصات دورية.',
            'Are you sure you want to delete "${item['TeamName']}"? Teams assigned to technicians or periodic inspections cannot be deleted.',
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: Text(t('إلغاء', 'Cancel')),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: Colors.red,
              foregroundColor: Colors.white,
            ),
            onPressed: () => Navigator.pop(dialogContext, true),
            child: Text(t('حذف', 'Delete')),
          ),
        ],
      ),
    );

    if (confirmed != true) return;

    try {
      await api.request('DELETE', '/admin/maintenance-teams/$id');

      await _loadAll(showLoading: false);

      if (mounted) {
        _message(t('تم حذف الفريق', 'Team deleted'));
      }
    } catch (e) {
      if (mounted) {
        _message(
          t(
            'تعذر حذف الفريق. تأكد أنه غير مرتبط بفنيين أو فحوصات.',
            'Cannot delete this team. It may be assigned to technicians or inspections.',
          ),
        );
      }
    }
  }

  Widget _teamsTab() {
    final items = _filter(_teams, ['TeamName', 'TeamID']);

    return _listWithSearch(
      count: _teams.length,
      hint: t('ابحث باسم الفريق أو رقمه', 'Search team name or ID'),
      action: IconButton(
        onPressed: _addTeam,
        icon: const Icon(Icons.add_circle, color: Color(0xFF126B4B)),
        tooltip: t('إضافة فريق', 'Add team'),
      ),
      child: items.isEmpty
          ? _empty()
          : ListView.builder(
              padding: const EdgeInsets.all(16),
              itemCount: items.length,
              itemBuilder: (context, index) {
                final item = items[index];

                return _personCard(
                  icon: Icons.groups,
                  title: '${item['TeamName'] ?? ''}',
                  subtitle: '${t('رقم الفريق', 'Team ID')}: ${item['TeamID']}',
                  actions: [
                    OutlinedButton.icon(
                      onPressed: () => _editTeam(item),
                      icon: const Icon(Icons.edit),
                      label: Text(t('تعديل', 'Edit')),
                    ),
                    OutlinedButton.icon(
                      onPressed: () => _deleteTeam(item),
                      icon: const Icon(Icons.delete_outline, color: Colors.red),
                      label: Text(t('حذف', 'Delete')),
                    ),
                  ],
                );
              },
            ),
    );
  }

  Widget _personCard({
    required IconData icon,
    required String title,
    required String subtitle,
    required List<Widget> actions,
    String? detail,
  }) {
    return Card(
      margin: const EdgeInsets.only(bottom: 10),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                CircleAvatar(child: Icon(icon)),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        title,
                        style: const TextStyle(
                          fontWeight: FontWeight.bold,
                          fontSize: 16,
                        ),
                      ),
                      Text(subtitle),
                    ],
                  ),
                ),
              ],
            ),
            if (detail != null) ...[const SizedBox(height: 6), Text(detail)],
            if (actions.isNotEmpty) ...[
              const SizedBox(height: 8),
              Wrap(spacing: 8, runSpacing: 4, children: actions),
            ],
          ],
        ),
      ),
    );
  }

  Widget _supervisorsTab() {
    final items = _filter(_supervisors, [
      'FullName',
      'SupervisorID',
      'Username',
      'AdminLevel',
    ]);
    return _listWithSearch(
      count: _supervisors.length,
      hint: t(
        'ابحث بالاسم أو الرقم أو اسم المستخدم',
        'Search name, ID or username',
      ),
      action: IconButton(
        onPressed: _addSupervisor,
        icon: const Icon(Icons.add_circle, color: Color(0xFF126B4B)),
        tooltip: t('إضافة مشرف', 'Add supervisor'),
      ),
      child: items.isEmpty
          ? _empty()
          : ListView.builder(
              padding: const EdgeInsets.all(16),
              itemCount: items.length,
              itemBuilder: (context, index) {
                final item = items[index];
                final id = '${item['SupervisorID']}';
                final protected = id == '1015';
                final level = '${item['AdminLevel'] ?? 'supervisor'}';
                return _personCard(
                  icon: Icons.supervisor_account,
                  title: '${item['FullName'] ?? ''}',
                  subtitle:
                      '${t('الرقم', 'ID')}: $id  •  ${item['Username'] ?? ''}',
                  detail: '${t('الصلاحية', 'Access')}: $level',
                  actions: [
                    OutlinedButton.icon(
                      onPressed: protected ? null : () => _editSupervisor(item),
                      icon: const Icon(Icons.edit),
                      label: Text(t('تعديل', 'Edit')),
                    ),
                    OutlinedButton.icon(
                      onPressed: protected
                          ? null
                          : () => _changePassword(id, '/admin/supervisors'),
                      icon: const Icon(Icons.lock_reset),
                      label: Text(t('كلمة المرور', 'Password')),
                    ),
                    OutlinedButton.icon(
                      onPressed: protected
                          ? null
                          : () => _deleteSupervisor(item),
                      icon: const Icon(Icons.delete_outline, color: Colors.red),
                      label: Text(t('حذف', 'Delete')),
                    ),
                    if (_isSuperAdmin && !protected)
                      OutlinedButton.icon(
                        onPressed: () => _setAdminLevel(item),
                        icon: const Icon(Icons.admin_panel_settings),
                        label: Text(t('الصلاحيات', 'Privileges')),
                      ),
                  ],
                );
              },
            ),
    );
  }

  Widget _techniciansTab() {
    final items = _filter(_technicians, ['FullName', 'EmployeeID', 'TeamID']);
    return _listWithSearch(
      count: _technicians.length,
      hint: t('ابحث بالاسم أو الرقم الوظيفي', 'Search name or employee ID'),
      action: IconButton(
        onPressed: _addTechnician,
        icon: const Icon(Icons.add_circle, color: Color(0xFF126B4B)),
        tooltip: t('إضافة فني', 'Add technician'),
      ),
      child: items.isEmpty
          ? _empty()
          : ListView.builder(
              padding: const EdgeInsets.all(16),
              itemCount: items.length,
              itemBuilder: (context, index) {
                final item = items[index];
                final id = '${item['EmployeeID']}';
                return _personCard(
                  icon: Icons.engineering,
                  title: '${item['FullName'] ?? ''}',
                  subtitle: '${t('الرقم الوظيفي', 'Employee ID')}: $id',
                  detail:
                      '${t('الفريق', 'Team')}: ${item['team'] is Map ? item['team']['TeamName'] ?? '—' : '—'}  •  ${t('المهام المكتملة', 'Completed tasks')}: ${item['CompletedTasksCount'] ?? 0}',
                  actions: [
                    OutlinedButton.icon(
                      onPressed: () => _editTechnician(item),
                      icon: const Icon(Icons.edit),
                      label: Text(t('تعديل', 'Edit')),
                    ),
                    OutlinedButton.icon(
                      onPressed: () =>
                          _changePassword(id, '/admin/technicians'),
                      icon: const Icon(Icons.lock_reset),
                      label: Text(t('كلمة المرور', 'Password')),
                    ),
                    OutlinedButton.icon(
                      onPressed: () => _deleteTechnician(item),
                      icon: const Icon(Icons.delete_outline, color: Colors.red),
                      label: Text(t('حذف', 'Delete')),
                    ),
                  ],
                );
              },
            ),
    );
  }

  Widget _locationsTab() {
    final items = _filter(_locations, ['BuildingName', 'LocationID']);

    return _listWithSearch(
      count: _locations.length,
      hint: t(
        'ابحث باسم المبنى أو رقم الموقع',
        'Search building name or location ID',
      ),
      action: IconButton(
        onPressed: _addLocation,
        icon: const Icon(Icons.add_circle, color: Color(0xFF126B4B)),
        tooltip: t('إضافة مكان', 'Add location'),
      ),
      child: items.isEmpty
          ? _empty()
          : ListView.builder(
              padding: const EdgeInsets.all(16),
              itemCount: items.length,
              itemBuilder: (context, index) {
                final item = items[index];

                return _personCard(
                  icon: Icons.location_on,
                  title: '${item['BuildingName'] ?? ''}',
                  subtitle:
                      '${t('رقم الموقع', 'Location ID')}: ${item['LocationID']}',
                  actions: [
                    OutlinedButton.icon(
                      onPressed: () => _editLocation(item),
                      icon: const Icon(Icons.edit),
                      label: Text(t('تعديل', 'Edit')),
                    ),
                    OutlinedButton.icon(
                      onPressed: () => _deleteLocation(item),
                      icon: const Icon(Icons.delete_outline, color: Colors.red),
                      label: Text(t('حذف', 'Delete')),
                    ),
                  ],
                );
              },
            ),
    );
  }

  Widget _listWithSearch({
    required int count,
    required String hint,
    required Widget child,
    Widget? action,
  }) {
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 14, 8, 4),
          child: Row(
            children: [
              Expanded(
                child: TextField(
                  onChanged: (value) => setState(() => _search = value),
                  decoration: InputDecoration(
                    hintText: hint,
                    prefixIcon: const Icon(Icons.search),
                    filled: true,
                    fillColor: Colors.white,
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(14),
                      borderSide: BorderSide.none,
                    ),
                  ),
                ),
              ),
              if (action != null) action,
            ],
          ),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
          child: Align(
            alignment: Alignment.centerRight,
            child: Text(
              '${t('العدد', 'Total')}: $count',
              style: const TextStyle(fontWeight: FontWeight.bold),
            ),
          ),
        ),
        Expanded(child: child),
      ],
    );
  }

  Widget _empty() =>
      Center(child: Text(t('لا توجد نتائج مطابقة', 'No matching records')));

  @override
  Widget build(BuildContext context) {
    return Directionality(
      textDirection: widget.isArabic ? TextDirection.rtl : TextDirection.ltr,
      child: Scaffold(
        backgroundColor: const Color(0xFFF4F7F6),
        appBar: AppBar(
          title: Text(t('إدارة النظام', 'System Management')),
          backgroundColor: const Color(0xFF126B4B),
          foregroundColor: Colors.white,
          actions: [
            IconButton(
              onPressed: _loading ? null : _loadAll,
              icon: const Icon(Icons.refresh),
              tooltip: t('تحديث', 'Refresh'),
            ),
          ],
          bottom: TabBar(
            controller: _tabs,
            isScrollable: true,
            tabs: [
              Tab(text: t('المشرفون', 'Supervisors')),
              Tab(text: t('الفنيون', 'Technicians')),
              Tab(text: t('المواقع', 'Locations')),
              Tab(text: t('فرق الصيانة', 'Maintenance Teams')),
            ],
          ),
        ),
        body: _loading
            ? const Center(child: CircularProgressIndicator())
            : _error != null
            ? Center(
                child: Padding(
                  padding: const EdgeInsets.all(20),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(_error!, textAlign: TextAlign.center),
                      const SizedBox(height: 12),
                      ElevatedButton(
                        onPressed: _loadAll,
                        child: Text(t('إعادة المحاولة', 'Retry')),
                      ),
                    ],
                  ),
                ),
              )
            : TabBarView(
                controller: _tabs,
                children: [
                  _supervisorsTab(),
                  _techniciansTab(),
                  _locationsTab(),
                  _teamsTab(),
                ],
              ),
      ),
    );
  }
}
