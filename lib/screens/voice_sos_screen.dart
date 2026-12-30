import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:geolocator/geolocator.dart';
import 'package:path_provider/path_provider.dart';
import 'package:record/record.dart';

import '../services/api_service.dart';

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
  static const Color _bgLight = Color(0xFFF4F7F5);
  static const Color _textDark = Color(0xFF1A2E22);
  static const Color _textMuted = Color(0xFF6B7C72);

  late final AudioRecorder _recorder;
  Timer? _timer;
  int _seconds = 0;

  bool _isRecording = false;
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

  Future<void> _startRecording() async {
    try {
      final hasPermission = await _recorder.hasPermission();
      if (!hasPermission) {
        if (!mounted) return;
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

      await _discardDraftIfExists();

      final dir = await getTemporaryDirectory();
      final filePath =
          '${dir.path}/sos_voice_${DateTime.now().millisecondsSinceEpoch}.m4a';

      await _recorder.start(
        const RecordConfig(
          encoder: AudioEncoder.aacLc,
          bitRate: 128000,
          sampleRate: 44100,
        ),
        path: filePath,
      );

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
    }
  }

  Future<void> _stopRecording() async {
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

    try {
      final pos = await _tryGetCurrentPosition();
      final response = await ApiService.sendVoiceSos(
        audioFile: file,
        latitude: pos?.latitude,
        longitude: pos?.longitude,
        durationSec: _seconds,
        userConfirmed: false,
        mimeType: 'audio/mp4',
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
  Widget build(BuildContext context) {
    final hasAudio = !_isRecording && _audioPath != null;

    return Directionality(
      textDirection: _ar ? TextDirection.rtl : TextDirection.ltr,
      child: Scaffold(
        backgroundColor: _bgLight,
        appBar: AppBar(
          backgroundColor: _emergencyRed,
          foregroundColor: Colors.white,
          title: Text(
            t('تسجيل نداء طوارئ SOS', 'Voice SOS Recording'),
            style: const TextStyle(fontWeight: FontWeight.bold),
          ),
        ),
        body: SafeArea(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Container(
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(color: const Color(0xFFFECACA)),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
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
              ],
            ),
          ),
        ),
      ),
    );
  }
}
