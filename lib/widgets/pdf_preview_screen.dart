import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:printing/printing.dart';

import '../services/file_download.dart';

/// يعرض التقرير أولاً، والتنزيل اختياري من الزر.
class PdfPreviewScreen extends StatelessWidget {
  const PdfPreviewScreen({
    super.key,
    required this.bytes,
    required this.fileName,
  });

  final Uint8List bytes;
  final String fileName;

  static const Color _green = Color(0xFF1A5D3A);

  Future<void> _download(BuildContext context) async {
    try {
      await downloadFile(bytes, fileName);
    } catch (e) {
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('تعذر تنزيل الملف: $e')),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
        backgroundColor: const Color(0xFFF4F7F5),
        appBar: AppBar(
          backgroundColor: _green,
          foregroundColor: Colors.white,
          title: const Text('عرض التقرير'),
        ),
        body: PdfPreview(
          // نسخة جديدة كل مرة لأن عارض الويب يستهلك المصفوفة.
          build: (_) => Uint8List.fromList(bytes),
          useActions: false,
        ),
        bottomNavigationBar: SafeArea(
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: SizedBox(
              height: 52,
              child: ElevatedButton.icon(
                onPressed: () => _download(context),
                icon: const Icon(Icons.download_rounded),
                label: const Text(
                  'تنزيل PDF',
                  style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
                ),
                style: ElevatedButton.styleFrom(
                  backgroundColor: _green,
                  foregroundColor: Colors.white,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}