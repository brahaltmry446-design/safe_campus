import 'dart:async';
import 'dart:io';
import 'dart:math' as math;
import 'dart:ui' show FontFeature;

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:geolocator/geolocator.dart';
import 'package:http/http.dart' as http;
import 'package:path_provider/path_provider.dart';
import 'package:record/record.dart';

import '../services/api_service.dart';
import '../widgets/campus_design.dart';
import '../widgets/salamtak_motion.dart';

class VoiceSosScreen extends StatefulWidget {
  final bool isArabic;
  final String? bearerToken;

  const VoiceSosScreen({
    super.key,
    this.isArabic = true,
    this.bearerToken,
  });

  @override
  State<VoiceSosScreen> createState() => _VoiceSosScreenState();
}

class _VoiceSosScreenState extends State<VoiceSosScreen> {
  static const Color _primaryGreen = Color(0xFF1A5D3A);
  static const Color _emergencyRed = Color(0xFFDC2626);

  late final AudioRecorder _recorder;
  Timer? _timer;
  int _seconds = 0;

  bool _isRecording = false;
<<<<<<< HEAD
  bool _isAnalyzing = false;
  bool _isConfirming = false;
  bool _isConfirmedSent = false;

  String? _audioPath;
  Position? _lastPosition;
  Map<String, dynamic>? _analysisResult;

  final TextEditingController _transcriptCtrl = TextEditingController();
  final TextEditingController _categoryCtrl = TextEditingController();
  final TextEditingController _severityCtrl = TextEditingController();
  final TextEditingController _locationCtrl = TextEditingController();
  final TextEditingController _summaryCtrl = TextEditingController();
=======
  bool _isSending = false;
  bool _isChangingRecording = false;
  String? _audioPath;
  String _mimeType = 'audio/mp4';
  Map<String, dynamic>? _lastResult;
>>>>>>> main

  bool get _ar => widget.isArabic;
  String t(String ar, String en) => _ar ? ar : en;

  @override
  void initState() {
    super.initState();
    _recorder = AudioRecorder();
  }

  @override
  void dispose() {
    _timer?.cancel();
    if (_isRecording) {
      unawaited(_recorder.stop());
    }
    _recorder.dispose();
    _transcriptCtrl.dispose();
    _categoryCtrl.dispose();
    _severityCtrl.dispose();
    _locationCtrl.dispose();
    _summaryCtrl.dispose();
    super.dispose();
  }

<<<<<<< HEAD
  String _formatDuration(int totalSec) {
    final m = (totalSec ~/ 60).toString().padLeft(2, '0');
    final s = (totalSec % 60).toString().padLeft(2, '0');
    return '$m:$s';
  }

  void _clearReviewState() {
    _analysisResult = null;
    _isConfirmedSent = false;
    _transcriptCtrl.clear();
    _categoryCtrl.clear();
    _severityCtrl.clear();
    _locationCtrl.clear();
    _summaryCtrl.clear();
  }

  Future<void> _discardDraftIfExists() async {
    final reportId =
        (_analysisResult?['reportId'] ?? _analysisResult?['ReportID'] ?? '')
            .toString()
            .trim();
    if (reportId.isEmpty || _isConfirmedSent) return;
    try {
      await ApiService.deleteVoiceSosDraft(
        reportId: reportId,
        bearerToken: widget.bearerToken,
      );
    } catch (_) {}
  }

=======
>>>>>>> main
  Future<void> _startRecording() async {
    if (_isChangingRecording || _isRecording || _isSending) return;
    // المتصفح لا يسمح بالمايك إلا على https أو localhost.
    if (kIsWeb &&
        Uri.base.scheme != 'https' &&
        Uri.base.host != 'localhost' &&
        Uri.base.host != '127.0.0.1') {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            t(
              'المايك يحتاج فتح الموقع برابط يبدأ بـ https',
              'The microphone requires an https address',
            ),
          ),
        ),
      );
      return;
    }
    setState(() => _isChangingRecording = true);
    try {
      final hasPermission = await _recorder.hasPermission();
      if (!mounted) return;
      if (!hasPermission) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              t(
                'يرجى السماح بالوصول إلى الميكروفون لتسجيل البلاغ.',
                'Please grant microphone permission to record SOS.',
              ),
            ),
          ),
        );
        return;
      }

<<<<<<< HEAD
      await _discardDraftIfExists();

      final dir = await getTemporaryDirectory();
      final filePath =
          '${dir.path}/sos_voice_${DateTime.now().millisecondsSinceEpoch}.m4a';
=======
      var filePath = '';
      if (!kIsWeb) {
        final dir = await getTemporaryDirectory();
        filePath =
        '${dir.path}/sos_voice_${DateTime.now().millisecondsSinceEpoch}.m4a';
      }
      final aac = await _recorder.isEncoderSupported(AudioEncoder.aacLc);
      if (!mounted) return;
      _mimeType = aac ? 'audio/mp4' : 'audio/webm';
>>>>>>> main

      await _recorder.start(
        RecordConfig(
          encoder: aac ? AudioEncoder.aacLc : AudioEncoder.opus,
          bitRate: 128000,
          sampleRate: 44100,
        ),
        path: filePath,
      );

      if (!mounted) return;
      _timer?.cancel();
      setState(() {
        _isRecording = true;
        _seconds = 0;
        _audioPath = null;
        _lastPosition = null;
        _clearReviewState();
      });

      _timer = Timer.periodic(const Duration(seconds: 1), (_) {
        if (!mounted) return;
        setState(() => _seconds++);
      });
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(t('تعذر بدء التسجيل: $e', 'Failed to record: $e')),
        ),
      );
    } finally {
      if (mounted) setState(() => _isChangingRecording = false);
    }
  }

  Future<void> _stopRecording() async {
    if (_isChangingRecording || !_isRecording || _isSending) return;
    setState(() => _isChangingRecording = true);
    try {
      final path = await _recorder.stop();
      _timer?.cancel();
      if (!mounted) return;
      setState(() {
        _isRecording = false;
        _audioPath = path;
      });
      if (path != null) {
        await _analyzeVoiceSos();
      }
    } catch (e) {
      _timer?.cancel();
      if (!mounted) return;
      setState(() => _isRecording = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(t('تعذر إيقاف التسجيل: $e', 'Failed to stop: $e')),
        ),
      );
    } finally {
      if (mounted) setState(() => _isChangingRecording = false);
    }
  }

  Future<Position?> _tryGetCurrentPosition() async {
    try {
      final enabled = await Geolocator.isLocationServiceEnabled();
      if (!enabled) return null;

      var permission = await Geolocator.checkPermission();
      if (permission == LocationPermission.denied) {
        permission = await Geolocator.requestPermission();
      }
      if (permission == LocationPermission.denied ||
          permission == LocationPermission.deniedForever) {
        return null;
      }

      return await Geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(
          accuracy: LocationAccuracy.high,
          timeLimit: Duration(seconds: 6),
        ),
      );
    } catch (_) {
      return null;
    }
  }

<<<<<<< HEAD
  Future<void> _analyzeVoiceSos() async {
    if (_audioPath == null || _isAnalyzing) return;
    final file = File(_audioPath!);
    if (!await file.exists()) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            t('ملف التسجيل غير موجود، أعدي التسجيل.', 'Audio file missing.'),
          ),
        ),
      );
      return;
    }

    setState(() {
      _isAnalyzing = true;
      _isConfirmedSent = false;
    });

=======
  Future<void> _sendSosReport() async {
    if (_audioPath == null || _audioPath!.isEmpty || _isSending ||
        _isRecording || _isChangingRecording) return;
    // Do not construct dart:io File on the web; record returns a blob URL.
    setState(() => _isSending = true);
>>>>>>> main
    try {
      final file = kIsWeb ? null : File(_audioPath!);
      if (file != null && !await file.exists()) {
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              t('ملف التسجيل غير موجود، أعد التسجيل.', 'Audio file missing.'),
            ),
          ),
        );
        return;
      }
      final pos = await _tryGetCurrentPosition();
      if (!mounted) return;
      // على الويب المسار رابط blob داخل المتصفح.
      final response = kIsWeb
          ? await ApiService.sendVoiceSosBytes(
        bytes: (await http.get(Uri.parse(_audioPath!))).bodyBytes,
        fileName: _mimeType == 'audio/mp4'
            ? 'sos_audio.m4a'
            : 'sos_audio.webm',
        latitude: pos?.latitude,
        longitude: pos?.longitude,
<<<<<<< HEAD
        durationSec: _seconds,
        userConfirmed: false,
        mimeType: 'audio/mp4',
=======
        mimeType: _mimeType,
        bearerToken: widget.bearerToken,
      )
          : await ApiService.sendVoiceSos(
        audioFile: file!,
        latitude: pos?.latitude,
        longitude: pos?.longitude,
        mimeType: _mimeType,
>>>>>>> main
        bearerToken: widget.bearerToken,
      );

      final alert = response['alert'] is Map
          ? Map<String, dynamic>.from(response['alert'] as Map)
          : (response['data'] is Map
              ? Map<String, dynamic>.from(response['data'] as Map)
              : response);

      final rawTranscript = (alert['transcript'] ??
              alert['Transcript'] ??
              alert['text'] ??
              '')
          .toString()
          .trim();
      final category = (alert['category'] ??
              alert['alertType'] ??
              alert['CategoryName'] ??
              '')
          .toString();
      final severity =
          (alert['severity'] ?? alert['RiskLevel'] ?? alert['riskLevel'] ?? '')
              .toString();
      final location =
          (alert['location'] ?? alert['locationText'] ?? '').toString();
      final summary = (alert['summary'] ??
              alert['ProblemDescription'] ??
              rawTranscript)
          .toString();
      final transcript =
          rawTranscript.isNotEmpty ? rawTranscript : summary.trim();

      if (!mounted) return;
      setState(() {
        _lastPosition = pos;
        _analysisResult = alert;
        _transcriptCtrl.text = transcript;
        _categoryCtrl.text = category;
        _severityCtrl.text = severity;
        _locationCtrl.text = location;
        _summaryCtrl.text = summary;
      });
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          backgroundColor: _emergencyRed,
          content: Text(
            t('تعذر تحليل التسجيل: $e', 'Failed to analyze voice: $e'),
          ),
        ),
      );
    } finally {
      if (mounted) setState(() => _isAnalyzing = false);
    }
  }

  Future<void> _confirmAndSendToSupervisor() async {
    if (_audioPath == null || _analysisResult == null || _isConfirming) return;

    setState(() => _isConfirming = true);
    try {
      final confirmedTranscript = _transcriptCtrl.text.trim();
      final confirmedSummary = _summaryCtrl.text.trim().isNotEmpty
          ? _summaryCtrl.text.trim()
          : confirmedTranscript;

      final reportId =
          (_analysisResult?['reportId'] ?? _analysisResult?['ReportID'] ?? '')
              .toString()
              .trim();

      if (reportId.isNotEmpty) {
        await ApiService.confirmVoiceSos(
          reportId: reportId,
          category: _categoryCtrl.text,
          severity: _severityCtrl.text,
          location: _locationCtrl.text,
          summary: confirmedSummary.isNotEmpty
              ? confirmedSummary
              : confirmedTranscript,
          audioDurationSec: _seconds,
          bearerToken: widget.bearerToken,
        );
      } else {
        final file = File(_audioPath!);
        if (!await file.exists()) {
          throw Exception('Audio file missing.');
        }
        await ApiService.sendVoiceSos(
          audioFile: file,
          latitude: _lastPosition?.latitude,
          longitude: _lastPosition?.longitude,
          fallbackCategory: _categoryCtrl.text,
          durationSec: _seconds,
          userConfirmed: true,
          mimeType: 'audio/mp4',
          bearerToken: widget.bearerToken,
        );
      }

      if (!mounted) return;
      setState(() => _isConfirmedSent = true);

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          backgroundColor: _primaryGreen,
          content: Text(
            t(
              'تم تأكيد البيانات وحفظ التسجيل الصوتي وإرساله للمشرف.',
              'Confirmed, audio preserved, and sent to supervisor.',
            ),
          ),
        ),
      );

      await Future.delayed(const Duration(milliseconds: 700));
      if (!mounted) return;
      Navigator.of(context).pop(true);
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          backgroundColor: _emergencyRed,
          content: Text(
            t('فشل تأكيد الإرسال: $e', 'Confirmation failed: $e'),
          ),
        ),
      );
    } finally {
      if (mounted) setState(() => _isConfirming = false);
    }
  }

  Widget _buildConfirmationCard() {
    final res = _analysisResult!;
    final audioUrl = (res['audioUrl'] ?? res['AudioURL'] ?? '').toString();
    final confidence =
        res['aiConfidence'] ?? res['confidence'] ?? res['AiConfidence'];

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: const Color(0xFFBBF7D0)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              const Icon(Icons.fact_check_rounded, color: _primaryGreen),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  t(
                    'مراجعة البيانات المستخرجة قبل الإرسال للمشرف',
                    'Review Extracted Details Before Sending',
                  ),
                  style: const TextStyle(
                    fontWeight: FontWeight.bold,
                    color: _textDark,
                    fontSize: 15,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Text(
            t(
              'النص الذي تم سماعه من التسجيل (يمكنك تعديله):',
              'What was heard in your recording (editable):',
            ),
            style: const TextStyle(
              fontWeight: FontWeight.w700,
              color: _textDark,
              fontSize: 13,
            ),
          ),
          const SizedBox(height: 6),
          TextField(
            controller: _transcriptCtrl,
            maxLines: 3,
            decoration: InputDecoration(
              hintText: t(
                'إذا لم يظهر النص تلقائياً، اكتبي ما قلتيه للتأكيد...',
                'If transcript is empty, type what you said to confirm...',
              ),
              filled: true,
              fillColor: _bgLight,
              border: const OutlineInputBorder(),
              isDense: true,
            ),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _categoryCtrl,
            decoration: InputDecoration(
              labelText: t('نوع البلاغ / الفئة', 'Category'),
              border: const OutlineInputBorder(),
              isDense: true,
            ),
          ),
          const SizedBox(height: 10),
          TextField(
            controller: _severityCtrl,
            decoration: InputDecoration(
              labelText: t('درجة الخطورة', 'Severity'),
              border: const OutlineInputBorder(),
              isDense: true,
            ),
          ),
          const SizedBox(height: 10),
          TextField(
            controller: _locationCtrl,
            decoration: InputDecoration(
              labelText: t('الموقع (مبنى / طابق / غرفة)', 'Location'),
              border: const OutlineInputBorder(),
              isDense: true,
            ),
          ),
          const SizedBox(height: 10),
          TextField(
            controller: _summaryCtrl,
            maxLines: 2,
            decoration: InputDecoration(
              labelText: t('ملخص المشكلة', 'Summary'),
              border: const OutlineInputBorder(),
              isDense: true,
            ),
          ),
          const SizedBox(height: 10),
          Text(
            t(
              'التسجيل الصوتي: محفوظ للمشرف (${_formatDuration(_seconds)})${audioUrl.isNotEmpty ? ' • رابط الصوت متوفر' : ''}${confidence != null ? ' • دقة التحليل: $confidence' : ''}',
              'Audio preserved for supervisor (${_formatDuration(_seconds)})${confidence != null ? ' • Confidence: $confidence' : ''}',
            ),
            style: const TextStyle(color: _textMuted, fontSize: 12),
          ),
          const SizedBox(height: 16),
          Row(
            children: [
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: (_isConfirming || _isAnalyzing)
                      ? null
                      : _startRecording,
                  icon: const Icon(Icons.refresh_rounded),
                  label: Text(t('إعادة التسجيل', 'Record Again')),
                  style: OutlinedButton.styleFrom(
                    foregroundColor: _emergencyRed,
                    side: const BorderSide(color: _emergencyRed),
                    padding: const EdgeInsets.symmetric(vertical: 13),
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: ElevatedButton.icon(
                  onPressed: (_isConfirming || _isConfirmedSent)
                      ? null
                      : _confirmAndSendToSupervisor,
                  icon: _isConfirming
                      ? const SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: Colors.white,
                          ),
                        )
                      : const Icon(Icons.check_circle_rounded),
                  label: Text(
                    t('تأكيد وإرسال', 'Confirm & Send'),
                    style: const TextStyle(fontWeight: FontWeight.bold),
                  ),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: _primaryGreen,
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(vertical: 13),
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) => VoiceSosView(
    isArabic: _ar,
    seconds: _seconds,
    isRecording: _isRecording,
    isSending: _isSending,
    isChangingRecording: _isChangingRecording,
    hasAudio: !_isRecording && (_audioPath?.isNotEmpty ?? false),
    lastResult: _lastResult,
    onStart: _startRecording,
    onStop: _stopRecording,
    onSend: _sendSosReport,
  );
}

/// Presentation only: receives real recording and request state from the screen.
class VoiceSosView extends StatelessWidget {
  const VoiceSosView({
    super.key,
    required this.isArabic,
    required this.seconds,
    required this.isRecording,
    required this.isSending,
    required this.isChangingRecording,
    required this.hasAudio,
    required this.onStart,
    required this.onStop,
    required this.onSend,
    this.lastResult,
  });

  final bool isArabic, isRecording, isSending, isChangingRecording, hasAudio;
  final int seconds;
  final VoidCallback onStart, onStop, onSend;
  final Map<String, dynamic>? lastResult;
  static const _red = Color(0xFFDC111D);
  String t(String ar, String en) => isArabic ? ar : en;

  String get duration =>
      '${(seconds ~/ 60).toString().padLeft(2, '0')}:${(seconds % 60).toString().padLeft(2, '0')}';

  bool get busy => isSending || isChangingRecording;

  @override
  Widget build(BuildContext context) => Directionality(
    textDirection: isArabic ? TextDirection.rtl : TextDirection.ltr,
    child: Builder(builder: (context) => Scaffold(
      backgroundColor: campusBg,
      appBar: campusAppBar(
        context,
        title: t('تسجيل نداء طوارئ SOS', 'Voice SOS Recording'),
        isArabic: isArabic,
        illustrated: true,
      ),
      body: SafeArea(
        child: LayoutBuilder(builder: (context, constraints) {
          final gutter = (constraints.maxWidth -
                  constraints.maxWidth.clamp(0.0, 620.0)) / 2 + 12;
          return CampusPageScroll(
            padding: EdgeInsets.fromLTRB(gutter, 12, gutter, 18),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _triageNotice(),
                const SizedBox(height: 16),
                _recordingCard(),
                if (lastResult != null) ...[
                  const SizedBox(height: 12),
                  CampusCard(child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
<<<<<<< HEAD
                      Text(
                        t(
                          'التصنيف يتم تلقائياً بالذكاء الاصطناعي مع مراجعة قبل الإرسال',
                          'Automatic AI Triage with Pre-Send Review',
                        ),
                        style: const TextStyle(
                          fontWeight: FontWeight.bold,
                          color: _emergencyRed,
                          fontSize: 15,
                        ),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        t(
                          'سجّلي نوع الحالة والموقع والوصف، ثم راجعي البيانات الظاهرة وأكّدي الإرسال أو أعيدي التسجيل.',
                          'Record type, location, and description, then review and confirm or re-record.',
                        ),
                        style: const TextStyle(color: _textMuted, fontSize: 13.5),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 24),
                Center(
                  child: Column(
                    children: [
                      Text(
                        _formatDuration(_seconds),
                        style: const TextStyle(
                          fontSize: 38,
                          fontWeight: FontWeight.bold,
                          color: _textDark,
                        ),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        _isRecording
                            ? t('جاري التسجيل...', 'Recording...')
                            : _isAnalyzing
                                ? t('جاري تحليل الصوت...', 'Analyzing voice...')
                                : hasAudio
                                    ? t('راجعي البيانات أدناه', 'Review details below')
                                    : t('اضغطي لبدء التسجيل', 'Tap to start recording'),
                        style: TextStyle(
                          color: _isRecording ? _emergencyRed : _textMuted,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      const SizedBox(height: 18),
                      SizedBox(
                        width: 108,
                        height: 108,
                        child: FloatingActionButton(
                          onPressed: (_isAnalyzing || _isConfirming)
                              ? null
                              : (_isRecording ? _stopRecording : _startRecording),
                          backgroundColor:
                              _isRecording ? _textDark : _emergencyRed,
                          foregroundColor: Colors.white,
                          shape: const CircleBorder(),
                          child: Icon(
                            _isRecording ? Icons.stop_rounded : Icons.mic_rounded,
                            size: 46,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 24),
                if (_isAnalyzing)
                  const Center(
                    child: Padding(
                      padding: EdgeInsets.symmetric(vertical: 12),
                      child: CircularProgressIndicator(color: _primaryGreen),
                    ),
                  ),
                if (_analysisResult != null) _buildConfirmationCard(),
=======
                      Text(t('نتيجة التحليل:', 'Triage result:'),
                        style: const TextStyle(fontWeight: FontWeight.w800,
                          fontSize: 15, color: campusGreen)),
                      const SizedBox(height: 6),
                      Text('${t('الفئة', 'Category')}: ${lastResult!['category'] ?? lastResult!['alertType'] ?? '-'}'),
                      if (lastResult!['transcript'] != null)
                        Text('${t('النص', 'Transcript')}: ${lastResult!['transcript']}'),
                    ],
                  )),
                ],
>>>>>>> main
              ],
            ),
          );
        }),
      ),
    )),
  );

  Widget _triageNotice() => DecoratedBox(
    decoration: BoxDecoration(
      color: const Color(0xFFFFF7F7),
      border: Border.all(color: const Color(0xFFF0BFC2)),
      borderRadius: BorderRadius.circular(18),
      boxShadow: const [
        BoxShadow(color: Color(0x100B5032), offset: Offset(0, 3), blurRadius: 8),
      ],
    ),
    child: Padding(
      padding: const EdgeInsets.all(12),
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Container(
          padding: const EdgeInsets.all(10),
          decoration: BoxDecoration(
            color: const Color(0xFFFCE0E2),
            borderRadius: BorderRadius.circular(15),
          ),
          child: const Icon(Icons.emergency_rounded, size: 30, color: _red),
        ),
        const SizedBox(width: 10),
        Expanded(child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(t('التصنيف يتم تلقائياً بالذكاء الاصطناعي', 'Automatic AI triage'),
              style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w900,
                color: _red, height: 1.35)),
            const SizedBox(height: 6),
            Text(t(
              'اذكر بوضوح: نوع الحالة الطارئة، المبنى/الطابق/الغرفة، ووصفاً مختصراً. لا يوجد اختيار يدوي للخطر.',
              'State clearly: emergency type, building/floor/room, and a brief description. There is no manual category selection.',
            ), style: const TextStyle(color: campusDark, fontSize: 13, height: 1.45)),
          ],
        )),
      ]),
    ),
  );

  Widget _recordingCard() {
    final sendEnabled = hasAudio && !busy && !isRecording;
    final micLabel = isRecording ? t('إيقاف التسجيل', 'Stop recording')
        : t('بدء التسجيل', 'Start recording');
    final status = isSending ? t('جاري التحليل والإرسال...', 'Analyzing & sending...')
        : isChangingRecording ? t('جاري التجهيز...', 'Preparing...')
        : isRecording ? t('جاري التسجيل... اضغط للإيقاف', 'Recording... tap to stop')
        : hasAudio ? t('التسجيل جاهز للإرسال', 'Recording ready')
        : t('اضغط لبدء التسجيل', 'Tap to start recording');
    return CampusCard(
      padding: const EdgeInsets.fromLTRB(12, 22, 12, 16),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Center(child: DecoratedBox(
          decoration: BoxDecoration(
            color: isRecording ? const Color(0xFFFCE0E2) : const Color(0xFFD9EFE3),
            borderRadius: BorderRadius.circular(40),
          ),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 26, vertical: 8),
            child: Text(
              duration,
              key: const ValueKey('voice_sos_timer'),
              textDirection: TextDirection.ltr,
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 35, height: 1.14,
                color: isRecording ? _red : campusDark,
                fontWeight: FontWeight.w900,
                fontFeatures: const [FontFeature.tabularFigures()]),
            ),
          ),
        )),
        const SizedBox(height: 9),
        Text(status, textAlign: TextAlign.center,
          key: const ValueKey('voice_sos_status'),
          style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w700,
            color: isRecording ? _red : campusMuted, height: 1.4)),
        const SizedBox(height: 12),
        _SosMicControl(
          recording: isRecording,
          enabled: !busy,
          label: micLabel,
          onTap: isRecording ? onStop : onStart,
        ),
        const SizedBox(height: 16),
        SizedBox(
          width: double.infinity,
          child: ElevatedButton.icon(
            key: const ValueKey('voice_sos_send'),
            onPressed: sendEnabled ? onSend : null,
            icon: isSending
                ? const SizedBox.square(dimension: 18,
                    child: CircularProgressIndicator(strokeWidth: 2))
                : const Icon(Icons.send_rounded, size: 21),
            label: Text(
              isSending ? t('جاري التحليل والإرسال...', 'Analyzing & sending...')
                  : t('إرسال البلاغ الآن', 'Send SOS Now'),
              textAlign: TextAlign.center,
              style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w800),
            ),
            style: ElevatedButton.styleFrom(
              minimumSize: const Size(0, 49),
              padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 14),
              backgroundColor: campusGreen,
              foregroundColor: Colors.white,
              disabledBackgroundColor: const Color(0xFFD9DEDF),
              disabledForegroundColor: const Color(0xFF596762),
              elevation: 0,
              shape: const StadiumBorder(),
            ),
          ),
        ),
        if (hasAudio && !isRecording) ...[
          const SizedBox(height: 6),
          TextButton.icon(
            key: const ValueKey('voice_sos_retry'),
            onPressed: busy ? null : onStart,
            icon: const Icon(Icons.refresh_rounded),
            label: Text(t('إعادة التسجيل', 'Record again')),
          ),
        ],
      ]),
    );
  }
}
<<<<<<< HEAD
=======

/// Purely decorative waveform; it does not claim to show measured audio level.
/// Only the small CustomPaint repaints while currently recording.
class _SosMicControl extends StatefulWidget {
  const _SosMicControl({
    required this.recording, required this.enabled,
    required this.label, required this.onTap,
  });
  final bool recording, enabled;
  final String label;
  final VoidCallback onTap;

  @override
  State<_SosMicControl> createState() => _SosMicControlState();
}

class _SosMicControlState extends State<_SosMicControl>
    with SingleTickerProviderStateMixin {
  late final AnimationController _pulse = AnimationController(
    vsync: this, duration: const Duration(milliseconds: 1300),
  );
  bool _pressed = false;

  void _syncPulse() {
    final animate = widget.recording &&
        !MediaQuery.of(context).disableAnimations && TickerMode.of(context);
    if (animate) {
      if (!_pulse.isAnimating) _pulse.repeat();
    } else {
      _pulse.stop();
      if (_pulse.value != 0) _pulse.value = 0;
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _syncPulse();
  }

  @override
  void didUpdateWidget(covariant _SosMicControl oldWidget) {
    super.didUpdateWidget(oldWidget);
    _syncPulse();
  }

  @override
  void dispose() {
    _pulse.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      final diameter = (constraints.maxWidth * .34).clamp(90.0, 136.0).toDouble();
      final height = diameter + 48;
      return SizedBox(
        height: height,
        child: Stack(alignment: Alignment.center, children: [
          Positioned.fill(child: IgnorePointer(child: RepaintBoundary(
            child: CustomPaint(painter: _SosWavePainter(
              animation: _pulse, diameter: diameter, recording: widget.recording,
            )),
          ))),
          AnimatedScale(
            scale: _pressed && widget.enabled && !MediaQuery.of(context).disableAnimations
                ? .96 : 1,
            duration: salamtakMotionDuration(context, const Duration(milliseconds: 100)),
            child: Tooltip(
              message: widget.label,
              child: Semantics(
                label: widget.label, button: true, enabled: widget.enabled,
                child: SizedBox.square(
                  dimension: diameter,
                  child: Material(
                    color: Colors.transparent,
                    shape: const CircleBorder(),
                    clipBehavior: Clip.antiAlias,
                    child: Ink(
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        gradient: LinearGradient(
                          begin: Alignment.topLeft, end: Alignment.bottomRight,
                          colors: widget.enabled
                              ? const [Color(0xFFFF2530), Color(0xFFD9000F)]
                              : const [Color(0xFFC88C90), Color(0xFFA75D65)],
                        ),
                      ),
                      child: InkWell(
                        key: const ValueKey('voice_sos_mic'),
                        onTap: widget.enabled ? widget.onTap : null,
                        onHighlightChanged: (pressed) {
                          if (mounted) setState(() => _pressed = pressed);
                        },
                        customBorder: const CircleBorder(),
                        child: Center(child: Icon(
                          widget.recording ? Icons.stop_rounded : Icons.mic_rounded,
                          size: diameter * .48, color: Colors.white,
                        )),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ]),
      );
    },
  );
}

class _SosWavePainter extends CustomPainter {
  _SosWavePainter({
    required this.animation, required this.diameter, required this.recording,
  }) : super(repaint: animation);

  final Animation<double> animation;
  final double diameter;
  final bool recording;
  static const _bars = [5.0, 12.0, 18.0, 29.0, 40.0, 30.0, 17.0, 12.0, 6.0];

  @override
  void paint(Canvas canvas, Size size) {
    final center = size.center(Offset.zero);
    final radius = diameter / 2;
    final pulse = recording ? (.5 + .5 * math.sin(animation.value * math.pi * 2)) : 0.0;
    canvas.drawCircle(center, radius + 18 + pulse * 4,
      Paint()..color = const Color(0xFFFCE6E8));
    canvas.drawCircle(center, radius + 10 + pulse * 3,
      Paint()..color = const Color(0xFFF9CDD1));
    final side = (size.width - diameter - 50) / 2;
    if (side < 24) return;
    final gap = side / (_bars.length + 1);
    final paint = Paint()
      ..color = recording ? const Color(0xFFDA7A83) : const Color(0xFFBBDCCD)
      ..strokeCap = StrokeCap.round
      ..strokeWidth = math.min(4.0, gap * .58);
    for (var i = 0; i < _bars.length; i++) {
      final modulation = recording
          ? .8 + .2 * math.sin(animation.value * math.pi * 2 + i * .8)
          : 1.0;
      final half = _bars[i] * modulation / 2;
      final x = gap * (i + 1);
      canvas.drawLine(Offset(x, center.dy - half), Offset(x, center.dy + half), paint);
      final other = size.width - x;
      canvas.drawLine(Offset(other, center.dy - half), Offset(other, center.dy + half), paint);
    }
  }

  @override
  bool shouldRepaint(covariant _SosWavePainter oldDelegate) =>
      oldDelegate.diameter != diameter || oldDelegate.recording != recording ||
      oldDelegate.animation != animation;
}
>>>>>>> main
