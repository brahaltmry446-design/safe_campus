import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart'
    show BuildContext, MaterialPageRoute, Navigator;
import 'package:flutter/services.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';

import '../widgets/pdf_preview_screen.dart';

class IncidentReportPdfService {
  static const PdfColor _brandGreen = PdfColor.fromInt(0xFF1A5D3A);
  static const PdfColor _softBg = PdfColor.fromInt(0xFFF4F7F5);
  static const PdfColor _borderColor = PdfColor.fromInt(0xFFD3E0D7);
  static const PdfColor _textDark = PdfColor.fromInt(0xFF1A2E22);
  static const PdfColor _textMuted = PdfColor.fromInt(0xFF5A6B61);

  static Future<pw.Font> _loadArabicFont() async {
    final fontData =
    await rootBundle.load('assets/fonts/NotoNaskhArabic-Regular.ttf');
    debugPrint('Arabic font bytes: ${fontData.lengthInBytes}');
    if (fontData.lengthInBytes == 0) {
      throw StateError('NotoNaskhArabic-Regular.ttf is empty');
    }
    return pw.Font.ttf(fontData);
  }

  // الإنجليزي لازم يُرسم من اليسار، وإلا تظهر حروفه معكوسة.
  static pw.TextDirection _dir(String value) =>
      RegExp(r'[\u0600-\u06FF]').hasMatch(value)
          ? pw.TextDirection.rtl
          : pw.TextDirection.ltr;

  /// أول صورة للبلاغ وأول صورة بعد الإصلاح من بيانات الخادم.
  static Map<String, String> photosOf(Map? report, Map? task) {
    String? first(Object? list) {
      if (list is! List) return null;
      for (final row in list.reversed) {
        final url = row is Map ? row['ImageURL']?.toString() : null;
        if (url != null && url.startsWith('http')) return url;
      }
      return null;
    }

    final before = first(report?['photos']);
    final after = first(task?['taskPhotos']);
    return {
      if (before != null) 'صورة البلاغ': before,
      if (after != null) 'صورة بعد الإصلاح': after,
    };
  }

  static String describeInspection(Map inspection) {
    String mark(Object? v) => v == true ? 'نعم' : 'لا';
    final decision = inspection['FinalDecision'] == 'Approved'
        ? 'معتمد'
        : 'مرفوض';
    final date = (inspection['InspectionDate'] ?? '').toString().split('T').first;
    final notes = (inspection['InspectionNotes'] ?? '').toString().trim();
    final rejection = (inspection['RejectionNotes'] ?? '').toString().trim();
    return [
      'قرار الفحص: $decision',
      if (date.isNotEmpty) 'تاريخ الفحص: $date',
      'الموقع آمن: ${mark(inspection['IsSiteSafe'])}',
      'تم الإصلاح بالكامل: ${mark(inspection['IsFullyRepaired'])}',
      'لا مخاطر متبقية: ${mark(inspection['NoRemainingHazards'])}',
      'الصور مطابقة: ${mark(inspection['PhotosMatch'])}',
      'تم التحقق من القطع: ${mark(inspection['PartsVerified'])}',
      if (notes.isNotEmpty) 'ملاحظات المشرف: $notes',
      if (rejection.isNotEmpty) 'سبب الرفض: $rejection',
    ].join('\n');
  }

  static String _sanitizeText(Object? value) {
    final raw = (value ?? '').toString().trim();
    if (raw.isEmpty) return '-';
    final clean = raw
        .replaceAll('\u2014', '-')
        .replaceAll('\u2013', '-')
        .replaceAll('\u2022', '-')
        .replaceAll(RegExp(r'[\u200e\u200f\u202a-\u202e\u0000-\u0009\u000b-\u001f]'), '');
    // مكتبة PDF تعكس الأقواس داخل النص العربي، فنستبدلها بشرطة.
    if (!RegExp(r'[\u0600-\u06FF]').hasMatch(clean)) return clean;
    return clean.replaceAllMapped(
      RegExp(r'\s*\(([^()]*)\)'),
          (m) => ' - ${m[1]}',
    );
  }

  /// "قاطع (x1)" تصبح "قاطع - العدد: 1".
  static String _partText(String part) => _sanitizeText(
    part.replaceFirstMapped(
      RegExp(r'\s*\(x?(\d+)\)\s*$'),
          (m) => ' - العدد: ${m[1]}',
    ),
  );

  static bool _isCodeOrId(String key, String value) {
    final k = key.toLowerCase();
    if (k.contains('رقم') || k.contains('id') || k.contains('code')) {
      return true;
    }
    return RegExp(r'^[#A-Za-z0-9\-_]+$').hasMatch(value.trim());
  }

  static pw.MemoryImage? _decodeSignatureImage(String? raw) {
    if (raw == null) return null;
    var clean = raw.trim();
    if (clean.isEmpty) return null;
    final commaIndex = clean.indexOf(',');
    if (clean.startsWith('data:image') && commaIndex != -1) {
      clean = clean.substring(commaIndex + 1);
    }
    try {
      final bytes = base64Decode(clean);
      if (bytes.isEmpty) return null;
      return pw.MemoryImage(bytes);
    } catch (_) {
      return null;
    }
  }

  static Future<void> exportReport({
    required BuildContext context,
    required String title,
    required Map<String, dynamic> summary,
    required List<Map<String, dynamic>> incidents,
    Map<String, String> photos = const {},
    String problemDescription = '',
    String inspectionSummary = '',
    String rootCause = '',
    String actionsTaken = '',
    String impactAssessment = '',
    String preventiveRecommendations = '',
    List<String> consumedParts = const [],
    String maintenanceNotes = '',
    String technicianName = 'فني الصيانة',
    String supervisorName = 'مشرف السلامة العامة',
    String? technicianSignatureBase64,
    String? supervisorSignatureBase64,
    String fileName = 'safe_campus_report.pdf',
  }) async {
    final arabicFont = await _loadArabicFont();
    final latinFallback = pw.Font.helvetica();
    final monoFallback = pw.Font.courier();
    final fallbacks = <pw.Font>[latinFallback, monoFallback];

    // صور البلاغ الفعلية: رابط Cloudinary أو base64. الصورة المتعذرة تُتخطى.
    final images = <String, pw.ImageProvider>{};
    for (final entry in photos.entries) {
      try {
        images[entry.key] = entry.value.startsWith('http')
            ? await networkImage(entry.value)
            .timeout(const Duration(seconds: 15))
            : pw.MemoryImage(base64Decode(entry.value));
      } catch (e) {
        debugPrint('PDF photo skipped: $e');
      }
    }

    final doc = pw.Document(
      theme: pw.ThemeData.withFont(
        base: arabicFont,
        bold: arabicFont,
        italic: arabicFont,
        boldItalic: arabicFont,
        fontFallback: fallbacks,
      ),
    );

    final baseStyle = pw.TextStyle(
      font: arabicFont,
      fontFallback: fallbacks,
      fontSize: 10,
      color: _textDark,
    );

    final boldStyle = pw.TextStyle(
      font: arabicFont,
      fontFallback: fallbacks,
      fontSize: 10.5,
      fontWeight: pw.FontWeight.bold,
      color: _textDark,
    );

    doc.addPage(
      pw.MultiPage(
        pageFormat: PdfPageFormat.a4,
        margin: const pw.EdgeInsets.all(24),
        textDirection: pw.TextDirection.rtl,
        header: (context) => pw.Container(
          padding: const pw.EdgeInsets.symmetric(horizontal: 14, vertical: 10),
          margin: const pw.EdgeInsets.only(bottom: 14),
          decoration: pw.BoxDecoration(
            color: _brandGreen,
            borderRadius: pw.BorderRadius.circular(8),
          ),
          child: pw.Row(
            mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
            children: [
              pw.Expanded(
                child: pw.Text(
                  _sanitizeText(title),
                  textDirection: pw.TextDirection.rtl,
                  style: pw.TextStyle(
                    font: arabicFont,
                    fontFallback: fallbacks,
                    fontSize: 14,
                    fontWeight: pw.FontWeight.bold,
                    color: PdfColors.white,
                  ),
                ),
              ),
              pw.SizedBox(width: 12),
              pw.Text(
                'Safe Campus',
                textDirection: pw.TextDirection.ltr,
                style: pw.TextStyle(
                  font: latinFallback,
                  fontFallback: fallbacks,
                  fontSize: 10,
                  color: PdfColors.white,
                ),
              ),
            ],
          ),
        ),
        footer: (context) => pw.Container(
          alignment: pw.Alignment.centerLeft,
          margin: const pw.EdgeInsets.only(top: 10),
          child: pw.Text(
            'صفحة ${context.pageNumber} من ${context.pagesCount}',
            textDirection: pw.TextDirection.rtl,
            style: pw.TextStyle(
              font: arabicFont,
              fontFallback: fallbacks,
              fontSize: 9,
              color: _textMuted,
            ),
          ),
        ),
        build: (context) {
          return <pw.Widget>[
            if (summary.isNotEmpty) ...[
              _buildSummaryTable(
                summary,
                baseStyle,
                boldStyle,
                arabicFont,
                monoFallback,
                fallbacks,
              ),
              pw.SizedBox(height: 14),
            ],
            if (incidents.isNotEmpty) ...[
              pw.Text(
                'ملخص البلاغ والحالة',
                textDirection: pw.TextDirection.rtl,
                style: pw.TextStyle(
                  font: arabicFont,
                  fontFallback: fallbacks,
                  fontSize: 12.5,
                  fontWeight: pw.FontWeight.bold,
                  color: _brandGreen,
                ),
              ),
              pw.SizedBox(height: 6),
              pw.Table(
                columnWidths: const {
                  0: pw.FlexColumnWidth(1.4),
                  1: pw.FlexColumnWidth(2.2),
                  2: pw.FlexColumnWidth(1.5),
                  3: pw.FlexColumnWidth(1.2),
                },
                border: pw.TableBorder.all(color: _borderColor, width: 0.8),
                children: [
                  for (final row in [
                    const ['التاريخ', 'الموقع', 'النوع', 'الحالة'],
                    for (final item in incidents)
                      [
                        _sanitizeText(item['date']),
                        _sanitizeText(item['location']),
                        _sanitizeText(item['category']),
                        _sanitizeText(item['status']),
                      ],
                  ].asMap().entries)
                    pw.TableRow(
                      decoration: row.key == 0
                          ? const pw.BoxDecoration(color: _brandGreen)
                          : null,
                      children: [
                        for (final cell in row.value)
                          pw.Padding(
                            padding: const pw.EdgeInsets.symmetric(
                              horizontal: 8,
                              vertical: 6,
                            ),
                            child: pw.Text(
                              cell,
                              textDirection: _dir(cell),
                              textAlign: pw.TextAlign.right,
                              style: row.key == 0
                                  ? boldStyle.copyWith(color: PdfColors.white)
                                  : baseStyle,
                            ),
                          ),
                      ],
                    ),
                ],
              ),
              pw.SizedBox(height: 14),
            ],
            ..._buildSection('وصف البلاغ', problemDescription, arabicFont, fallbacks),
            ..._buildSection('نتيجة الفحص الميداني', inspectionSummary, arabicFont, fallbacks),
            ..._buildSection('السبب الجذري للحادث', rootCause, arabicFont, fallbacks),
            ..._buildSection('ملخص الإجراءات المتخذة', actionsTaken, arabicFont, fallbacks),
            ..._buildSection('تقييم الأثر والضرر', impactAssessment, arabicFont, fallbacks),
            ..._buildSection('التوصيات الوقائية', preventiveRecommendations, arabicFont, fallbacks),
            if (consumedParts.isNotEmpty || maintenanceNotes.trim().isNotEmpty)
              pw.Container(
                width: double.infinity,
                padding: const pw.EdgeInsets.all(12),
                decoration: pw.BoxDecoration(
                  color: _softBg,
                  borderRadius: pw.BorderRadius.circular(8),
                  border: pw.Border.all(color: _borderColor),
                ),
                child: pw.Column(
                  crossAxisAlignment: pw.CrossAxisAlignment.start,
                  children: [
                    pw.Text(
                      'القطع والمواد المستهلكة الموثقة',
                      textDirection: pw.TextDirection.rtl,
                      style: pw.TextStyle(
                        font: arabicFont,
                        fontFallback: fallbacks,
                        fontSize: 12,
                        fontWeight: pw.FontWeight.bold,
                        color: _brandGreen,
                      ),
                    ),
                    pw.SizedBox(height: 6),
                    if (consumedParts.isEmpty)
                      pw.Text(
                        'لا توجد قطع مسجلة',
                        textDirection: pw.TextDirection.rtl,
                        style: baseStyle,
                      )
                    else
                      ...consumedParts.map(
                            (part) => pw.Padding(
                          padding: const pw.EdgeInsets.only(bottom: 3),
                          child: pw.Text(
                            '- ${_partText(part)}',
                            textDirection: pw.TextDirection.rtl,
                            style: baseStyle,
                          ),
                        ),
                      ),
                    if (maintenanceNotes.trim().isNotEmpty) ...[
                      pw.SizedBox(height: 6),
                      pw.Text(
                        'ملاحظات الصيانة: ${_sanitizeText(maintenanceNotes)}',
                        textDirection: pw.TextDirection.rtl,
                        style: pw.TextStyle(
                          font: arabicFont,
                          fontFallback: fallbacks,
                          fontSize: 9.8,
                          color: _textMuted,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            if (images.isNotEmpty) ...[
              pw.SizedBox(height: 10),
              pw.Wrap(
                spacing: 10,
                runSpacing: 10,
                children: [
                  for (final entry in images.entries)
                    pw.Column(
                      children: [
                        pw.Container(
                          width: 170,
                          height: 120,
                          decoration: pw.BoxDecoration(
                            border: pw.Border.all(color: _borderColor),
                          ),
                          child: pw.Image(entry.value, fit: pw.BoxFit.contain),
                        ),
                        pw.SizedBox(height: 3),
                        pw.Text(
                          entry.key,
                          textDirection: pw.TextDirection.rtl,
                          style: baseStyle,
                        ),
                      ],
                    ),
                ],
              ),
            ],
            pw.SizedBox(height: 16),
            _buildSignaturesSection(
              technicianName: technicianName,
              supervisorName: supervisorName,
              technicianSignatureBase64: technicianSignatureBase64,
              supervisorSignatureBase64: supervisorSignatureBase64,
              arabicFont: arabicFont,
              fallbacks: fallbacks,
            ),
          ];
        },
      ),
    );

    final bytes = await doc.save();
    if (!context.mounted) return;
    // لا ننتظر إغلاق شاشة العرض حتى تتوقف مؤشرات التحميل.
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => PdfPreviewScreen(bytes: bytes, fileName: fileName),
      ),
    );
  }

  static pw.Widget _buildSignaturesSection({
    required String technicianName,
    required String supervisorName,
    required String? technicianSignatureBase64,
    required String? supervisorSignatureBase64,
    required pw.Font arabicFont,
    required List<pw.Font> fallbacks,
  }) {
    final techImg = _decodeSignatureImage(technicianSignatureBase64);
    final supImg = _decodeSignatureImage(supervisorSignatureBase64);

    pw.Widget box(String role, String name, pw.MemoryImage? img, String? raw) {
      final hasTextFallback = img == null &&
          raw != null &&
          raw.trim().isNotEmpty &&
          !raw.trim().startsWith('data:');
      return pw.Expanded(
        child: pw.Container(
          padding: const pw.EdgeInsets.all(10),
          decoration: pw.BoxDecoration(
            color: PdfColors.white,
            borderRadius: pw.BorderRadius.circular(8),
            border: pw.Border.all(color: _borderColor),
          ),
          child: pw.Column(
            crossAxisAlignment: pw.CrossAxisAlignment.start,
            children: [
              pw.Text(
                role,
                textDirection: pw.TextDirection.rtl,
                style: pw.TextStyle(
                  font: arabicFont,
                  fontFallback: fallbacks,
                  fontSize: 11,
                  fontWeight: pw.FontWeight.bold,
                  color: _brandGreen,
                ),
              ),
              pw.SizedBox(height: 2),
              pw.Text(
                _sanitizeText(name),
                textDirection: pw.TextDirection.rtl,
                style: pw.TextStyle(
                  font: arabicFont,
                  fontFallback: fallbacks,
                  fontSize: 9.5,
                  color: _textMuted,
                ),
              ),
              pw.SizedBox(height: 8),
              pw.Container(
                height: 56,
                width: double.infinity,
                alignment: pw.Alignment.center,
                decoration: pw.BoxDecoration(
                  color: _softBg,
                  borderRadius: pw.BorderRadius.circular(6),
                  border: pw.Border.all(color: _borderColor, width: 0.7),
                ),
                child: img != null
                    ? pw.Image(img, fit: pw.BoxFit.contain)
                    : pw.Text(
                  hasTextFallback ? _sanitizeText(raw) : 'غير موقّع',
                  textDirection: pw.TextDirection.rtl,
                  style: pw.TextStyle(
                    font: arabicFont,
                    fontFallback: fallbacks,
                    fontSize: 10,
                    color: _textMuted,
                  ),
                ),
              ),
            ],
          ),
        ),
      );
    }

    return pw.Row(
      crossAxisAlignment: pw.CrossAxisAlignment.start,
      children: [
        box('توقيع الفني', technicianName, techImg, technicianSignatureBase64),
        pw.SizedBox(width: 12),
        box('توقيع المشرف', supervisorName, supImg, supervisorSignatureBase64),
      ],
    );
  }

  static pw.Widget _buildSummaryTable(
      Map<String, dynamic> summary,
      pw.TextStyle baseStyle,
      pw.TextStyle boldStyle,
      pw.Font arabicFont,
      pw.Font monoFallback,
      List<pw.Font> fallbacks,
      ) {
    final entries = summary.entries.toList();
    final rows = <pw.TableRow>[];

    for (var i = 0; i < entries.length; i += 2) {
      final first = entries[i];
      final second = (i + 1 < entries.length) ? entries[i + 1] : null;
      rows.add(
        pw.TableRow(
          children: [
            _summaryCell(
              first.key.toString(),
              first.value,
              baseStyle,
              boldStyle,
              arabicFont,
              monoFallback,
              fallbacks,
            ),
            if (second != null)
              _summaryCell(
                second.key.toString(),
                second.value,
                baseStyle,
                boldStyle,
                arabicFont,
                monoFallback,
                fallbacks,
              )
            else
              pw.SizedBox(),
          ],
        ),
      );
    }

    return pw.Container(
      width: double.infinity,
      padding: const pw.EdgeInsets.all(8),
      decoration: pw.BoxDecoration(
        color: _softBg,
        borderRadius: pw.BorderRadius.circular(8),
        border: pw.Border.all(color: _borderColor),
      ),
      child: pw.Table(
        columnWidths: const {
          0: pw.FlexColumnWidth(1),
          1: pw.FlexColumnWidth(1),
        },
        children: rows,
      ),
    );
  }

  static pw.Widget _summaryCell(
      String key,
      dynamic value,
      pw.TextStyle baseStyle,
      pw.TextStyle boldStyle,
      pw.Font arabicFont,
      pw.Font monoFallback,
      List<pw.Font> fallbacks,
      ) {
    final cleanVal = _sanitizeText(value);
    final isCode = _isCodeOrId(key, cleanVal);

    return pw.Container(
      margin: const pw.EdgeInsets.all(4),
      padding: const pw.EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: pw.BoxDecoration(
        color: PdfColors.white,
        borderRadius: pw.BorderRadius.circular(6),
        border: pw.Border.all(color: _borderColor),
      ),
      child: pw.Column(
        crossAxisAlignment: pw.CrossAxisAlignment.start,
        children: [
          pw.Text(
            _sanitizeText(key),
            textDirection: pw.TextDirection.rtl,
            style: boldStyle,
          ),
          pw.SizedBox(height: 2),
          pw.Text(
            cleanVal,
            textDirection: isCode ? pw.TextDirection.ltr : _dir(cleanVal),
            softWrap: true,
            style: isCode
                ? pw.TextStyle(
              font: monoFallback,
              fontFallback: fallbacks,
              fontSize: 8.5,
              color: _textDark,
            )
                : baseStyle,
          ),
        ],
      ),
    );
  }

  static List<pw.Widget> _buildSection(
      String label,
      String value,
      pw.Font arabicFont,
      List<pw.Font> fallbacks,
      ) {
    final trimmed = value.trim();
    if (trimmed.isEmpty) return const [];
    return [
      pw.Container(
        width: double.infinity,
        padding: const pw.EdgeInsets.all(10),
        margin: const pw.EdgeInsets.only(bottom: 10),
        decoration: pw.BoxDecoration(
          color: PdfColors.white,
          borderRadius: pw.BorderRadius.circular(8),
          border: pw.Border.all(color: _borderColor),
        ),
        child: pw.Column(
          crossAxisAlignment: pw.CrossAxisAlignment.start,
          children: [
            pw.Text(
              label,
              textDirection: pw.TextDirection.rtl,
              style: pw.TextStyle(
                font: arabicFont,
                fontFallback: fallbacks,
                fontSize: 11.5,
                fontWeight: pw.FontWeight.bold,
                color: _brandGreen,
              ),
            ),
            pw.SizedBox(height: 4),
            pw.Text(
              _sanitizeText(trimmed),
              textDirection: _dir(trimmed),
              style: pw.TextStyle(
                font: arabicFont,
                fontFallback: fallbacks,
                fontSize: 10,
                color: _textDark,
              ),
            ),
          ],
        ),
      ),
    ];
  }
}