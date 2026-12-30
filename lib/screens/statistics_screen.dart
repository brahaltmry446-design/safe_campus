import 'package:flutter/material.dart';
import '../services/incident_report_pdf_service.dart';
import '../widgets/campus_design.dart';

class StatisticsScreen extends StatefulWidget {
  final List<Map<String, dynamic>> incidents;
  final int pendingCount;
  final int resolvedCount;

  const StatisticsScreen({
    super.key,
    required this.incidents,
    this.pendingCount = 0,
    this.resolvedCount = 0,
  });

  @override
  State<StatisticsScreen> createState() => _StatisticsScreenState();
}

class _StatisticsScreenState extends State<StatisticsScreen> {
  bool _isExporting = false;

  Future<void> _exportPdf() async {
    if (_isExporting) return;
    setState(() => _isExporting = true);

    try {
      await IncidentReportPdfService.exportReport(
        context: context,
        title: 'تقرير إحصائيات البلاغات',
        summary: {
          'إجمالي البلاغات': widget.incidents.length,
          'قيد المعالجة': widget.pendingCount,
          'تم الحل': widget.resolvedCount,
        },
        incidents: widget.incidents,
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('تعذر تصدير التقرير: $e')),
      );
    } finally {
      if (mounted) {
        setState(() => _isExporting = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
        appBar: campusAppBar(context, title: 'إحصائيات البلاغات', isArabic: true),
        body: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(20),
                  child: Column(
                    children: [
                      const Text(
                        'عدد البلاغات الكلي',
                        style: TextStyle(fontSize: 16),
                      ),
                      const SizedBox(height: 8),
                      Text(
                        '${widget.incidents.length}',
                        style: const TextStyle(
                          fontSize: 36,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      const SizedBox(height: 12),
                      Text(
                        'قيد المعالجة: ${widget.pendingCount}  |  تم الحل: ${widget.resolvedCount}',
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 24),
              ElevatedButton.icon(
                onPressed: _isExporting ? null : _exportPdf,
                icon: _isExporting
                    ? const SizedBox(
                  width: 18,
                  height: 18,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
                    : const Icon(Icons.picture_as_pdf),
                label: Text(_isExporting ? 'جاري التصدير...' : 'تصدير التقرير PDF'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}