
import 'package:flutter/material.dart';

import '../services/session.dart';

class AdminStudentsScreen extends StatefulWidget {
  const AdminStudentsScreen({
    super.key,
    required this.isArabic,
  });

  final bool isArabic;

  @override
  State<AdminStudentsScreen> createState() =>
      _AdminStudentsScreenState();
}

class _AdminStudentsScreenState extends State<AdminStudentsScreen> {
  bool _loading = true;
  bool _saving = false;
  String? _error;
  List<Map<String, dynamic>> _students = [];
  String _search = '';

  String t(String ar, String en) =>
      widget.isArabic ? ar : en;

  @override
  void initState() {
    super.initState();
    _loadStudents();
  }

  Future<void> _loadStudents() async {
    if (!canAccessAdminDashboard) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = t('ليس لديك صلاحية الوصول.', 'Access denied.');
      });
      return;
    }

    setState(() {
      _loading = true;
      _error = null;
    });

    try {
      final response =
          await api.request('GET', '/admin/students');

      if (response is! Map || response['students'] is! List) {
        throw Exception('Invalid students response');
      }

      if (!mounted) return;

      setState(() {
        _students = (response['students'] as List)
            .whereType<Map>()
            .map((e) => Map<String, dynamic>.from(e))
            .toList();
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

  List<Map<String, dynamic>> get _filteredStudents {
    final query = _search.trim().toLowerCase();

    if (query.isEmpty) return _students;

    return _students.where((student) {
      final name = (student['FullName'] ?? '')
          .toString().toLowerCase();
      final id = (student['StudentID'] ?? '')
          .toString().toLowerCase();
      final contact = (student['ContactInfo'] ?? '')
          .toString().toLowerCase();

      return name.contains(query) ||
          id.contains(query) ||
          contact.contains(query);
    }).toList();
  }

  // ---------------------------------------------------------------------------
  // Add student
  // ---------------------------------------------------------------------------

  Future<void> _addStudent() async {
    final idController = TextEditingController();
    final nameController = TextEditingController();
    final passwordController = TextEditingController();
    final contactController = TextEditingController();
    final languageController =
        TextEditingController(text: 'Arabic');

    final formKey = GlobalKey<FormState>();

    final saved = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(t('إضافة طالب جديد', 'Add New Student')),
        content: Form(
          key: formKey,
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextFormField(
                  controller: idController,
                  decoration: InputDecoration(
                    labelText: t('الرقم الجامعي', 'Student ID'),
                  ),
                  validator: (value) =>
                      value == null || value.trim().isEmpty
                          ? t('أدخل الرقم الجامعي', 'Enter student ID')
                          : null,
                ),
                TextFormField(
                  controller: nameController,
                  decoration: InputDecoration(
                    labelText: t('الاسم الكامل', 'Full name'),
                  ),
                  validator: (value) =>
                      value == null || value.trim().isEmpty
                          ? t('أدخل الاسم', 'Enter a name')
                          : null,
                ),
                TextFormField(
                  controller: passwordController,
                  obscureText: true,
                  decoration: InputDecoration(
                    labelText: t('كلمة المرور', 'Password'),
                  ),
                  validator: (value) =>
                      value == null || value.length < 8
                          ? t(
                              'كلمة المرور 8 أحرف على الأقل',
                              'Password must be at least 8 characters',
                            )
                          : null,
                ),
                TextFormField(
                  controller: contactController,
                  decoration: InputDecoration(
                    labelText: t('معلومات التواصل', 'Contact info'),
                  ),
                  validator: (value) =>
                      value == null || value.trim().isEmpty
                          ? t(
                              'أدخل معلومات التواصل',
                              'Enter contact information',
                            )
                          : null,
                ),
                TextFormField(
                  controller: languageController,
                  decoration: InputDecoration(
                    labelText: t('اللغة المفضلة', 'Language preference'),
                  ),
                  validator: (value) =>
                      value == null || value.trim().isEmpty
                          ? t('أدخل اللغة', 'Enter a language')
                          : null,
                ),
              ],
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: Text(t('إلغاء', 'Cancel')),
          ),
          ElevatedButton(
            onPressed: () {
              if (formKey.currentState!.validate()) {
                Navigator.pop(dialogContext, true);
              }
            },
            child: Text(t('إضافة', 'Add')),
          ),
        ],
      ),
    );

    if (saved == true) {
      try {
        await api.request(
          'POST',
          '/admin/students',
          body: {
            'StudentID': idController.text.trim(),
            'FullName': nameController.text.trim(),
            'Password': passwordController.text,
            'ContactInfo': contactController.text.trim(),
            'LanguagePreference': languageController.text.trim(),
          },
        );

        if (!mounted) return;

        _message(
          t('تم إنشاء حساب الطالب بنجاح', 'Student account created successfully'),
        );

        await _loadStudents();
      } catch (e) {
        if (mounted) _message(e.toString());
      }
    }

  }

  // ---------------------------------------------------------------------------
  // Delete student
  // ---------------------------------------------------------------------------

  Future<void> _deleteStudent(
    Map<String, dynamic> student,
  ) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(t('تأكيد الحذف', 'Confirm deletion')),
        content: Text(
          t(
            'هل أنت متأكد من حذف حساب الطالب ${student['FullName']}؟ لا يمكن التراجع عن هذه العملية.',
            'Are you sure you want to delete ${student['FullName']}? This action cannot be undone.',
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
      await api.request(
        'DELETE',
        '/admin/students/${student['StudentID']}',
      );

      if (!mounted) return;

      _message(
        t('تم حذف حساب الطالب بنجاح', 'Student deleted successfully'),
      );

      await _loadStudents();
    } catch (e) {
      if (mounted) _message(e.toString());
    }
  }

  // ---------------------------------------------------------------------------
  // Edit student
  // ---------------------------------------------------------------------------

  Future<void> _editStudent(
    Map<String, dynamic> student,
  ) async {
    final nameController =
        TextEditingController(text: '${student['FullName'] ?? ''}');
    final contactController =
        TextEditingController(text: '${student['ContactInfo'] ?? ''}');
    final languageController = TextEditingController(
      text: '${student['LanguagePreference'] ?? ''}',
    );

    final formKey = GlobalKey<FormState>();

    final saved = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(t('تعديل بيانات الطالب', 'Edit Student')),
        content: Form(
          key: formKey,
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextFormField(
                  controller: nameController,
                  decoration: InputDecoration(
                    labelText: t('الاسم الكامل', 'Full name'),
                  ),
                  validator: (value) =>
                      value == null || value.trim().isEmpty
                          ? t('أدخل الاسم', 'Enter a name')
                          : null,
                ),
                TextFormField(
                  controller: contactController,
                  decoration: InputDecoration(
                    labelText: t('معلومات التواصل', 'Contact info'),
                  ),
                ),
                TextFormField(
                  controller: languageController,
                  decoration: InputDecoration(
                    labelText: t('اللغة المفضلة', 'Language preference'),
                  ),
                ),
              ],
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: Text(t('إلغاء', 'Cancel')),
          ),
          ElevatedButton(
            onPressed: () {
              if (formKey.currentState!.validate()) {
                Navigator.pop(dialogContext, true);
              }
            },
            child: Text(t('حفظ', 'Save')),
          ),
        ],
      ),
    );

    if (saved == true) {
      try {
        await api.request(
          'PUT',
          '/admin/students/${student['StudentID']}',
          body: {
            'FullName': nameController.text.trim(),
            if (contactController.text.trim().isNotEmpty)
              'ContactInfo': contactController.text.trim(),
            if (languageController.text.trim().isNotEmpty)
              'LanguagePreference': languageController.text.trim(),
          },
        );

        if (!mounted) return;

        _message(
          t('تم تحديث بيانات الطالب بنجاح', 'Student updated successfully'),
        );

        await _loadStudents();
      } catch (e) {
        if (mounted) _message(e.toString());
      }
    }

  }

  // ---------------------------------------------------------------------------
  // Change password
  // ---------------------------------------------------------------------------

  Future<void> _changePassword(
    Map<String, dynamic> student,
  ) async {
    final controller = TextEditingController();
    final formKey = GlobalKey<FormState>();

    final saved = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(t('تغيير كلمة المرور', 'Change Password')),
        content: Form(
          key: formKey,
          child: TextFormField(
            controller: controller,
            obscureText: true,
            decoration: InputDecoration(
              labelText: t('كلمة المرور الجديدة', 'New password'),
            ),
            validator: (value) =>
                value == null || value.length < 8
                    ? t(
                        'كلمة المرور يجب أن تكون 8 أحرف على الأقل',
                        'Password must be at least 8 characters',
                      )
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
              if (formKey.currentState!.validate()) {
                Navigator.pop(dialogContext, true);
              }
            },
            child: Text(t('تغيير', 'Change')),
          ),
        ],
      ),
    );

    if (saved == true) {
      try {
        await api.request(
          'PATCH',
          '/admin/students/${student['StudentID']}/password',
          body: {'password': controller.text},
        );

        if (mounted) {
          _message(
            t('تم تغيير كلمة المرور بنجاح', 'Password changed successfully'),
          );
        }
      } catch (e) {
        if (mounted) _message(e.toString());
      }
    }

  }

  void _message(String message) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(message)),
    );
  }

  // ---------------------------------------------------------------------------
  // Build
  // ---------------------------------------------------------------------------

  @override
  Widget build(BuildContext context) {
    final students = _filteredStudents;

    return Directionality(
      textDirection: widget.isArabic
          ? TextDirection.rtl
          : TextDirection.ltr,
      child: Scaffold(
        backgroundColor: const Color(0xFFF4F7F6),
        appBar: AppBar(
          title: Text(t('إدارة الطلاب', 'Manage Students')),
          backgroundColor: const Color(0xFF126B4B),
          foregroundColor: Colors.white,
          actions: [
            IconButton(
              onPressed: _loading ? null : _loadStudents,
              icon: const Icon(Icons.refresh),
              tooltip: t('تحديث', 'Refresh'),
            ),
            IconButton(
              onPressed: _loading ? null : _addStudent,
              icon: const Icon(Icons.person_add_alt_1),
              tooltip: t('إضافة طالب', 'Add student'),
            ),
          ],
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
                            onPressed: _loadStudents,
                            child: Text(t('إعادة المحاولة', 'Retry')),
                          ),
                        ],
                      ),
                    ),
                  )
                : Column(
                    children: [
                      Padding(
                        padding: const EdgeInsets.all(16),
                        child: TextField(
                          onChanged: (value) {
                            setState(() => _search = value);
                          },
                          decoration: InputDecoration(
                            hintText: t(
                              'ابحث بالاسم أو الرقم أو التواصل',
                              'Search by name, ID or contact',
                            ),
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
                      Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 16,
                        ),
                        child: Align(
                          alignment: Alignment.centerRight,
                          child: Text(
                            '${t('عدد الطلاب', 'Students')}: ${_students.length}',
                            style: const TextStyle(
                              fontWeight: FontWeight.bold,
                              fontSize: 16,
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(height: 8),
                      Expanded(
                        child: students.isEmpty
                            ? Center(
                                child: Text(
                                  t(
                                    'لا يوجد طلاب مطابقون للبحث',
                                    'No matching students',
                                  ),
                                ),
                              )
                            : RefreshIndicator(
                                onRefresh: _loadStudents,
                                child: ListView.builder(
                                  padding: const EdgeInsets.all(16),
                                  itemCount: students.length,
                                  itemBuilder: (context, index) {
                                    final student = students[index];

                                    return Card(
                                      margin: const EdgeInsets.only(
                                        bottom: 12,
                                      ),
                                      child: Padding(
                                        padding: const EdgeInsets.all(14),
                                        child: Column(
                                          crossAxisAlignment:
                                              CrossAxisAlignment.start,
                                          children: [
                                            Row(
                                              children: [
                                                const CircleAvatar(
                                                  child: Icon(Icons.school),
                                                ),
                                                const SizedBox(width: 12),
                                                Expanded(
                                                  child: Column(
                                                    crossAxisAlignment:
                                                        CrossAxisAlignment.start,
                                                    children: [
                                                      Text(
                                                        '${student['FullName'] ?? ''}',
                                                        style: const TextStyle(
                                                          fontWeight:
                                                              FontWeight.bold,
                                                          fontSize: 16,
                                                        ),
                                                      ),
                                                      Text(
                                                        '${t('الرقم الجامعي', 'Student ID')}: ${student['StudentID'] ?? ''}',
                                                      ),
                                                    ],
                                                  ),
                                                ),
                                              ],
                                            ),
                                            const Divider(height: 22),
                                            Text(
                                              '${t('التواصل', 'Contact')}: ${student['ContactInfo'] ?? '—'}',
                                            ),
                                            const SizedBox(height: 4),
                                            Text(
                                              '${t('اللغة', 'Language')}: ${student['LanguagePreference'] ?? '—'}',
                                            ),
                                            const SizedBox(height: 10),
                                            Wrap(
                                              spacing: 8,
                                              children: [
                                                OutlinedButton.icon(
                                                  onPressed: () =>
                                                      _editStudent(student),
                                                  icon: const Icon(Icons.edit),
                                                  label: Text(t('تعديل', 'Edit')),
                                                ),
                                                OutlinedButton.icon(
                                                  onPressed: () =>
                                                      _changePassword(student),
                                                  icon: const Icon(
                                                    Icons.lock_reset,
                                                  ),
                                                  label: Text(
                                                    t('كلمة المرور', 'Password'),
                                                  ),
                                                ),
                                                OutlinedButton.icon(
                                                  onPressed: () =>
                                                      _deleteStudent(student),
                                                  style:
                                                      OutlinedButton.styleFrom(
                                                    foregroundColor: Colors.red,
                                                  ),
                                                  icon: const Icon(
                                                    Icons.delete_outline,
                                                  ),
                                                  label: Text(
                                                    t('حذف', 'Delete'),
                                                  ),
                                                ),
                                              ],
                                            ),
                                          ],
                                        ),
                                      ),
                                    );
                                  },
                                ),
                              ),
                      ),
                    ],
                  ),
      ),
    );
  }
}
