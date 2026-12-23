import 'package:flutter/material.dart';
import 'package:geolocator/geolocator.dart';

import 'location_service.dart';
import 'services/api_service.dart';
import 'widgets/camera_capture_box.dart';

class CreateReportScreen extends StatefulWidget {
  final String categoryName;
  final IconData categoryIcon;
  final Color categoryColor;
  final bool isArabic;
  final int? categoryId;
  final String? studentId;

  const CreateReportScreen({
    super.key,
    required this.categoryName,
    required this.categoryIcon,
    required this.categoryColor,
    this.isArabic = true,
    this.studentId,
    this.categoryId,
  });

  @override
  State<CreateReportScreen> createState() => _CreateReportScreenState();
}

class _CreateReportScreenState extends State<CreateReportScreen> {
  static const FontWeight boldFontWeight = FontWeight.bold;
  static const Color _primaryGreen = Color(0xFF1A5D3A);
  static const Color _softGreenTint = Color(0xFFEAF3ED);
  static const Color _backgroundLight = Color(0xFFF4F7F5);
  static const Color _textDark = Color(0xFF1A2E22);
  static const Color _textMuted = Color(0xFF6B7C72);
  static const Color _borderColor = Color(0xFFE2E9E4);

  static const String _otherBuildingValue = '__other_building__';

  final GlobalKey<FormState> _formKey = GlobalKey<FormState>();
  final TextEditingController _descriptionController = TextEditingController();
  final TextEditingController _otherBuildingController =
      TextEditingController();
  final TextEditingController _locationDetailsController =
      TextEditingController();
  final TextEditingController _phoneController = TextEditingController();

  final LocationService _locationService = LocationService();

  double? _latitude;
  double? _longitude;
  Position? _currentPosition;
  bool _isFetchingLocation = false;

  String? _selectedBuilding;
  int? _locationId;
  List<Map<String, dynamic>> _locations = [];
  bool _loadingLocations = false;
  String? _locationError;

  String _severity = 'medium';
  Object? _reportImage;
  bool _isSubmitting = false;

  @override
  void initState() {
    super.initState();
    if (ApiService.usesCatalog) _loadLocations();
  }

  Future<void> _loadLocations() async {
    setState(() {
      _loadingLocations = true;
      _locationError = null;
      _locationId = null;
    });
    try {
      final rows = await ApiService.getLocations();
      if (!mounted) return;
      _locations = rows
          .where((r) => int.tryParse(r['LocationID'].toString()) != null)
          .toList();
      if (_locations.isEmpty) {
        _locationError = t(
          'لا توجد مواقع مسجلة. اطلب من المشرف إضافة موقع.',
          'Ask a supervisor to add a location.',
        );
      }
    } catch (_) {
      _locationError = t(
        'تعذر جلب المواقع من الخادم.',
        'Locations unavailable.',
      );
    } finally {
      if (mounted) setState(() => _loadingLocations = false);
    }
  }

  String _label(Map<String, dynamic> r) => [
    r['BuildingName'],
    r['FloorLevel'],
    r['RoomOrDetails'],
  ].where((v) => v != null && v.toString().trim().isNotEmpty).join(' · ');

  String t(String ar, String en) => widget.isArabic ? ar : en;

  @override
  void dispose() {
    _descriptionController.dispose();
    _otherBuildingController.dispose();
    _locationDetailsController.dispose();
    _phoneController.dispose();
    super.dispose();
  }

  Future<void> _fetchCurrentLocation() async {
    setState(() => _isFetchingLocation = true);
    try {
      final position = await _locationService.getCurrentLocation();
      if (!mounted) return;
      setState(() {
        _currentPosition = position;
        _latitude = position.latitude;
        _longitude = position.longitude;
      });
    } catch (e) {
      if (!mounted) return;
      final errorMessage = e.toString().replaceFirst('Exception: ', '');
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(errorMessage)));
    } finally {
      if (mounted) setState(() => _isFetchingLocation = false);
    }
  }

  String _mapRiskLevel(String severity) {
    switch (severity) {
      case 'low':
        return 'Low';
      case 'high':
        return 'High';
      case 'medium':
      default:
        return 'Medium';
    }
  }

  Future<void> _submitReport() async {
    if (_isSubmitting ||
        _loadingLocations ||
        !_formKey.currentState!.validate()) {
      return;
    }

    setState(() => _isSubmitting = true);

    try {
      final locationText = _locationDetailsController.text.trim();
      final parts = locationText.split('-');
      final floorLevel = parts.isNotEmpty ? parts.first.trim() : locationText;
      final roomOrDetails = parts.length > 1
          ? parts.sublist(1).join('-').trim()
          : locationText;

      final description = _descriptionController.text.trim();
      final phone = _phoneController.text.trim();
      final baseDescription = phone.isNotEmpty
          ? '$description (هاتف: $phone)'
          : description;

      final fullDescription = ApiService.usesCatalog && locationText.isNotEmpty
          ? '$baseDescription (تفاصيل الموقع: $locationText)'
          : baseDescription;

      Map<String, dynamic>? selectedLocation;
      if (_locationId != null) {
        for (final r in _locations) {
          if (r['LocationID'].toString() == _locationId.toString()) {
            selectedLocation = r;
            break;
          }
        }
      }

      final buildingValue = ApiService.usesCatalog
          ? (selectedLocation?['BuildingName']?.toString() ??
                _selectedBuilding ??
                '')
          : (_selectedBuilding == _otherBuildingValue
                ? _otherBuildingController.text.trim()
                : (_selectedBuilding ?? ''));

      await ApiService.createReport(
        locationId: _locationId,
        categoryId: widget.categoryId,
        studentId: widget.studentId,
        buildingName: buildingValue,
        floorLevel: floorLevel.isEmpty ? 'غير محدد' : floorLevel,
        roomOrDetails: roomOrDetails.isEmpty ? 'موقع عام' : roomOrDetails,
        categoryName: widget.categoryName,
        problemDescription: fullDescription,
        riskLevel: _mapRiskLevel(_severity),
        isEmergency: _severity == 'high',
        latitude: _latitude ?? 0.0,
        longitude: _longitude ?? 0.0,
        imageUrls: const [],
      );

      if (!mounted) return;
      setState(() => _isSubmitting = false);

      showDialog(
        context: context,
        barrierDismissible: false,
        builder: (ctx) => Directionality(
          textDirection: widget.isArabic
              ? TextDirection.rtl
              : TextDirection.ltr,
          child: AlertDialog(
            scrollable: true,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(18),
            ),
            content: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  padding: const EdgeInsets.all(16),
                  decoration: const BoxDecoration(
                    color: Color(0xFFDCFCE7),
                    shape: BoxShape.circle,
                  ),
                  child: const Icon(
                    Icons.check_circle_rounded,
                    color: Color(0xFF15803D),
                    size: 48,
                  ),
                ),
                const SizedBox(height: 16),
                Text(
                  t('تم إرسال البلاغ بنجاح!', 'Report Submitted Successfully!'),
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    fontSize: 18,
                    fontWeight: boldFontWeight,
                    color: _textDark,
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  t(
                    'تم حفظ بلاغك في قاعدة البيانات وسيتم مراجعته من قبل فريق الصيانة.',
                    'Your report has been saved and will be reviewed by maintenance.',
                  ),
                  textAlign: TextAlign.center,
                  style: const TextStyle(fontSize: 13, color: _textMuted),
                ),
                if (_reportImage != null) ...[
                  const SizedBox(height: 10),
                  Text(
                    t(
                      'ملاحظة: تم اختيار صورة محلياً (سيتم ربط رفع الصور لاحقاً).',
                      'Note: A photo was selected locally (upload will be wired later).',
                    ),
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                      color: Color(0xFF15803D),
                    ),
                  ),
                ],
                const SizedBox(height: 20),
                Container(
                  width: double.infinity,
                  constraints: const BoxConstraints(minHeight: 46),
                  child: ElevatedButton(
                    onPressed: () {
                      Navigator.of(ctx).popUntil((route) => route.isFirst);
                    },
                    style: ElevatedButton.styleFrom(
                      backgroundColor: _primaryGreen,
                      foregroundColor: Colors.white,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                    ),
                    child: Text(
                      t('العودة للرئيسية', 'Back to Home'),
                      style: const TextStyle(fontWeight: FontWeight.bold),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      );
    } catch (e) {
      if (!mounted) return;
      setState(() => _isSubmitting = false);
      final errorMessage = e.toString().replaceFirst('Exception: ', '');
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            t(
              'فشل إرسال البلاغ: $errorMessage',
              'Failed to submit: $errorMessage',
            ),
          ),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final List<String> buildings = widget.isArabic
        ? [
            'كلية تكنولوجيا المعلومات',
            'كلية الهندسة',
            'كلية العلوم',
            'المكتبة الرئيسية',
            'عمادة شؤون الطلبة',
            'الساحات الخارجية',
          ]
        : [
            'IT Faculty',
            'Engineering Faculty',
            'Science Faculty',
            'Main Library',
            'Student Affairs',
            'Outdoor Areas',
          ];

    return Directionality(
      textDirection: widget.isArabic ? TextDirection.rtl : TextDirection.ltr,
      child: Scaffold(
        backgroundColor: _backgroundLight,
        appBar: AppBar(
          backgroundColor: _primaryGreen,
          elevation: 0,
          centerTitle: true,
          leading: IconButton(
            icon: const Icon(
              Icons.arrow_back_ios_new_rounded,
              color: Colors.white,
              size: 20,
            ),
            onPressed: () => Navigator.pop(context),
          ),
          title: Text(
            t('إنشاء بلاغ جديد', 'Create New Report'),
            style: const TextStyle(
              color: Colors.white,
              fontSize: 18,
              fontWeight: FontWeight.bold,
            ),
          ),
        ),
        body: SafeArea(
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(18, 18, 18, 28),
            child: Form(
              key: _formKey,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  _buildCategoryHeader(),
                  const SizedBox(height: 16),
                  _buildSectionCard(
                    title: t(
                      'بيانات الموقع والبلاغ',
                      'Location & Report Details',
                    ),
                    children: [
                      if (ApiService.usesCatalog) ...[
                        Text(
                          t(
                            'الموقع المسجل (المبنى، الطابق، القاعة)',
                            'Campus location',
                          ),
                          style: _labelStyle(),
                        ),
                        const SizedBox(height: 6),
                        if (_loadingLocations) const LinearProgressIndicator(),
                        if (_locationError != null)
                          TextButton(
                            onPressed: _loadLocations,
                            child: Text(
                              '$_locationError ${t("إعادة المحاولة", "Retry")}',
                            ),
                          ),
                        DropdownButtonFormField<int>(
                          isExpanded: true,
                          itemHeight: null,
                          decoration: _inputDecoration(),
                          items: [
                            for (final r in _locations)
                              DropdownMenuItem<int>(
                                value: int.parse(r['LocationID'].toString()),
                                child: Text(
                                  _label(r),
                                  maxLines: 2,
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                          ],
                          onChanged: _isSubmitting
                              ? null
                              : (v) => setState(() => _locationId = v),
                          validator: (v) => v == null
                              ? t('اختر الموقع من القائمة', 'Select a location')
                              : null,
                        ),
                      ] else ...[
                        Text(
                          t('المبنى / الكلية', 'Building / Faculty'),
                          style: _labelStyle(),
                        ),
                        const SizedBox(height: 6),
                        DropdownButtonFormField<String>(
                          value: _selectedBuilding,
                          decoration: _inputDecoration(),
                          isExpanded: true,
                          itemHeight: null,
                          items: [
                            for (final building in buildings)
                              DropdownMenuItem<String>(
                                value: building,
                                child: Text(
                                  building,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                            DropdownMenuItem<String>(
                              value: _otherBuildingValue,
                              child: Text(t('أخرى', 'Other')),
                            ),
                          ],
                          onChanged: _isSubmitting
                              ? null
                              : (val) =>
                                    setState(() => _selectedBuilding = val),
                          validator: (val) => val == null
                              ? t(
                                  'يرجى اختيار المبنى',
                                  'Please select a building',
                                )
                              : null,
                        ),
                        if (_selectedBuilding == _otherBuildingValue) ...[
                          const SizedBox(height: 14),
                          Text(
                            t('اسم المبنى الآخر', 'Other building name'),
                            style: _labelStyle(),
                          ),
                          const SizedBox(height: 6),
                          TextFormField(
                            controller: _otherBuildingController,
                            enabled: !_isSubmitting,
                            decoration: _inputDecoration(),
                            maxLength: 150,
                            validator: (val) {
                              final name = val?.trim() ?? '';
                              if (name.isEmpty) {
                                return t(
                                  'يرجى إدخال اسم المبنى',
                                  'Enter the building name',
                                );
                              }
                              if (name.length > 150) {
                                return t(
                                  'اسم المبنى طويل جداً',
                                  'Building name is too long',
                                );
                              }
                              return null;
                            },
                          ),
                        ],
                      ],
                      const SizedBox(height: 14),
                      Text(
                        ApiService.usesCatalog
                            ? t(
                                'تفاصيل موقع إضافية (اختياري)',
                                'Additional details (optional)',
                              )
                            : t(
                                'تفاصيل الموقع (الطابق / رقم القاعة)',
                                'Location Details (Floor / Room)',
                              ),
                        style: _labelStyle(),
                      ),
                      const SizedBox(height: 6),
                      TextFormField(
                        controller: _locationDetailsController,
                        decoration: _inputDecoration(),
                        validator: (val) =>
                            !ApiService.usesCatalog &&
                                (val == null || val.trim().isEmpty)
                            ? t(
                                'يرجى تحديد الموقع بدقة',
                                'Please specify location',
                              )
                            : null,
                      ),
                      const SizedBox(height: 12),
                      _buildLocationPickerCard(),
                      const SizedBox(height: 12),
                      MiniLocationMapCard(
                        position: _currentPosition,
                        isArabic: widget.isArabic,
                      ),
                    ],
                  ),
                  const SizedBox(height: 16),
                  _buildSectionCard(
                    title: t('التفاصيل والخطورة', 'Severity & Description'),
                    children: [
                      Text(
                        t('درجة الخطورة', 'Severity Level'),
                        style: _labelStyle(),
                      ),
                      const SizedBox(height: 8),
                      Row(
                        children: [
                          _buildSeverityChip(
                            'low',
                            t('منخفضة', 'Low'),
                            const Color(0xFF15803D),
                          ),
                          const SizedBox(width: 8),
                          _buildSeverityChip(
                            'medium',
                            t('متوسطة', 'Medium'),
                            const Color(0xFFD97706),
                          ),
                          const SizedBox(width: 8),
                          _buildSeverityChip(
                            'high',
                            t('عالية', 'High'),
                            const Color(0xFFDC2626),
                          ),
                        ],
                      ),
                      const SizedBox(height: 14),
                      Text(
                        t('وصف المشكلة', 'Description'),
                        style: _labelStyle(),
                      ),
                      const SizedBox(height: 6),
                      TextFormField(
                        controller: _descriptionController,
                        maxLines: 3,
                        decoration: _inputDecoration(),
                        validator: (val) => (val == null || val.trim().isEmpty)
                            ? t(
                                'يرجى كتابة وصف مختصر',
                                'Please add a description',
                              )
                            : null,
                      ),
                      const SizedBox(height: 14),
                      Text(
                        t(
                          'رقم الهاتف للتواصل (اختياري)',
                          'Contact Phone (Optional)',
                        ),
                        style: _labelStyle(),
                      ),
                      const SizedBox(height: 6),
                      TextFormField(
                        controller: _phoneController,
                        keyboardType: TextInputType.phone,
                        decoration: _inputDecoration(),
                      ),
                    ],
                  ),
                  const SizedBox(height: 16),
                  _buildSectionCard(
                    title: t(
                      'إرفاق صورة (اختياري)',
                      'Photo Attachment (Optional)',
                    ),
                    children: [
                      CameraCaptureBox(
                        onImagePicked: (file) {
                          setState(() => _reportImage = file);
                        },
                      ),
                    ],
                  ),
                  const SizedBox(height: 22),
                  Container(
                    constraints: const BoxConstraints(minHeight: 52),
                    child: ElevatedButton.icon(
                      onPressed: _isSubmitting ? null : _submitReport,
                      style: ElevatedButton.styleFrom(
                        backgroundColor: _primaryGreen,
                        foregroundColor: Colors.white,
                        elevation: 0,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(14),
                        ),
                      ),
                      icon: _isSubmitting
                          ? const SizedBox(
                              height: 20,
                              width: 20,
                              child: CircularProgressIndicator(
                                color: Colors.white,
                                strokeWidth: 2.2,
                              ),
                            )
                          : const Icon(Icons.send_rounded, size: 19),
                      label: Text(
                        _isSubmitting
                            ? t('جاري الإرسال...', 'Submitting...')
                            : t('إرسال البلاغ', 'Submit Report'),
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
        ),
      ),
    );
  }

  Widget _buildSectionCard({
    required String title,
    required List<Widget> children,
  }) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: _borderColor),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            title,
            style: const TextStyle(
              fontSize: 15,
              fontWeight: FontWeight.bold,
              color: _primaryGreen,
            ),
          ),
          const SizedBox(height: 12),
          ...children,
        ],
      ),
    );
  }

  Widget _buildCategoryHeader() {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: _borderColor),
      ),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: widget.categoryColor.withValues(alpha: 0.12),
              shape: BoxShape.circle,
            ),
            child: Icon(
              widget.categoryIcon,
              color: widget.categoryColor,
              size: 24,
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  t('نوع الخطر المختار', 'Selected Hazard Category'),
                  style: const TextStyle(fontSize: 12, color: _textMuted),
                ),
                Text(
                  widget.categoryName,
                  style: const TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.bold,
                    color: _textDark,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildLocationPickerCard() {
    final bool hasCoordinates = _latitude != null && _longitude != null;

    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: hasCoordinates ? _softGreenTint : _backgroundLight,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: hasCoordinates ? _primaryGreen : _borderColor,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          OutlinedButton.icon(
            onPressed: _isFetchingLocation ? null : _fetchCurrentLocation,
            icon: _isFetchingLocation
                ? const SizedBox(
                    width: 16,
                    height: 16,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: _primaryGreen,
                    ),
                  )
                : const Icon(Icons.my_location_rounded, color: _primaryGreen),
            label: Text(
              _isFetchingLocation
                  ? t('جاري تحديد الموقع...', 'Fetching location...')
                  : hasCoordinates
                  ? t(
                      'تحديث الموقع الحالي (GPS)',
                      'Update Current Location (GPS)',
                    )
                  : t('تحديد موقعي الحالي (GPS)', 'Use Current Location (GPS)'),
              style: const TextStyle(
                color: _primaryGreen,
                fontWeight: FontWeight.bold,
              ),
            ),
            style: OutlinedButton.styleFrom(
              backgroundColor: Colors.white,
              padding: const EdgeInsets.symmetric(vertical: 12),
              side: const BorderSide(color: _primaryGreen),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(10),
              ),
            ),
          ),
          if (hasCoordinates) ...[
            const SizedBox(height: 8),
            Text(
              t(
                'الإحداثيات الملتقطة: ${_latitude!.toStringAsFixed(6)}, ${_longitude!.toStringAsFixed(6)}',
                'Captured Coordinates: ${_latitude!.toStringAsFixed(6)}, ${_longitude!.toStringAsFixed(6)}',
              ),
              style: const TextStyle(
                fontSize: 12,
                color: Color(0xFF15803D),
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
        ],
      ),
    );
  }

  TextStyle _labelStyle() => const TextStyle(
    fontSize: 13.5,
    fontWeight: FontWeight.bold,
    color: _textDark,
  );

  InputDecoration _inputDecoration() {
    return InputDecoration(
      filled: true,
      fillColor: _backgroundLight,
      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: const BorderSide(color: _borderColor),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: const BorderSide(color: _borderColor),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: const BorderSide(color: _primaryGreen, width: 1.5),
      ),
    );
  }

  Widget _buildSeverityChip(String value, String label, Color color) {
    final bool isSelected = _severity == value;
    return Expanded(
      child: GestureDetector(
        onTap: () => setState(() => _severity = value),
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 11),
          decoration: BoxDecoration(
            color: isSelected
                ? color.withValues(alpha: 0.14)
                : _backgroundLight,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(
              color: isSelected ? color : _borderColor,
              width: isSelected ? 1.8 : 1,
            ),
          ),
          child: Text(
            label,
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.bold,
              color: isSelected ? color : _textMuted,
            ),
          ),
        ),
      ),
    );
  }
}
