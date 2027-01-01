import 'package:flutter/material.dart';

import 'create_report_screen.dart';
import 'services/api_service.dart';
import 'widgets/campus_design.dart';
import 'widgets/salamtak_motion.dart';

// كلاس بسيط لتمثيل بيانات كل فئة خطر بوضوح دون تعقيد
class HazardCategory {
  final int? id;
  final String titleAr;
  final String titleEn;
  final IconData icon;
  final Color color;

  const HazardCategory({
    this.id,
    required this.titleAr,
    required this.titleEn,
    required this.icon,
    required this.color,
  });
}

class HazardCategoriesScreen extends StatefulWidget {
  final bool isArabic;
  final String? previousReportId;
  final int? initialLocationId;

  const HazardCategoriesScreen({super.key, this.isArabic = true,
    this.previousReportId, this.initialLocationId});

  @override
  State<HazardCategoriesScreen> createState() => _HazardCategoriesScreenState();
}

class _HazardCategoriesScreenState extends State<HazardCategoriesScreen> {
  int? _selectedIndex;
  bool _openingReport = false;

  static const List<HazardCategory> _defaults = [
    HazardCategory(
      titleAr: 'كهرباء',
      titleEn: 'Electrical',
      icon: Icons.bolt_rounded,
      color: Color(0xFFEAB308),
    ),
    HazardCategory(
      titleAr: 'حريق',
      titleEn: 'Fire Hazard',
      icon: Icons.local_fire_department_rounded,
      color: Color(0xFFDC2626),
    ),
    HazardCategory(
      titleAr: 'أرضية زلقة',
      titleEn: 'Slippery Floor',
      icon: Icons.warning_amber_rounded,
      color: Color(0xFFD97706),
    ),
    HazardCategory(
      titleAr: 'مختبرات',
      titleEn: 'Laboratories',
      icon: Icons.science_rounded,
      color: Color(0xFF2563EB),
    ),
    HazardCategory(
      titleAr: 'أعطال مبانٍ',
      titleEn: 'Building Faults',
      icon: Icons.domain_disabled_rounded,
      color: Color(0xFF4B5563),
    ),
    HazardCategory(
      titleAr: 'مخاطر صحية',
      titleEn: 'Health Hazards',
      icon: Icons.health_and_safety_rounded,
      color: Color(0xFF059669),
    ),
    HazardCategory(
      titleAr: 'مخارج طوارئ',
      titleEn: 'Emergency Exits',
      icon: Icons.exit_to_app_rounded,
      color: Color(0xFF991B1B),
    ),
    HazardCategory(
      titleAr: 'أخرى',
      titleEn: 'Other',
      icon: Icons.more_horiz_rounded,
      color: Color(0xFF1A5D3A),
    ),
  ];

  List<HazardCategory> _categories = _defaults;
  bool _loading = false;
  String? _warning;

  @override
  void initState() {
    super.initState();
    if (ApiService.usesCatalog) _loadCatalog();
  }

  Future<void> _loadCatalog() async {
    if (_loading) return;
    setState(() {
      _loading = true;
      _warning = null;
      _categories = [];
      _selectedIndex = null;
    });
    try {
      final data = await ApiService.getCategories();
      if (!mounted) return;
      final items = <HazardCategory>[];
      for (final row in data) {
        final name = row['CategoryName']?.toString().trim() ?? '';
        final id = int.tryParse(row['CategoryID'].toString());
        if (id == null || name.isEmpty) continue;
        final style = _defaults
            .where(
              (c) =>
                  c.titleAr == name ||
                  c.titleEn.toLowerCase() == name.toLowerCase(),
            )
            .firstOrNull;
        items.add(
          HazardCategory(
            id: id,
            titleAr: style?.titleAr ?? name,
            titleEn: style?.titleEn ?? name,
            icon: style?.icon ?? Icons.warning_amber_rounded,
            color: style?.color ?? const Color(0xFF1A5D3A),
          ),
        );
      }
      _categories = items;
      if (items.isEmpty)
        _warning = t(
          'ما في فئات مسجلة على الخادم.',
          'No categories configured on the server.',
        );
    } catch (_) {
      _warning = t('تعذّر تحميل فئات المخاطر.', 'Could not load categories.');
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  String t(String ar, String en) => widget.isArabic ? ar : en;

  Future<void> _continue() async {
    final selected = _selectedIndex;
    if (selected == null || selected >= _categories.length || _loading || _openingReport) return;
    final item = _categories[selected];
    _openingReport = true;
    try {
      await Navigator.push(context, MaterialPageRoute(builder: (_) => CreateReportScreen(
      categoryName: widget.isArabic ? item.titleAr : item.titleEn,
      categoryId: item.id,
      categoryIcon: item.icon,
      categoryColor: item.color,
      isArabic: widget.isArabic,
      previousReportId: widget.previousReportId,
      initialLocationId: widget.initialLocationId,
      )));
    } finally {
      _openingReport = false;
    }
  }

  @override
  Widget build(BuildContext context) {
    return Directionality(
      textDirection: widget.isArabic ? TextDirection.rtl : TextDirection.ltr,
      child: Scaffold(
        backgroundColor: campusBg,
        appBar: campusAppBar(context, title:t('فئات المخاطر','Hazard Categories'), isArabic:widget.isArabic),
        body: SafeArea(
          bottom: false,
          child: LayoutBuilder(builder:(context, constraints) {
            final width = constraints.maxWidth.clamp(0.0, 620.0).toDouble();
            final columns = width < 290 ? 1 : 2;
            final gutter = (constraints.maxWidth - width) / 2 + 15;
            final extra = (MediaQuery.textScalerOf(context).scale(15)-15).clamp(0.0,50.0).toDouble();
            return CustomScrollView(
                slivers:[
                  SliverPadding(
                    padding: EdgeInsets.fromLTRB(gutter,10,gutter,13),
                    sliver:SliverToBoxAdapter(child:Column(crossAxisAlignment:CrossAxisAlignment.stretch,children:[
                      _brandBanner(),
                      const SizedBox(height:13),
                      Text(t('اختر نوع الخطر الذي تريد الإبلاغ عنه','Select the type of hazard you want to report'),
                        textAlign:TextAlign.center,style:const TextStyle(color:campusMuted,fontSize:14,fontWeight:FontWeight.w600)),
                      if (_loading) const Padding(padding: EdgeInsets.only(top:12),child:LinearProgressIndicator(color:campusGreen,backgroundColor:campusBorder)),
                      if (_warning != null) TextButton(onPressed:_loading?null:_loadCatalog,child:Text('$_warning ${t("إعادة المحاولة", "Retry")}')),
                    ])),
                  ),
                  SliverPadding(
                    padding:EdgeInsets.symmetric(horizontal:gutter),
                    sliver:SliverGrid(
                      gridDelegate:SliverGridDelegateWithFixedCrossAxisCount(crossAxisCount:columns,crossAxisSpacing:11,mainAxisSpacing:11,mainAxisExtent:108+extra*2.5),
                      delegate:SliverChildBuilderDelegate((context,index)=>_categoryTile(_categories[index],index),childCount:_categories.length),
                    ),
                  ),
                  SliverPadding(
                    padding:EdgeInsets.fromLTRB(gutter,18,gutter,16),
                    sliver:SliverToBoxAdapter(child:CampusAction(
                      label:t('متابعة','Continue'),onPressed:_selectedIndex == null || _loading ? null : _continue,
                    )),
                  ),
                  const CampusFooterSliver(),
                ],
            );
          }),
        ),
      ),
    );
  }

  Widget _brandBanner() => ClipRRect(
    borderRadius:BorderRadius.circular(19),
    child:Stack(children:[
      const Positioned.fill(child:CampusBackdrop(mirror:true)),
      Padding(
        padding:const EdgeInsets.fromLTRB(14,16,14,28),
        child:Row(children:[
          Expanded(child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
            Text(t('سلامتك','Salamtak'),style:const TextStyle(color:Colors.white,fontSize:24,height:1.2,fontWeight:FontWeight.w900)),
            const SizedBox(height:4),
            Text(t('نظام السلامة وإدارة المخاطر','Safety & Hazard Management'),style:const TextStyle(fontSize:12,color:Colors.white)),
            const SizedBox(height:4),
            Text(t('جامعة البلقاء التطبيقية','Al-Balqa Applied University'),style:const TextStyle(fontSize:12,color:Colors.white,fontWeight:FontWeight.w800)),
          ])),
          const SizedBox(width:12),
        ]),
      ),
    ]),
  );

  Widget _categoryTile(HazardCategory item,int index) {
    final selected = _selectedIndex == index;
    final title = widget.isArabic ? item.titleAr : item.titleEn;
    return Semantics(button:true,selected:selected,
      child:AnimatedContainer(
        duration:salamtakMotionDuration(context,const Duration(milliseconds:150)),
        decoration:BoxDecoration(
          color:selected ? const Color(0xFFE2F3E7) : Colors.white,
          borderRadius:BorderRadius.circular(17),
          border:Border.all(color:selected?campusGreen:campusBorder,width:selected?2:1),
          boxShadow:const [BoxShadow(color:Color(0x140B5032),blurRadius:9,offset:Offset(0,4))],
        ),
        child:ClipRRect(borderRadius:BorderRadius.circular(16),child:Stack(fit:StackFit.expand,children:[
          const CampusCorner(),
          Material(color:Colors.transparent,child:InkWell(
            onTap:()=>setState(()=>_selectedIndex=index),
            child:Padding(padding:const EdgeInsets.symmetric(horizontal:8,vertical:9),
              child:Column(mainAxisAlignment:MainAxisAlignment.center,children:[
                Container(padding:const EdgeInsets.all(11),decoration:BoxDecoration(color:item.color.withValues(alpha:.13),borderRadius:BorderRadius.circular(15)),child:Icon(item.icon,color:item.color,size:28)),
                const SizedBox(height:7),
                Flexible(child:Text(title,maxLines:2,overflow:TextOverflow.ellipsis,textAlign:TextAlign.center,style:const TextStyle(fontSize:14.5,height:1.2,fontWeight:FontWeight.w800,color:campusDark))),
              ]),
            ),
          )),
          if (selected) const PositionedDirectional(top:7,end:7,child:Icon(Icons.check_circle_rounded,color:campusGreen,size:19)),
        ])),
      ),
    );
  }
}
