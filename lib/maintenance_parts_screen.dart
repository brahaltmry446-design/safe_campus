import 'package:flutter/material.dart';

// نموذج بيانات القطعة المستهلكة
class ConsumedPartItem {
  String name;
  int quantity;

  ConsumedPartItem({required this.name, required this.quantity});
}

// نموذج بيانات سجل المهمة والمواد
class TaskMaterialRecord {
  String taskTitle;
  String location;
  String dateSent;
  List<ConsumedPartItem> parts;
  String maintenanceNote;
  String? photoPath;
  String auditStatus; // 'pending_supervisor' (بانتظار مطابقة المشرف), 'approved' (معتمد)

  TaskMaterialRecord({
    required this.taskTitle,
    required this.location,
    required this.dateSent,
    required this.parts,
    required this.maintenanceNote,
    this.photoPath,
    required this.auditStatus,
  });
}

// الشاشة الرئيسية لفرق الصيانة مع شريط التنقل السفلي (Bottom Navigation)
class MaintenancePartsMainScreen extends StatefulWidget {
  final String userName;
  final bool isArabic;
  final int initialTabIndex;

  const MaintenancePartsMainScreen({
    super.key,
    required this.userName,
    this.isArabic = true,
    this.initialTabIndex = 0,
  });

  @override
  State<MaintenancePartsMainScreen> createState() =>
      _MaintenancePartsMainScreenState();
}

class _MaintenancePartsMainScreenState
    extends State<MaintenancePartsMainScreen> {
  late int _currentIndex;
  late bool _isAr;

  // حالة سجل المواد والمصروفات الحالية
  final TaskMaterialRecord _currentRecord = TaskMaterialRecord(
    taskTitle: 'مقبس كهربائي معطل',
    location: 'المبنى A - الغرفة 102',
    dateSent: '2026/11/21',
    parts: [
      ConsumedPartItem(name: 'مقبس كهربائي جداري', quantity: 1),
      ConsumedPartItem(name: 'مفتاح قاطع فرعي', quantity: 1),
    ],
    maintenanceNote:
        'تم استبدال المقبس التالف والقاطع الفرعي المحترق واختبار التشغيل بنجاح',
    auditStatus: 'pending_supervisor',
  );

  @override
  void initState() {
    super.initState();
    _currentIndex = widget.initialTabIndex;
    _isAr = widget.isArabic;
  }

  String t(String ar, String en) => _isAr ? ar : en;

  @override
  Widget build(BuildContext context) {
    return Directionality(
      textDirection: _isAr ? TextDirection.rtl : TextDirection.ltr,
      child: Scaffold(
        backgroundColor: const Color(0xFFF4F7F5),
        body: IndexedStack(
          index: _currentIndex,
          children: [
            // الشاشة 1: تسجيل القطع المستهلكة
            RegisterConsumedPartsScreen(
              record: _currentRecord,
              isArabic: _isAr,
              onConfirmed: (updatedParts) {
                setState(() {
                  _currentRecord.parts = updatedParts;
                });
                Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (context) => ExecutionAndStatusUpdateScreen(
                      record: _currentRecord,
                      isArabic: _isAr,
                      onSubmittedForReview: (note, photo) {
                        setState(() {
                          _currentRecord.maintenanceNote = note;
                          _currentRecord.photoPath = photo;
                          _currentIndex = 2; // الانتقال لسجل المواد والمراجعة
                        });
                      },
                    ),
                  ),
                );
              },
            ),
            // الشاشة 2: تنفيذ وتحديث الحالة
            ExecutionAndStatusUpdateScreen(
              record: _currentRecord,
              isArabic: _isAr,
              onSubmittedForReview: (note, photo) {
                setState(() {
                  _currentRecord.maintenanceNote = note;
                  _currentRecord.photoPath = photo;
                  _currentIndex = 2;
                });
              },
            ),
            // الشاشة 3: سجل المواد والمراجعة
            MaterialsAuditLogScreen(record: _currentRecord, isArabic: _isAr),
            // الشاشة 4: الملف الشخصي لفني الصيانة
            _buildWorkerProfileTab(),
          ],
        ),
        bottomNavigationBar: Container(
          decoration: BoxDecoration(
            color: Colors.white,
            boxShadow: [
              BoxShadow(
                color: Colors.black.withOpacity(0.06),
                blurRadius: 10,
                offset: const Offset(0, -3),
              ),
            ],
          ),
          child: BottomNavigationBar(
            currentIndex: _currentIndex,
            onTap: (index) => setState(() => _currentIndex = index),
            selectedItemColor: const Color(0xFF1A5D3A),
            unselectedItemColor: const Color(0xFF8B9B90),
            backgroundColor: Colors.white,
            elevation: 0,
            type: BottomNavigationBarType.fixed,
            selectedFontSize: 12,
            unselectedFontSize: 12,
            items: [
              BottomNavigationBarItem(
                icon: const Icon(Icons.home_outlined),
                activeIcon: const Icon(Icons.home_rounded),
                label: t('الرئيسية', 'Home'),
              ),
              BottomNavigationBarItem(
                icon: const Icon(Icons.build_outlined),
                activeIcon: const Icon(Icons.build_rounded),
                label: t('المهام', 'Tasks'),
              ),
              BottomNavigationBarItem(
                icon: const Icon(Icons.receipt_long_outlined),
                activeIcon: const Icon(Icons.receipt_long_rounded),
                label: t('السجل', 'Log'),
              ),
              BottomNavigationBarItem(
                icon: const Icon(Icons.person_outline),
                activeIcon: const Icon(Icons.person_rounded),
                label: t('الملف الشخصي', 'Profile'),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildWorkerProfileTab() {
    return Scaffold(
      backgroundColor: const Color(0xFFF4F7F5),
      appBar: AppBar(
        backgroundColor: const Color(0xFF1A5D3A),
        title: Text(
          t('الملف الشخصي لفني الصيانة', 'Worker Profile'),
          style: const TextStyle(
            color: Colors.white,
            fontWeight: FontWeight.bold,
          ),
        ),
        centerTitle: true,
      ),
      body: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              const CircleAvatar(
                radius: 40,
                backgroundColor: Color(0xFF1A5D3A),
                child: Icon(Icons.engineering, size: 50, color: Colors.white),
              ),
              const SizedBox(height: 14),
              Text(
                widget.userName,
                style: const TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.bold,
                  color: Color(0xFF1A2E22),
                ),
              ),
              const SizedBox(height: 4),
              Text(
                t('فريق الصيانة العامة - USHRS', 'Maintenance Team - USHRS'),
                style: const TextStyle(color: Color(0xFF6B7C72)),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// --------------------------------------------------------------------------
// الشاشة 1: تسجيل القطع المستهلكة (Register Consumed Parts Screen)
// --------------------------------------------------------------------------
class RegisterConsumedPartsScreen extends StatefulWidget {
  final TaskMaterialRecord record;
  final bool isArabic;
  final Function(List<ConsumedPartItem>) onConfirmed;

  const RegisterConsumedPartsScreen({
    super.key,
    required this.record,
    required this.isArabic,
    required this.onConfirmed,
  });

  @override
  State<RegisterConsumedPartsScreen> createState() =>
      _RegisterConsumedPartsScreenState();
}

class _RegisterConsumedPartsScreenState
    extends State<RegisterConsumedPartsScreen> {
  late List<ConsumedPartItem> _partsList;
  bool _noPartsConsumed = false;

  @override
  void initState() {
    super.initState();
    _partsList = widget.record.parts
        .map((p) => ConsumedPartItem(name: p.name, quantity: p.quantity))
        .toList();
  }

  String t(String ar, String en) => widget.isArabic ? ar : en;

  void _addNewPartDialog() {
    final nameController = TextEditingController();
    int qty = 1;

    showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (context, setDialogState) => Directionality(
          textDirection: widget.isArabic
              ? TextDirection.rtl
              : TextDirection.ltr,
          child: AlertDialog(
            scrollable: true,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(18),
            ),
            title: Text(
              t('إضافة قطعة مستهلكة', 'Add Consumed Part'),
              style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
            ),
            content: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextField(
                  controller: nameController,
                  decoration: InputDecoration(
                    labelText: t(
                      'اسم القطعة أو مادة الصيانة',
                      'Part or Material Name',
                    ),
                    hintText: t(
                      'مثال: صمام مياه / سلك 2 ملم',
                      'e.g. Water valve / Wire',
                    ),
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                ),
                const SizedBox(height: 16),
                Wrap(
                  spacing: 12,
                  runSpacing: 6,
                  alignment: WrapAlignment.spaceBetween,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Text(
                      t('الكمية:', 'Quantity:'),
                      style: const TextStyle(fontWeight: FontWeight.bold),
                    ),
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        IconButton(
                          onPressed: qty > 1
                              ? () => setDialogState(() => qty--)
                              : null,
                          icon: const Icon(
                            Icons.remove_circle_outline,
                            color: Color(0xFF1A5D3A),
                          ),
                        ),
                        Text(
                          '$qty',
                          style: const TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        IconButton(
                          onPressed: () => setDialogState(() => qty++),
                          icon: const Icon(
                            Icons.add_circle_outline,
                            color: Color(0xFF1A5D3A),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ],
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(ctx),
                child: Text(
                  t('إلغاء', 'Cancel'),
                  style: const TextStyle(color: Color(0xFF6B7C72)),
                ),
              ),
              ElevatedButton(
                onPressed: () {
                  final name = nameController.text.trim();
                  if (name.isNotEmpty) {
                    setState(() {
                      _partsList.add(
                        ConsumedPartItem(name: name, quantity: qty),
                      );
                      _noPartsConsumed = false;
                    });
                    Navigator.pop(ctx);
                  }
                },
                style: ElevatedButton.styleFrom(
                  backgroundColor: const Color(0xFF1A5D3A),
                  foregroundColor: Colors.white,
                ),
                child: Text(t('إضافة', 'Add')),
              ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF4F7F5),
      appBar: AppBar(
        backgroundColor: const Color(0xFF1A5D3A),
        elevation: 0,
        centerTitle: true,
        leading: IconButton(
          icon: const Icon(
            Icons.arrow_back_ios_new_rounded,
            color: Colors.white,
            size: 20,
          ),
          onPressed: () =>
              Navigator.canPop(context) ? Navigator.pop(context) : null,
        ),
        title: Text(
          t('تسجيل القطع المستهلكة', 'Register Consumed Parts'),
          style: const TextStyle(
            color: Colors.white,
            fontSize: 18,
            fontWeight: FontWeight.bold,
          ),
        ),
      ),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(18.0),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // 1. بطاقة معلومات المهمة
              Text(
                t('معلومات المهمة', 'Task Information'),
                style: const TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.bold,
                  color: Color(0xFF1A2E22),
                ),
              ),
              const SizedBox(height: 8),
              Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: const Color(0xFFE5ECE8)),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '${t('المهمة:', 'Task:')} ${widget.record.taskTitle}',
                      style: const TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.bold,
                        color: Color(0xFF1A2E22),
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      '${t('الموقع:', 'Location:')} ${widget.record.location}',
                      style: const TextStyle(
                        fontSize: 13,
                        color: Color(0xFF6B7C72),
                      ),
                    ),
                  ],
                ),
              ),

              const SizedBox(height: 16),

              // 2. مربع خيار السماح بالتخطي إن لم تكن هناك قطع غيار
              Container(
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: const Color(0xFFE5ECE8)),
                ),
                child: CheckboxListTile(
                  value: _noPartsConsumed,
                  onChanged: (val) {
                    setState(() {
                      _noPartsConsumed = val ?? false;
                    });
                  },
                  activeColor: const Color(0xFF1A5D3A),
                  title: Text(
                    t(
                      'لم يتم استهلاك أي قطع غيار (للسماح بالتخطي إن لم يكن هناك قطع)',
                      'No spare parts consumed (Skip if no parts used)',
                    ),
                    style: const TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w600,
                      color: Color(0xFF4A5D52),
                    ),
                  ),
                  controlAffinity: ListTileControlAffinity.leading,
                ),
              ),

              const SizedBox(height: 18),

              // 3. قائمة القطع المضافة
              Text(
                t('قائمة القطع المضافة', 'Added Parts List'),
                style: const TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.bold,
                  color: Color(0xFF1A2E22),
                ),
              ),
              const SizedBox(height: 10),

              if (_noPartsConsumed) ...[
                Container(
                  padding: const EdgeInsets.all(20),
                  decoration: BoxDecoration(
                    color: const Color(0xFFFEF3C7),
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: Center(
                    child: Text(
                      t(
                        'تم تحديد عدم استهلاك أي قطع لهذه المهمة',
                        'Marked as no parts consumed for this task',
                      ),
                      style: const TextStyle(
                        color: Color(0xFFB45309),
                        fontSize: 13,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                ),
              ] else if (_partsList.isEmpty) ...[
                Container(
                  padding: const EdgeInsets.all(24),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: const Color(0xFFE5ECE8)),
                  ),
                  child: Center(
                    child: Text(
                      t(
                        'لم تقم بإضافة قطع بعد، اضغط على زر الإضافة بالأسفل',
                        'No parts added yet. Click add button below.',
                      ),
                      style: const TextStyle(
                        color: Color(0xFF6B7C72),
                        fontSize: 13,
                      ),
                    ),
                  ),
                ),
              ] else ...[
                Column(
                  children: List.generate(_partsList.length, (index) {
                    final item = _partsList[index];
                    return Container(
                      margin: const EdgeInsets.only(bottom: 10),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 12,
                      ),
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(color: const Color(0xFFE5ECE8)),
                      ),
                      child: Row(
                        children: [
                          // زر الحذف الأحمـر
                          IconButton(
                            icon: const Icon(
                              Icons.delete_outline_rounded,
                              color: Color(0xFFDC2626),
                              size: 22,
                            ),
                            onPressed: () {
                              setState(() {
                                _partsList.removeAt(index);
                              });
                            },
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              item.name,
                              style: const TextStyle(
                                fontSize: 14,
                                fontWeight: FontWeight.bold,
                                color: Color(0xFF1A2E22),
                              ),
                            ),
                          ),
                          // أدوات تحكم بالكمية (- 1 +)
                          Container(
                            decoration: BoxDecoration(
                              color: const Color(0xFFF4F7F5),
                              borderRadius: BorderRadius.circular(10),
                            ),
                            child: Row(
                              children: [
                                IconButton(
                                  constraints: const BoxConstraints(
                                    minWidth: 32,
                                    minHeight: 32,
                                  ),
                                  icon: const Icon(
                                    Icons.remove,
                                    size: 16,
                                    color: Color(0xFF1A5D3A),
                                  ),
                                  onPressed: item.quantity > 1
                                      ? () {
                                          setState(() {
                                            item.quantity--;
                                          });
                                        }
                                      : null,
                                ),
                                Padding(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 6,
                                  ),
                                  child: Text(
                                    '${item.quantity}',
                                    style: const TextStyle(
                                      fontSize: 14,
                                      fontWeight: FontWeight.bold,
                                      color: Color(0xFF1A2E22),
                                    ),
                                  ),
                                ),
                                IconButton(
                                  constraints: const BoxConstraints(
                                    minWidth: 32,
                                    minHeight: 32,
                                  ),
                                  icon: const Icon(
                                    Icons.add,
                                    size: 16,
                                    color: Color(0xFF1A5D3A),
                                  ),
                                  onPressed: () {
                                    setState(() {
                                      item.quantity++;
                                    });
                                  },
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    );
                  }),
                ),
              ],

              const SizedBox(height: 14),

              // زر إضافة قطعة مستهلكة
              Container(
                constraints: const BoxConstraints(minHeight: 46),
                child: OutlinedButton.icon(
                  onPressed: _addNewPartDialog,
                  icon: const Icon(Icons.add_rounded, size: 20),
                  label: Text(
                    t('إضافة قطعة مستهلكة', 'Add Consumed Part'),
                    style: const TextStyle(fontWeight: FontWeight.bold),
                  ),
                  style: OutlinedButton.styleFrom(
                    foregroundColor: const Color(0xFF1A5D3A),
                    side: const BorderSide(
                      color: Color(0xFF1A5D3A),
                      width: 1.2,
                    ),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                ),
              ),

              const SizedBox(height: 24),

              // زر التأكيد الرئيسي
              Container(
                constraints: const BoxConstraints(minHeight: 52),
                child: ElevatedButton(
                  onPressed: () {
                    widget.onConfirmed(_noPartsConsumed ? [] : _partsList);
                  },
                  style: ElevatedButton.styleFrom(
                    backgroundColor: const Color(0xFF1A5D3A),
                    foregroundColor: Colors.white,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14),
                    ),
                  ),
                  child: Text(
                    t('تأكيد القطع المستهلكة', 'Confirm Consumed Parts'),
                    style: const TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// --------------------------------------------------------------------------
// الشاشة 2: تنفيذ وتحديث الحالة (Execution & Status Update Screen)
// --------------------------------------------------------------------------
class ExecutionAndStatusUpdateScreen extends StatefulWidget {
  final TaskMaterialRecord record;
  final bool isArabic;
  final Function(String note, String? photo) onSubmittedForReview;

  const ExecutionAndStatusUpdateScreen({
    super.key,
    required this.record,
    required this.isArabic,
    required this.onSubmittedForReview,
  });

  @override
  State<ExecutionAndStatusUpdateScreen> createState() =>
      _ExecutionAndStatusUpdateScreenState();
}

class _ExecutionAndStatusUpdateScreenState
    extends State<ExecutionAndStatusUpdateScreen> {
  late TextEditingController _noteController;
  bool _hasPhotoAttached = true; // محاكاة ترفيق صورة الاصلاح

  @override
  void initState() {
    super.initState();
    _noteController = TextEditingController(
      text: widget.record.maintenanceNote,
    );
  }

  @override
  void dispose() {
    _noteController.dispose();
    super.dispose();
  }

  String t(String ar, String en) => widget.isArabic ? ar : en;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF4F7F5),
      appBar: AppBar(
        backgroundColor: const Color(0xFF1A5D3A),
        elevation: 0,
        centerTitle: true,
        leading: IconButton(
          icon: const Icon(
            Icons.arrow_back_ios_new_rounded,
            color: Colors.white,
            size: 20,
          ),
          onPressed: () =>
              Navigator.canPop(context) ? Navigator.pop(context) : null,
        ),
        title: Text(
          t('تنفيذ وتحديث الحالة', 'Execution & Status Update'),
          style: const TextStyle(
            color: Colors.white,
            fontSize: 18,
            fontWeight: FontWeight.bold,
          ),
        ),
      ),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(18.0),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // 1. شريط مراحل التقدم المكتملة (Progress Stepper)
              Container(
                padding: const EdgeInsets.symmetric(
                  vertical: 16,
                  horizontal: 12,
                ),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: const Color(0xFFE5ECE8)),
                ),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisAlignment: MainAxisAlignment.spaceAround,
                  children: [
                    Expanded(
                      flex: 4,
                      child: _buildStepCircle(
                        '1',
                        t('قيد المعالجة', 'In Progress'),
                        isDone: true,
                      ),
                    ),
                    _buildStepLine(isDone: true),
                    Expanded(
                      flex: 4,
                      child: _buildStepCircle(
                        '2',
                        t('جارٍ الإصلاح', 'Repairing'),
                        isDone: true,
                      ),
                    ),
                    _buildStepLine(isDone: true),
                    Expanded(
                      flex: 4,
                      child: _buildStepCircle(
                        '3',
                        t('تم الإصلاح', 'Repaired'),
                        isDone: true,
                      ),
                    ),
                    _buildStepLine(isDone: false),
                    Expanded(
                      flex: 4,
                      child: _buildStepCircle(
                        '4',
                        t('في انتظار المعاينة', 'Awaiting Audit'),
                        isCurrent: true,
                      ),
                    ),
                  ],
                ),
              ),

              const SizedBox(height: 18),

              // 2. القطع المستهلكة المعتمدة
              Text(
                t('القطع المستهلكة المعتمدة', 'Approved Consumed Parts'),
                style: const TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.bold,
                  color: Color(0xFF1A2E22),
                ),
              ),
              const SizedBox(height: 8),
              Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: const Color(0xFFE5ECE8)),
                ),
                child: widget.record.parts.isEmpty
                    ? Text(
                        t(
                          'لم يتم استهلاك أي قطع لهذه المهمة',
                          'No parts used for this task',
                        ),
                        style: const TextStyle(color: Color(0xFF6B7C72)),
                      )
                    : Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: widget.record.parts
                            .map(
                              (p) => Padding(
                                padding: const EdgeInsets.only(bottom: 6.0),
                                child: Row(
                                  mainAxisAlignment:
                                      MainAxisAlignment.spaceBetween,
                                  children: [
                                    Expanded(
                                      child: Text(
                                        '• ${p.name}',
                                        style: const TextStyle(
                                          fontSize: 13.5,
                                          fontWeight: FontWeight.bold,
                                          color: Color(0xFF1A2E22),
                                        ),
                                      ),
                                    ),
                                    const SizedBox(width: 8),
                                    Text(
                                      '(${p.quantity})',
                                      style: const TextStyle(
                                        fontSize: 13,
                                        color: Color(0xFF6B7C72),
                                        fontWeight: FontWeight.bold,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            )
                            .toList(),
                      ),
              ),

              const SizedBox(height: 16),

              // 3. ملاحظات الصيانة
              Text(
                t('ملاحظات الصيانة', 'Maintenance Notes'),
                style: const TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.bold,
                  color: Color(0xFF1A2E22),
                ),
              ),
              const SizedBox(height: 8),
              TextField(
                controller: _noteController,
                maxLines: 3,
                style: const TextStyle(
                  fontSize: 13.5,
                  color: Color(0xFF1A2E22),
                ),
                decoration: InputDecoration(
                  hintText: t(
                    'أدخل تفاصيل وملاحظات عملية الإصلاح...',
                    'Enter repair notes...',
                  ),
                  filled: true,
                  fillColor: Colors.white,
                  contentPadding: const EdgeInsets.all(12),
                  enabledBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                    borderSide: const BorderSide(color: Color(0xFFE5ECE8)),
                  ),
                  focusedBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                    borderSide: const BorderSide(
                      color: Color(0xFF1A5D3A),
                      width: 1.5,
                    ),
                  ),
                ),
              ),

              const SizedBox(height: 16),

              // 4. صورة بعد الإصلاح
              Text(
                t('صورة بعد الإصلاح', 'Photo After Repair'),
                style: const TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.bold,
                  color: Color(0xFF1A2E22),
                ),
              ),
              const SizedBox(height: 8),
              InkWell(
                onTap: () =>
                    setState(() => _hasPhotoAttached = !_hasPhotoAttached),
                borderRadius: BorderRadius.circular(14),
                child: Container(
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: const Color(0xFFE5ECE8)),
                  ),
                  child: Row(
                    children: [
                      Container(
                        width: 60,
                        height: 60,
                        decoration: BoxDecoration(
                          color: const Color(0xFFE5ECE8),
                          borderRadius: BorderRadius.circular(10),
                          image: _hasPhotoAttached
                              ? const DecorationImage(
                                  image: NetworkImage(
                                    'https://picsum.photos/200/200?random=30',
                                  ),
                                  fit: BoxFit.cover,
                                )
                              : null,
                        ),
                        child: _hasPhotoAttached
                            ? null
                            : const Icon(
                                Icons.camera_alt_outlined,
                                color: Color(0xFF1A5D3A),
                              ),
                      ),
                      const SizedBox(width: 14),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              _hasPhotoAttached
                                  ? t(
                                      'تم إرفاق صورة بعد الإصلاح',
                                      'Photo after repair attached',
                                    )
                                  : t(
                                      'إرفاق صورة بعد الإصلاح',
                                      'Attach photo after repair',
                                    ),
                              style: const TextStyle(
                                fontSize: 13.5,
                                fontWeight: FontWeight.bold,
                                color: Color(0xFF1A5D3A),
                              ),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              t(
                                'اضغط للتغيير أو الإلغاء',
                                'Tap to change or remove',
                              ),
                              style: const TextStyle(
                                fontSize: 11.5,
                                color: Color(0xFF6B7C72),
                              ),
                            ),
                          ],
                        ),
                      ),
                      const Icon(
                        Icons.check_circle,
                        color: Color(0xFF15803D),
                        size: 22,
                      ),
                    ],
                  ),
                ),
              ),

              const SizedBox(height: 24),

              // زر إرسال للمعاينة
              Container(
                constraints: const BoxConstraints(minHeight: 52),
                child: ElevatedButton(
                  onPressed: () {
                    final note = _noteController.text.trim();
                    widget.onSubmittedForReview(
                      note,
                      _hasPhotoAttached ? 'attached' : null,
                    );
                  },
                  style: ElevatedButton.styleFrom(
                    backgroundColor: const Color(0xFF1A5D3A),
                    foregroundColor: Colors.white,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14),
                    ),
                  ),
                  child: Text(
                    t('إرسال للمعاينة', 'Submit for Audit'),
                    style: const TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildStepCircle(
    String stepNum,
    String label, {
    bool isDone = false,
    bool isCurrent = false,
  }) {
    return Column(
      children: [
        Container(
          width: 28,
          height: 28,
          decoration: BoxDecoration(
            color: isDone
                ? const Color(0xFF15803D)
                : isCurrent
                ? const Color(0xFF1A5D3A)
                : const Color(0xFFE5ECE8),
            shape: BoxShape.circle,
          ),
          child: Center(
            child: isDone
                ? const Icon(Icons.check, size: 16, color: Colors.white)
                : Text(
                    stepNum,
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.bold,
                      color: isCurrent ? Colors.white : const Color(0xFF6B7C72),
                    ),
                  ),
          ),
        ),
        const SizedBox(height: 4),
        Text(
          label,
          textAlign: TextAlign.center,
          style: TextStyle(
            fontSize: 9.5,
            fontWeight: isDone || isCurrent
                ? FontWeight.bold
                : FontWeight.normal,
            color: isDone || isCurrent
                ? const Color(0xFF1A2E22)
                : const Color(0xFF9CA3AF),
          ),
        ),
      ],
    );
  }

  Widget _buildStepLine({required bool isDone}) {
    return Expanded(
      child: Container(
        height: 2,
        margin: const EdgeInsets.only(top: 13),
        color: isDone ? const Color(0xFF15803D) : const Color(0xFFE5ECE8),
      ),
    );
  }
}

// --------------------------------------------------------------------------
// الشاشة 3: سجل المواد والمراجعة (Materials Audit Log Screen)
// --------------------------------------------------------------------------
class MaterialsAuditLogScreen extends StatelessWidget {
  final TaskMaterialRecord record;
  final bool isArabic;

  const MaterialsAuditLogScreen({
    super.key,
    required this.record,
    required this.isArabic,
  });

  String t(String ar, String en) => isArabic ? ar : en;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF4F7F5),
      appBar: AppBar(
        backgroundColor: const Color(0xFF1A5D3A),
        elevation: 0,
        centerTitle: true,
        leading: IconButton(
          icon: const Icon(
            Icons.arrow_back_ios_new_rounded,
            color: Colors.white,
            size: 20,
          ),
          onPressed: () =>
              Navigator.canPop(context) ? Navigator.pop(context) : null,
        ),
        title: Text(
          t('سجل المواد والمراجعة', 'Materials & Audit Log'),
          style: const TextStyle(
            color: Colors.white,
            fontSize: 18,
            fontWeight: FontWeight.bold,
          ),
        ),
      ),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(18.0),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // 1. تفاصيل المهمة
              Text(
                t('تفاصيل المهمة', 'Task Details'),
                style: const TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.bold,
                  color: Color(0xFF1A2E22),
                ),
              ),
              const SizedBox(height: 8),
              Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: const Color(0xFFE5ECE8)),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '${record.taskTitle} - ${record.location.split('-').first.trim()}',
                      style: const TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.bold,
                        color: Color(0xFF1A2E22),
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      '${t('تاريخ الإرسال:', 'Date Sent:')} ${record.dateSent}',
                      style: const TextStyle(
                        fontSize: 12.5,
                        color: Color(0xFF6B7C72),
                      ),
                    ),
                  ],
                ),
              ),

              const SizedBox(height: 18),

              // 2. ملخص المواد المستهلكة الموثقة
              Text(
                t(
                  'ملخص المواد المستهلكة الموثقة',
                  'Documented Consumed Materials Summary',
                ),
                style: const TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.bold,
                  color: Color(0xFF1A2E22),
                ),
              ),
              const SizedBox(height: 10),

              if (record.parts.isEmpty) ...[
                Container(
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: const Color(0xFFE5ECE8)),
                  ),
                  child: Text(
                    t('لم تستهلك أي قطع غيار', 'No parts consumed'),
                    style: const TextStyle(color: Color(0xFF6B7C72)),
                  ),
                ),
              ] else ...[
                Column(
                  children: record.parts.map((item) {
                    return Container(
                      margin: const EdgeInsets.only(bottom: 10),
                      padding: const EdgeInsets.all(14),
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(color: const Color(0xFFE5ECE8)),
                      ),
                      child: Row(
                        children: [
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  item.name,
                                  style: const TextStyle(
                                    fontSize: 14,
                                    fontWeight: FontWeight.bold,
                                    color: Color(0xFF1A2E22),
                                  ),
                                ),
                                const SizedBox(height: 4),
                                Text(
                                  t(
                                    'بانتظار مطابقة المشرف',
                                    'Pending Supervisor Audit',
                                  ),
                                  style: const TextStyle(
                                    fontSize: 11.5,
                                    color: Color(0xFFB45309),
                                    fontWeight: FontWeight.bold,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          Column(
                            crossAxisAlignment: CrossAxisAlignment.end,
                            children: [
                              Text(
                                '${t('الكمية:', 'Qty:')} ${item.quantity}',
                                style: const TextStyle(
                                  fontSize: 13,
                                  fontWeight: FontWeight.bold,
                                  color: Color(0xFF1A2E22),
                                ),
                              ),
                              const SizedBox(height: 4),
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 8,
                                  vertical: 2,
                                ),
                                decoration: BoxDecoration(
                                  color: const Color(0xFFDCFCE7),
                                  borderRadius: BorderRadius.circular(6),
                                ),
                                child: Text(
                                  t('موثق', 'Logged'),
                                  style: const TextStyle(
                                    fontSize: 11,
                                    fontWeight: FontWeight.bold,
                                    color: Color(0xFF15803D),
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                    );
                  }).toList(),
                ),
              ],

              const SizedBox(height: 20),

              // 3. ملاحظة الإشراف
              Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: const Color(0xFFFEF3C7),
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: const Color(0xFFFDE68A)),
                ),
                child: Row(
                  children: [
                    const Icon(
                      Icons.info_outline_rounded,
                      color: Color(0xFFB45309),
                      size: 22,
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        t(
                          'التقرير بانتظار مراجعة مشرف السلامة لمطابقة المواد والتأكد من جودة الإصلاح',
                          'Report awaiting Safety Supervisor review to audit materials and confirm quality.',
                        ),
                        style: const TextStyle(
                          fontSize: 12.5,
                          color: Color(0xFFB45309),
                          height: 1.35,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
