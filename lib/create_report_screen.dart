import 'package:flutter/material.dart';
import 'package:geolocator/geolocator.dart';

import 'location_service.dart';
import 'services/api_service.dart';
import 'widgets/camera_capture_box.dart';
import 'widgets/campus_design.dart';
import 'widgets/salamtak_motion.dart';

import 'package:image_picker/image_picker.dart' show XFile;

class CreateReportScreen extends StatefulWidget {
  final String categoryName;
  final IconData categoryIcon;
  final Color categoryColor;
  final bool isArabic;
  final int? categoryId;
  final String? studentId;
  final String? previousReportId;
  final int? initialLocationId;

  const CreateReportScreen({
    super.key,
    required this.categoryName,
    required this.categoryIcon,
    required this.categoryColor,
    this.isArabic = true,
    this.studentId,
    this.categoryId,
    this.previousReportId,
    this.initialLocationId,
  });

  @override
  State<CreateReportScreen> createState() => _CreateReportScreenState();
}

class _CreateReportScreenState extends State<CreateReportScreen> {
  static const FontWeight boldFontWeight = FontWeight.bold;
  static const Color _primaryGreen = campusGreen;
  static const Color _softGreenTint = Color(0xFFEAF3ED);
  static const Color _backgroundLight = campusBg;
  static const Color _textDark = Color(0xFF1A2E22);
  static const Color _textMuted = Color(0xFF6B7C72);
  static const Color _borderColor = Color(0xFFE2E9E4);

  static const String _otherBuildingValue = '__other_building__';

  final GlobalKey<FormState> _formKey = GlobalKey<FormState>();
  final TextEditingController _descriptionController = TextEditingController();
  final TextEditingController _otherBuildingController =
      TextEditingController();
  final TextEditingController _floorController = TextEditingController();
  final TextEditingController _roomController = TextEditingController();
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
    // Never reuse an old report GPS location or photo.
    if (ApiService.usesCatalog) _loadLocations();
  }

  Future<void> _loadLocations() async {
    if (_loadingLocations || _isSubmitting) return;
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
      if (widget.initialLocationId != null &&
          _locations.any(
            (r) =>
                r['LocationID'].toString() ==
                widget.initialLocationId.toString(),
          )) {
        _locationId = widget.initialLocationId;
      }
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

  String _label(Map<String, dynamic> r) => r['BuildingName']?.toString() ?? '';

  String t(String ar, String en) => widget.isArabic ? ar : en;

  @override
  void dispose() {
    _descriptionController.dispose();
    _otherBuildingController.dispose();
    _floorController.dispose();
    _roomController.dispose();
    _phoneController.dispose();
    super.dispose();
  }

  Future<void> _fetchCurrentLocation() async {
    if (_isFetchingLocation || _isSubmitting) return;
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

    if (_latitude == null || _longitude == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            t(
              'يرجى تحديد موقعك الحالي باستخدام GPS قبل إرسال البلاغ.',
              'Please capture your current GPS location before submitting.',
            ),
          ),
        ),
      );
      return;
    }

    setState(() => _isSubmitting = true);

    try {
      final floorLevel = _floorController.text.trim();
      final roomOrDetails = _roomController.text.trim();

      final description = _descriptionController.text.trim();
      final phone = _phoneController.text.trim();
      final baseDescription = phone.isNotEmpty
          ? '$description (هاتف: $phone)'
          : description;

      final previousId = widget.previousReportId?.trim();
      final fullDescription = previousId == null || previousId.isEmpty
          ? baseDescription
          : '$baseDescription (${t('تكرار البلاغ', 'Previous report')}: $previousId)';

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

      final List<String> imageUrls = [];

      if (_reportImage != null) {
        final imageUrl = await ApiService.uploadImage(_reportImage as XFile);
        imageUrls.add(imageUrl);
      }

      final result = await ApiService.createReport(
        locationId: _locationId,
        categoryId: widget.categoryId,
        studentId: widget.studentId,
        buildingName: buildingValue,
        floorLevel: floorLevel,
        roomOrDetails: roomOrDetails,
        categoryName: widget.categoryName,
        problemDescription: fullDescription,
        riskLevel: _mapRiskLevel(_severity),
        isEmergency: _severity == 'high',
        latitude: _latitude!,
        longitude: _longitude!,
        imageUrls: imageUrls,
      );

      final grouped = result is Map && result['isGroupedDuplicate'] == true;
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
                  grouped
                      ? t(
                          'تم حفظ بلاغك وربطه ببلاغ قائم عن نفس المشكلة. يمكنك متابعة حالة الإصلاح من بلاغاتي.',
                          'Your submission was saved and linked to an existing report about the same issue. Follow its repair in My Reports.',
                        )
                      : t(
                          'تم حفظ بلاغك في قاعدة البيانات وسيتم مراجعته من قبل فريق الصيانة.',
                          'Your report has been saved and will be reviewed by maintenance.',
                        ),
                  textAlign: TextAlign.center,
                  style: const TextStyle(fontSize: 13, color: _textMuted),
                ),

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
        appBar: campusAppBar(
          context,
          title: t('إنشاء بلاغ جديد', 'Create New Report'),
          subtitle: t('معاً لجامعة أكثر أماناً', 'Together for a safer campus'),
          isArabic: widget.isArabic,
          illustrated: true,
        ),
        body: SafeArea(
          bottom: false,
          child: CampusPageScroll(
            padding: const EdgeInsets.fromLTRB(13, 9, 13, 16),
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 620),
                child: Form(
                  key: _formKey,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      _buildCategoryHeader(),
                      if (widget.previousReportId != null) ...[
                        const SizedBox(height: 12),
                        CampusCard(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              CampusSectionTitle(
                                title: t('بلاغ متكرر', 'Recurring hazard'),
                                icon: Icons.history_rounded,
                              ),
                              const SizedBox(height: 6),
                              Text(
                                '${t('البلاغ السابق', 'Previous report')}: ${widget.previousReportId}',
                                style: const TextStyle(
                                  fontWeight: FontWeight.w700,
                                  color: campusDark,
                                ),
                              ),
                              const SizedBox(height: 4),
                              Text(
                                t(
                                  'تحقق من الموقع وأدخل وصف الحالة الحالية وحدد GPS من جديد.',
                                  'Confirm the location, describe the current issue and capture GPS again.',
                                ),
                                style: const TextStyle(
                                  color: campusMuted,
                                  fontSize: 12,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                      const SizedBox(height: 12),
                      _buildSectionCard(
                        icon: Icons.location_on_rounded,
                        title: t(
                          'بيانات الموقع والبلاغ',
                          'Location & Report Details',
                        ),
                        children: [
                          if (ApiService.usesCatalog) ...[
                            Text(
                              t('المبنى أو المكان', 'Building or Location'),
                              style: _labelStyle(),
                            ),
                            const SizedBox(height: 6),
                            if (_loadingLocations)
                              const LinearProgressIndicator(),
                            if (_locationError != null)
                              TextButton(
                                onPressed: _loadingLocations || _isSubmitting
                                    ? null
                                    : _loadLocations,
                                child: Text(
                                  '$_locationError ${t("إعادة المحاولة", "Retry")}',
                                ),
                              ),
                            DropdownButtonFormField<int>(
                              key: ValueKey(_loadingLocations),
                              isExpanded: true,
                              itemHeight: null,
                              decoration: _inputDecoration(),
                              items: [
                                for (final r in _locations)
                                  DropdownMenuItem<int>(
                                    value: int.parse(
                                      r['LocationID'].toString(),
                                    ),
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
                                  ? t(
                                      'اختر الموقع من القائمة',
                                      'Select a location',
                                    )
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

                          Text(t('الطابق', 'Floor'), style: _labelStyle()),
                          const SizedBox(height: 6),
                          TextFormField(
                            controller: _floorController,
                            enabled: !_isSubmitting,
                            decoration: _inputDecoration(
                              icon: Icons.layers_outlined,
                            ),
                            validator: (val) {
                              if (!ApiService.usesCatalog &&
                                  (val == null || val.trim().isEmpty) &&
                                  _roomController.text.trim().isEmpty) {
                                return t(
                                  'يرجى تحديد الطابق أو رقم القاعة',
                                  'Please specify the floor or room number',
                                );
                              }
                              return null;
                            },
                          ),

                          const SizedBox(height: 14),

                          Text(
                            t('رقم القاعة / المختبر', 'Room / Lab Number'),
                            style: _labelStyle(),
                          ),
                          const SizedBox(height: 6),
                          TextFormField(
                            controller: _roomController,
                            enabled: !_isSubmitting,
                            decoration: _inputDecoration(
                              icon: Icons.meeting_room_outlined,
                            ),
                          ),
                          const SizedBox(height: 12),
                          _buildLocationPickerCard(),
                        ],
                      ),
                      const SizedBox(height: 12),
                      MiniLocationMapCard(
                        position: _currentPosition,
                        isArabic: widget.isArabic,
                      ),
                      const SizedBox(height: 12),
                      _buildSectionCard(
                        icon: Icons.health_and_safety_outlined,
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
                            enabled: !_isSubmitting,
                            maxLines: 3,
                            decoration: _inputDecoration(),
                            validator: (val) =>
                                (val == null || val.trim().isEmpty)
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
                            enabled: !_isSubmitting,
                            keyboardType: TextInputType.phone,
                            decoration: _inputDecoration(),
                          ),
                        ],
                      ),
                      const SizedBox(height: 16),
                      _buildSectionCard(
                        icon: Icons.camera_alt_outlined,
                        title: t(
                          'إرفاق صورة (اختياري)',
                          'Photo Attachment (Optional)',
                        ),
                        children: [
                          IgnorePointer(
                            ignoring: _isSubmitting,
                            child: CameraCaptureBox(
                              onImagePicked: (file) {
                                if (mounted)
                                  setState(() => _reportImage = file);
                              },
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 18),
                      CampusAction(
                        label: _isSubmitting
                            ? t('جاري الإرسال...', 'Submitting...')
                            : t('إرسال البلاغ', 'Submit Report'),
                        busy: _isSubmitting,
                        onPressed:
                            _isSubmitting ||
                                _loadingLocations ||
                                _isFetchingLocation
                            ? null
                            : _submitReport,
                        icon: Icons.send_rounded,
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildSectionCard({
    required String title,
    required IconData icon,
    required List<Widget> children,
  }) => CampusCard(
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        CampusSectionTitle(title: title, icon: icon, color: campusDark),
        const SizedBox(height: 13),
        ...children,
      ],
    ),
  );

  Widget _buildCategoryHeader() {
    return CampusCard(
      padding: const EdgeInsets.all(14),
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

    return CampusCard(
      padding: const EdgeInsets.all(0),
      color: hasCoordinates ? _softGreenTint : Colors.white,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          OutlinedButton.icon(
            onPressed: _isFetchingLocation || _isSubmitting
                ? null
                : _fetchCurrentLocation,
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
            Padding(
              padding: const EdgeInsets.all(9),
              child: Text(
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

  InputDecoration _inputDecoration({IconData? icon}) {
    return InputDecoration(
      filled: true,
      prefixIcon: icon == null ? null : Icon(icon, color: campusGreen),
      fillColor: const Color(0xFFF0F6F2),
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
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          borderRadius: BorderRadius.circular(12),
          onTap: _isSubmitting ? null : () => setState(() => _severity = value),
          child: AnimatedContainer(
            duration: salamtakMotionDuration(
              context,
              const Duration(milliseconds: 150),
            ),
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
      ),
    );
  }
}
