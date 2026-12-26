import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';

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

  static String _sanitizeText(Object? value) {
    final raw = (value ?? '').toString().trim();
    if (raw.isEmpty) return '-';
    return raw
        .replaceAll('\u2014', '-') // —
        .replaceAll('\u2013', '-') // –
        .replaceAll('\u2022', '-') // •
        .replaceAll(RegExp(r'[\u200e\u200f\u202a-\u202e\u0000-\u001f]'), '');
  }

  static bool _isCodeOrId(String key, String value) {
    final k = key.toLowerCase();
    if (k.contains('رقم') || k.contains('id') || k.contains('code')) {
      return true;
    }
    return RegExp(r'^[#A-Za-z0-9\-_]+$').hasMatch(value.trim());
  }

  static Future<void> exportReport({
    required String title,
    required Map<String, dynamic> summary,
    required List<Map<String, dynamic>> incidents,
    String rootCause = '',
    String actionsTaken = '',
    String impactAssessment = '',
    String preventiveRecommendations = '',
    List<String> consumedParts = const [],
    String maintenanceNotes = '',
    String fileName = 'safe_campus_report.pdf',
  }) async {
    final arabicFont = await _loadArabicFont();
    final latinFallback = pw.Font.helvetica();
    final monoFallback = pw.Font.courier();
    final fallbacks = <pw.Font>[latinFallback, monoFallback];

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
              pw.TableHelper.fromTextArray(
                headers: const ['التاريخ', 'الموقع', 'النوع', 'الحالة'],
                columnWidths: const {
                  0: pw.FlexColumnWidth(1.4),
                  1: pw.FlexColumnWidth(2.2),
                  2: pw.FlexColumnWidth(1.5),
                  3: pw.FlexColumnWidth(1.2),
                },
                headerStyle: pw.TextStyle(
                  font: arabicFont,
                  fontFallback: fallbacks,
                  fontSize: 10,
                  fontWeight: pw.FontWeight.bold,
                  color: PdfColors.white,
                ),
                headerDecoration: const pw.BoxDecoration(color: _brandGreen),
                cellStyle: baseStyle,
                cellAlignment: pw.Alignment.centerRight,
                headerAlignment: pw.Alignment.centerRight,
                cellPadding: const pw.EdgeInsets.symmetric(
                  horizontal: 8,
                  vertical: 6,
                ),
                border: pw.TableBorder.all(color: _borderColor, width: 0.8),
                data: incidents
                    .map(
                      (item) => [
                    _sanitizeText(item['date']),
                    _sanitizeText(item['location']),
                    _sanitizeText(item['category']),
                    _sanitizeText(item['status']),
                  ],
                )
                    .toList(),
              ),
              pw.SizedBox(height: 14),
            ],
            ..._buildSection(
              'السبب الجذري للحادث',
              rootCause,
              arabicFont,
              fallbacks,
            ),
            ..._buildSection(
              'ملخص الإجراءات المتخذة',
              actionsTaken,
              arabicFont,
              fallbacks,
            ),
            ..._buildSection(
              'تقييم الأثر والضرر',
              impactAssessment,
              arabicFont,
              fallbacks,
            ),
            ..._buildSection(
              'التوصيات الوقائية',
              preventiveRecommendations,
              arabicFont,
              fallbacks,
            ),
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
                            '- ${_sanitizeText(part)}',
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
          ];
        },
      ),
    );

    await Printing.layoutPdf(
      onLayout: (format) async => doc.save(),
      name: fileName,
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
            textDirection: isCode ? pw.TextDirection.ltr : pw.TextDirection.rtl,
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
              textDirection: pw.TextDirection.rtl,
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