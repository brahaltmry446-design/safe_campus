import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

import '../services/session.dart';
import '../widgets/campus_design.dart';
import '../widgets/pdf_preview_screen.dart';

const _gold = Color(0xFFB8860B);
const _goldTint = Color(0xFFFFF6DC);

class RewardLevel {
  const RewardLevel(this.points, this.medal, this.ar, this.en);
  final int points;
  final String medal, ar, en;
}

const rewardLevels = [
  RewardLevel(10, '🥉', 'مبادر', 'Initiator'),
  RewardLevel(50, '🥈', 'حارس السلامة', 'Safety Guardian'),
  RewardLevel(150, '🥇', 'سفير السلامة', 'Safety Ambassador'),
];

RewardLevel? levelFor(int points) {
  RewardLevel? current;
  for (final level in rewardLevels) {
    if (points >= level.points) current = level;
  }
  return current;
}

RewardLevel? nextLevelFor(int points) {
  for (final level in rewardLevels) {
    if (points < level.points) return level;
  }
  return null;
}

int _number(Object? value) => value is num ? value.toInt() : 0;

Future<Map<String, dynamic>> _loadRewards() async {
  final response = await api.request('GET', '/rewards');
  return Map<String, dynamic>.from(response as Map);
}

Widget _progress(int points, bool arabic) {
  final next = nextLevelFor(points);
  return Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      ClipRRect(
        borderRadius: BorderRadius.circular(8),
        child: LinearProgressIndicator(
          value: next == null ? 1 : points / next.points,
          minHeight: 8,
          color: _gold,
          backgroundColor: campusBorder,
        ),
      ),
      const SizedBox(height: 6),
      Text(
        next == null
            ? (arabic ? 'وصلت إلى أعلى مستوى 🎉' : 'Top level reached 🎉')
            : arabic
                ? 'بقي ${next.points - points} نقطة للوصول إلى «${next.ar}»'
                : '${next.points - points} points to "${next.en}"',
        style: const TextStyle(fontSize: 12, color: campusMuted),
      ),
    ],
  );
}

/// بطاقة «نقاطي» في الصفحة الرئيسية.
class RewardsCard extends StatefulWidget {
  const RewardsCard({super.key, required this.isArabic});
  final bool isArabic;

  @override
  State<RewardsCard> createState() => _RewardsCardState();
}

class _RewardsCardState extends State<RewardsCard> {
  int? _points;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final data = await _loadRewards();
      final me = data['me'];
      if (!mounted || me is! Map) return;
      setState(() => _points = _number(me['points']));
    } catch (_) {
      // تبقى البطاقة ظاهرة، وتفاصيل الخطأ تظهر عند فتحها.
    }
  }

  Future<void> _open() async {
    await Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => RewardsScreen(isArabic: widget.isArabic)),
    );
    if (mounted) await _load();
  }

  @override
  Widget build(BuildContext context) {
    final arabic = widget.isArabic;
    final points = _points;
    final level = levelFor(points ?? 0);
    return InkWell(
      key: const ValueKey('rewards_card'),
      onTap: _open,
      borderRadius: BorderRadius.circular(18),
      child: CampusCard(
        color: _goldTint,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Text(level?.medal ?? '⭐', style: const TextStyle(fontSize: 28)),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        arabic ? 'نقاطي ومكافآتي' : 'My rewards',
                        style: const TextStyle(
                            fontSize: 15, fontWeight: FontWeight.w900, color: campusDark),
                      ),
                      Text(
                        points == null
                            ? (arabic ? 'اضغط لعرض نقاطك' : 'Tap to view your points')
                            : '$points ${arabic ? 'نقطة' : 'points'}'
                                '${level == null ? '' : ' • ${arabic ? level.ar : level.en}'}',
                        style: const TextStyle(fontSize: 13, color: campusMuted),
                      ),
                    ],
                  ),
                ),
                const Icon(Icons.emoji_events_outlined, color: _gold, size: 28),
              ],
            ),
            if (points != null) ...[
              const SizedBox(height: 10),
              _progress(points, arabic),
            ],
          ],
        ),
      ),
    );
  }
}

class RewardsScreen extends StatefulWidget {
  const RewardsScreen({super.key, required this.isArabic});
  final bool isArabic;

  @override
  State<RewardsScreen> createState() => _RewardsScreenState();
}

class _RewardsScreenState extends State<RewardsScreen> {
  late Future<Map<String, dynamic>> _data = _loadRewards();
  bool _printing = false;

  String t(String ar, String en) => widget.isArabic ? ar : en;

  Future<void> _certificate(String name, int points) async {
    if (_printing) return;
    setState(() => _printing = true);
    try {
      final bytes = await _buildCertificate(name, points);
      if (!mounted) return;
      await Navigator.push(
        context,
        MaterialPageRoute(
          builder: (_) => PdfPreviewScreen(bytes: bytes, fileName: 'salamtak_certificate.pdf'),
        ),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(t('تعذّر إنشاء الشهادة: $e', 'Certificate failed: $e'))),
      );
    } finally {
      if (mounted) setState(() => _printing = false);
    }
  }

  Widget _title(String text) => Padding(
        padding: const EdgeInsets.only(top: 18, bottom: 8),
        child: Text(text,
            style: const TextStyle(
                fontSize: 16, fontWeight: FontWeight.w900, color: campusDark)),
      );

  @override
  Widget build(BuildContext context) => Directionality(
        textDirection: widget.isArabic ? TextDirection.rtl : TextDirection.ltr,
        child: Scaffold(
          backgroundColor: campusBg,
          appBar: campusAppBar(context,
              title: t('نقاطي ومكافآتي', 'My rewards'), isArabic: widget.isArabic),
          body: FutureBuilder<Map<String, dynamic>>(
            future: _data,
            builder: (context, snapshot) {
              if (snapshot.connectionState != ConnectionState.done) {
                return const Center(child: CircularProgressIndicator(color: campusGreen));
              }
              if (snapshot.hasError) {
                return Center(
                  child: TextButton(
                    onPressed: () => setState(() {
                      _data = _loadRewards();
                    }),
                    child: Text(t('تعذّر تحميل النقاط. إعادة المحاولة', 'Could not load. Retry')),
                  ),
                );
              }
              return _content(snapshot.data!);
            },
          ),
        ),
      );

  Widget _content(Map<String, dynamic> data) {
    final me = data['me'] is Map ? Map<String, dynamic>.from(data['me'] as Map) : null;
    final top = data['top'] is List ? (data['top'] as List).whereType<Map>().toList() : <Map>[];
    final points = _number(me?['points']);
    final level = levelFor(points);
    final ambassador = rewardLevels.last;
    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 620),
        child: ListView(
          padding: const EdgeInsets.all(14),
          children: [
            if (me != null) ...[
              CampusCard(
                color: _goldTint,
                padding: const EdgeInsets.all(18),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(level?.medal ?? '⭐',
                        textAlign: TextAlign.center, style: const TextStyle(fontSize: 46)),
                    Text('$points ${t('نقطة', 'points')}',
                        textAlign: TextAlign.center,
                        style: const TextStyle(
                            fontSize: 30, fontWeight: FontWeight.w900, color: campusDark)),
                    Text(
                        level == null
                            ? t('ابدأ بأول بلاغ', 'File your first report')
                            : t(level.ar, level.en),
                        textAlign: TextAlign.center,
                        style: const TextStyle(
                            fontSize: 16, fontWeight: FontWeight.w800, color: _gold)),
                    const SizedBox(height: 12),
                    _progress(points, widget.isArabic),
                    const SizedBox(height: 10),
                    Text(
                      t('بلاغات معتمدة: ${_number(me['reports'])} • منها طارئة: ${_number(me['emergencies'])}',
                          'Verified reports: ${_number(me['reports'])} • emergencies: ${_number(me['emergencies'])}'),
                      textAlign: TextAlign.center,
                      style: const TextStyle(fontSize: 13, color: campusDark),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 10),
              CampusAction(
                label: points >= ambassador.points
                    ? t('شهادة الشكر (PDF)', 'Certificate (PDF)')
                    : t('الشهادة تُفتح عند ${ambassador.points} نقطة',
                        'Certificate unlocks at ${ambassador.points} points'),
                icon: points >= ambassador.points
                    ? Icons.workspace_premium_outlined
                    : Icons.lock_outline,
                busy: _printing,
                onPressed: points >= ambassador.points
                    ? () => _certificate((me['name'] ?? '').toString(), points)
                    : null,
              ),
            ],
            _title(t('🏆 لوحة الشرف', '🏆 Honor board')),
            if (top.isEmpty)
              CampusCard(
                child: Text(t('لا توجد بلاغات معتمدة بعد.', 'No verified reports yet.'),
                    style: const TextStyle(color: campusMuted)),
              ),
            for (var i = 0; i < top.length; i++)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: CampusCard(
                  color: top[i]['isMe'] == true ? _goldTint : Colors.white,
                  child: Row(
                    children: [
                      SizedBox(
                        width: 34,
                        child: Text(i < 3 ? const ['🥇', '🥈', '🥉'][i] : '${i + 1}',
                            textAlign: TextAlign.center,
                            style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w900)),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          '${top[i]['name']}${top[i]['isMe'] == true ? t(' (أنت)', ' (you)') : ''}',
                          style: const TextStyle(
                              fontSize: 14, fontWeight: FontWeight.w800, color: campusDark),
                        ),
                      ),
                      Text('${_number(top[i]['points'])} ${t('نقطة', 'pts')}',
                          style: const TextStyle(
                              fontSize: 13, fontWeight: FontWeight.w800, color: _gold)),
                    ],
                  ),
                ),
              ),
            _title(t('كيف أجمع النقاط؟', 'How do points work?')),
            CampusCard(
              child: Text(
                t('خطورة منخفضة: 5 نقاط\nخطورة متوسطة: 10 نقاط\nخطورة عالية أو طارئ: 20 نقطة\nتُحسب النقاط بعد إصلاح البلاغ واعتماده، ولا يُحسب البلاغ المكرر أو غير المستحق أو غير الصحيح.',
                    'Low risk: 5 points\nMedium risk: 10 points\nHigh risk or emergency: 20 points\nCounted after the repair is verified. Duplicates do not count.'),
                style: const TextStyle(fontSize: 13, height: 1.7, color: campusDark),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// شهادة شكر على صفحة A4 أفقية. الزخارف والنصوص الثابتة صورة واحدة
/// (certificate_background.jpg)، والتطبيق يكتب فوقها الاسم والنقاط والتاريخ.
Future<Uint8List> _buildCertificate(String name, int points) async {
  final font = pw.Font.ttf(
      await rootBundle.load('assets/fonts/NotoNaskhArabic-Regular.ttf'));
  final fallback = [pw.Font.helvetica()];
  final background = pw.MemoryImage(
      (await rootBundle.load('assets/images/certificate_background.jpg'))
          .buffer
          .asUint8List());

  const green = PdfColor.fromInt(0xFF075337);
  const lightGold = PdfColor.fromInt(0xFFF1DC8F);
  final now = DateTime.now();

  // مربع بمقاس ثابت على الصفحة، والنص في وسطه ويصغر إذا كان طويلاً.
  pw.Widget place(String text, double size, PdfColor color,
          {required double left,
          required double top,
          required double width,
          required double height}) =>
      pw.Positioned(
        left: left,
        top: top,
        child: pw.SizedBox(
          width: width,
          height: height,
          child: pw.FittedBox(
            fit: pw.BoxFit.scaleDown,
            child: pw.Text(
              text,
              textDirection: RegExp(r'[\u0600-\u06FF]').hasMatch(text)
                  ? pw.TextDirection.rtl
                  : pw.TextDirection.ltr,
              style: pw.TextStyle(
                  font: font, fontFallback: fallback, fontSize: size, color: color),
            ),
          ),
        ),
      );

  final document = pw.Document();
  document.addPage(
    pw.Page(
      pageFormat: PdfPageFormat.a4.landscape,
      margin: pw.EdgeInsets.zero,
      build: (_) => pw.Stack(children: [
        pw.Positioned.fill(child: pw.Image(background, fit: pw.BoxFit.fill)),
        place(name, 34, green, left: 121, top: 248, width: 600, height: 52),
        place('$points', 24, PdfColors.white, left: 371, top: 464, width: 100, height: 30),
        place('نقطة', 12, lightGold, left: 371, top: 492, width: 100, height: 18),
        place('${now.year}/${now.month}/${now.day}', 13, PdfColors.black,
            left: 594, top: 515, width: 170, height: 20),
      ]),
    ),
  );
  return document.save();
}
