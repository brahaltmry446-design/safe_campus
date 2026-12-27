import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:geolocator/geolocator.dart';
import 'package:http/http.dart' as http;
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
  bool _isSending = false;
  String? _audioPath;
  String _mimeType = 'audio/mp4';
  Map<String, dynamic>? _lastResult;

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
    super.dispose();
  }

  String _formatDuration(int totalSec) {
    final m = (totalSec ~/ 60).toString().padLeft(2, '0');
    final s = (totalSec % 60).toString().padLeft(2, '0');
    return '$m:$s';
  }

  Future<void> _startRecording() async {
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

      var filePath = '';
      if (!kIsWeb) {
        final dir = await getTemporaryDirectory();
        filePath =
        '${dir.path}/sos_voice_${DateTime.now().millisecondsSinceEpoch}.m4a';
      }
      final aac = await _recorder.isEncoderSupported(AudioEncoder.aacLc);
      _mimeType = aac ? 'audio/mp4' : 'audio/webm';

      await _recorder.start(
        RecordConfig(
          encoder: aac ? AudioEncoder.aacLc : AudioEncoder.opus,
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
        _lastResult = null;
      });

      _timer = Timer.periodic(const Duration(seconds: 1), (_) {
        if (!mounted) return;
        setState(() => _seconds++);
      });
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(t('تعذر بدء التسجيل: $e', 'Failed to record: $e'))),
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
    } catch (e) {
      _timer?.cancel();
      if (!mounted) return;
      setState(() => _isRecording = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(t('تعذر إيقاف التسجيل: $e', 'Failed to stop: $e'))),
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

  Future<void> _sendSosReport() async {
    if (_audioPath == null || _isSending) return;
    final file = File(_audioPath!);
    if (!kIsWeb && !await file.exists()) {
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

    setState(() => _isSending = true);
    try {
      final pos = await _tryGetCurrentPosition();
      // على الويب المسار رابط blob داخل المتصفح.
      final response = kIsWeb
          ? await ApiService.sendVoiceSosBytes(
        bytes: (await http.get(Uri.parse(_audioPath!))).bodyBytes,
        fileName: _mimeType == 'audio/mp4'
            ? 'sos_audio.m4a'
            : 'sos_audio.webm',
        latitude: pos?.latitude,
        longitude: pos?.longitude,
        mimeType: _mimeType,
        bearerToken: widget.bearerToken,
      )
          : await ApiService.sendVoiceSos(
        audioFile: file,
        latitude: pos?.latitude,
        longitude: pos?.longitude,
        mimeType: _mimeType,
        bearerToken: widget.bearerToken,
      );

      final alert = response['alert'] is Map
          ? Map<String, dynamic>.from(response['alert'] as Map)
          : response;

      if (!mounted) return;
      setState(() => _lastResult = alert);

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          backgroundColor: _primaryGreen,
          content: Text(
            t(
              'تم إرسال البلاغ الصوتي وتحليله تلقائياً للمشرف.',
              'Voice SOS analyzed and sent to supervisor.',
            ),
          ),
        ),
      );

      await Future.delayed(const Duration(milliseconds: 900));
      if (!mounted) return;
      Navigator.of(context).pop(true);
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          backgroundColor: _emergencyRed,
          content: Text(
            t('فشل إرسال البلاغ: $e', 'Failed to send SOS: $e'),
          ),
        ),
      );
    } finally {
      if (mounted) setState(() => _isSending = false);
    }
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
                          'التصنيف يتم تلقائياً بالذكاء الاصطناعي',
                          'Automatic AI Triage',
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
                          'اذكري بوضوح: نوع الحالة الطارئة، المبنى/الطابق/الغرفة، ووصفاً مختصراً. لا يوجد اختيار يدوي للخطر.',
                          'State clearly: emergency type, building/floor/room, and a brief description. No manual category selection.',
                        ),
                        style: const TextStyle(color: _textMuted, fontSize: 13.5),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 28),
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
                            : hasAudio
                            ? t('التسجيل جاهز للإرسال', 'Recording ready')
                            : t('اضغطي لبدء التسجيل', 'Tap to start recording'),
                        style: TextStyle(
                          color: _isRecording ? _emergencyRed : _textMuted,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      const SizedBox(height: 20),
                      SizedBox(
                        width: 112,
                        height: 112,
                        child: FloatingActionButton(
                          onPressed: _isSending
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
                const SizedBox(height: 32),
                SizedBox(
                  height: 52,
                  child: ElevatedButton.icon(
                    onPressed: (hasAudio && !_isSending) ? _sendSosReport : null,
                    icon: _isSending
                        ? const SizedBox(
                      width: 20,
                      height: 20,
                      child: CircularProgressIndicator(
                        strokeWidth: 2.5,
                        color: Colors.white,
                      ),
                    )
                        : const Icon(Icons.send_rounded),
                    label: Text(
                      _isSending
                          ? t('جاري التحليل والإرسال...', 'Analyzing & Sending...')
                          : t('إرسال البلاغ الآن', 'Send SOS Now'),
                      style: const TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: _primaryGreen,
                      foregroundColor: Colors.white,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(14),
                      ),
                    ),
                  ),
                ),
                if (hasAudio) ...[
                  const SizedBox(height: 10),
                  TextButton.icon(
                    onPressed: _isSending ? null : _startRecording,
                    icon: const Icon(Icons.refresh_rounded),
                    label: Text(t('إعادة التسجيل', 'Record Again')),
                  ),
                ],
                if (_lastResult != null) ...[
                  const SizedBox(height: 16),
                  Container(
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(color: const Color(0xFFD1FAE5)),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          t('نتيجة التحليل:', 'Triage Result:'),
                          style: const TextStyle(fontWeight: FontWeight.bold),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          '${t('الفئة', 'Category')}: ${_lastResult!['category'] ?? _lastResult!['alertType'] ?? '-'}',
                        ),
                        if (_lastResult!['transcript'] != null)
                          Text(
                            '${t('النص', 'Transcript')}: ${_lastResult!['transcript']}',
                          ),
                      ],
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}