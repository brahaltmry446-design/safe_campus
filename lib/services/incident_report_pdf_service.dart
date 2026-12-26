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
    final fontData = await rootBundle.load('assets/fonts/Cairo-Regular.ttf');
    final arabicFont = pw.Font.ttf(fontData);

    final doc = pw.Document(
      theme: pw.ThemeData.withFont(
        base: arabicFont,
        bold: arabicFont,
        italic: arabicFont,
        boldItalic: arabicFont,
      ),
    );

    final baseStyle = pw.TextStyle(
      font: arabicFont,
      fontSize: 10.5,
      color: _textDark,
    );

    final boldStyle = pw.TextStyle(
      font: arabicFont,
      fontSize: 11,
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
              pw.Text(
                title,
                textDirection: pw.TextDirection.rtl,
                style: pw.TextStyle(
                  font: arabicFont,
                  fontSize: 15,
                  fontWeight: pw.FontWeight.bold,
                  color: PdfColors.white,
                ),
              ),
              pw.Text(
                'Safe Campus',
                textDirection: pw.TextDirection.ltr,
                style: pw.TextStyle(
                  font: arabicFont,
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
              fontSize: 9,
              color: _textMuted,
            ),
          ),
        ),
        build: (context) {
          final widgets = <pw.Widget>[
            // بطاقات الملخص
            if (summary.isNotEmpty)
              pw.Container(
                width: double.infinity,
                padding: const pw.EdgeInsets.all(12),
                decoration: pw.BoxDecoration(
                  color: _softBg,
                  borderRadius: pw.BorderRadius.circular(8),
                  border: pw.Border.all(color: _borderColor),
                ),
                child: pw.Wrap(
                  direction: pw.Axis.horizontal,
                  spacing: 10,
                  runSpacing: 8,
                  children: summary.entries.map((e) {
                    final key = e.key.toString();
                    final val = (e.value ?? '—').toString();
                    return pw.Container(
                      padding: const pw.EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 6,
                      ),
                      decoration: pw.BoxDecoration(
                        color: PdfColors.white,
                        borderRadius: pw.BorderRadius.circular(6),
                        border: pw.Border.all(color: _borderColor),
                      ),
                      child: pw.RichText(
                        textDirection: pw.TextDirection.rtl,
                        text: pw.TextSpan(
                          children: [
                            pw.TextSpan(text: '$key: ', style: boldStyle),
                            pw.TextSpan(text: val, style: baseStyle),
                          ],
                        ),
                      ),
                    );
                  }).toList(),
                ),
              ),

            pw.SizedBox(height: 14),

            // جدول البلاغات / الحالة
            if (incidents.isNotEmpty) ...[
              pw.Text(
                'ملخص البلاغ والحالة',
                textDirection: pw.TextDirection.rtl,
                style: pw.TextStyle(
                  font: arabicFont,
                  fontSize: 12.5,
                  fontWeight: pw.FontWeight.bold,
                  color: _brandGreen,
                ),
              ),
              pw.SizedBox(height: 6),
              pw.TableHelper.fromTextArray(
                headers: const ['الحالة', 'النوع', 'الموقع', 'التاريخ'],
                headerStyle: pw.TextStyle(
                  font: arabicFont,
                  fontSize: 10.5,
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
                    (item['status'] ?? '').toString(),
                    (item['category'] ?? '').toString(),
                    (item['location'] ?? '').toString(),
                    (item['date'] ?? '').toString(),
                  ],
                )
                    .toList(),
              ),
              pw.SizedBox(height: 14),
            ],

            // التفاصيل الفنية للتقرير
            ..._buildSection('السبب الجذري للحادث', rootCause, arabicFont),
            ..._buildSection(
              'ملخص الإجراءات المتخذة',
              actionsTaken,
              arabicFont,
            ),
            ..._buildSection(
              'تقييم الأثر والضرر',
              impactAssessment,
              arabicFont,
            ),
            ..._buildSection(
              'التوصيات الوقائية',
              preventiveRecommendations,
              arabicFont,
            ),

            // القطع المستهلكة وملاحظات الصيانة
            if (consumedParts.isNotEmpty || maintenanceNotes.trim().isNotEmpty) ...[
              pw.SizedBox(height: 4),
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
                            '• $part',
                            textDirection: pw.TextDirection.rtl,
                            style: baseStyle,
                          ),
                        ),
                      ),
                    if (maintenanceNotes.trim().isNotEmpty) ...[
                      pw.SizedBox(height: 6),
                      pw.Text(
                        'ملاحظات الصيانة: ${maintenanceNotes.trim()}',
                        textDirection: pw.TextDirection.rtl,
                        style: pw.TextStyle(
                          font: arabicFont,
                          fontSize: 9.8,
                          color: _textMuted,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ],
          ];

          return widgets;
        },
      ),
    );

    await Printing.layoutPdf(
      onLayout: (format) async => doc.save(),
      name: fileName,
    );
  }

  static List<pw.Widget> _buildSection(
      String label,
      String value,
      pw.Font arabicFont,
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
                fontSize: 11.5,
                fontWeight: pw.FontWeight.bold,
                color: _brandGreen,
              ),
            ),
            pw.SizedBox(height: 4),
            pw.Text(
              trimmed,
              textDirection: pw.TextDirection.rtl,
              style: pw.TextStyle(
                font: arabicFont,
                fontSize: 10.2,
                color: _textDark,
              ),
            ),
          ],
        ),
      ),
    ];
  }
}