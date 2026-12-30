import 'package:flutter/material.dart';
import 'package:geolocator/geolocator.dart';
import 'widgets/campus_design.dart';

class LocationService {
  Future<Position> getCurrentLocation() async {
    // 1. التأكد من أن خدمة الموقع (GPS) مفعّلة في الجهاز
    final serviceEnabled = await Geolocator.isLocationServiceEnabled();
    if (!serviceEnabled) {
      throw Exception('خدمة الموقع (GPS) غير مفعّلة على الجهاز.');
    }

    // 2. فحص وطلب صلاحية الوصول للموقع
    var permission = await Geolocator.checkPermission();
    if (permission == LocationPermission.denied) {
      permission = await Geolocator.requestPermission();
      if (permission == LocationPermission.denied) {
        throw Exception('تم رفض صلاحية الوصول إلى الموقع.');
      }
    }

    if (permission == LocationPermission.deniedForever) {
      throw Exception(
        'صلاحية الموقع مرفوضة بشكل دائم؛ يرجى تفعيلها من إعدادات الجهاز.',
      );
    }

    // 3. جلب الإحداثيات الحالية بدقة عالية
    const locationSettings = LocationSettings(accuracy: LocationAccuracy.high);

    return await Geolocator.getCurrentPosition(
      locationSettings: locationSettings,
    );
  }

  Future<bool> openAppSettingsPage() async {
    return Geolocator.openAppSettings();
  }
}

class MiniLocationMapCard extends StatelessWidget {
  final Position? position;
  final bool isArabic;
  const MiniLocationMapCard({super.key, required this.position, this.isArabic = true});
  String t(String ar, String en) => isArabic ? ar : en;

  @override
  Widget build(BuildContext context) {
    final p = position;
    final hasPosition = p != null;
    return CampusCard(
      child:Column(crossAxisAlignment:CrossAxisAlignment.stretch,children:[
        CampusSectionTitle(title:t('خريطة الموقع الحالية','Current Location Map'),icon:Icons.map_outlined,color:campusDark),
        const SizedBox(height:7),
        Text(
          p != null
          ? '${p.latitude.toStringAsFixed(5)}, ${p.longitude.toStringAsFixed(5)}'
          : t('اضغط على تحديد الموقع الحالي لالتقاط الإحداثيات','Use GPS to capture your current coordinates'),
          style:const TextStyle(fontSize:12,color:campusMuted),
        ),
        const SizedBox(height:9),
        ClipRRect(borderRadius:BorderRadius.circular(12),child: SizedBox(
          height: 105 + MediaQuery.textScalerOf(context).scale(12)*2.3,
          child:Stack(fit:StackFit.expand,children:[
            const RepaintBoundary(child:CustomPaint(painter:_SchematicMapPainter())),
            Center(child:Padding(padding:const EdgeInsets.all(10),child:Column(mainAxisSize:MainAxisSize.min,children:[
              const Icon(Icons.location_on_rounded,size:39,color:campusGreen),
              const SizedBox(height:5),
              Container(
                padding:const EdgeInsets.symmetric(horizontal:10,vertical:6),
                decoration:BoxDecoration(color:Colors.white,borderRadius:BorderRadius.circular(20),boxShadow:const [BoxShadow(color:Color(0x220B5032),blurRadius:6,offset:Offset(0,2))]),
                child:Text(hasPosition?t('تم التقاط الإحداثيات','Coordinates captured'):t('بانتظار تحديد الموقع','Awaiting GPS'),textAlign:TextAlign.center,style:const TextStyle(fontSize:12,fontWeight:FontWeight.w800,color:campusDark)),
              ),
            ]))),
          ]),
        )),
        const SizedBox(height:5),
        Text(t('معاينة توضيحية وليست خريطة فعلية','Illustrative preview, not a live map'),textAlign:TextAlign.center,style:const TextStyle(color:campusMuted,fontSize:10)),
      ]),
    );
  }
}

class _SchematicMapPainter extends CustomPainter {
  const _SchematicMapPainter();
  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawRect(Offset.zero & size, Paint()..color=const Color(0xFFE6EBE7));
    canvas.save();
    canvas.translate(size.width/2,size.height/2);
    canvas.rotate(-.18);
    final unit = size.width/8;
    for (var row=-4;row<=4;row++) {
      for(var col=-6;col<=6;col++){
        final green=((row+col*3)%7==0 || (row==0 && col==2));
        final rect=Rect.fromLTWH(col*unit+2,row*unit*.72+2,unit-4,unit*.72-4);
        canvas.drawRRect(RRect.fromRectAndRadius(rect,const Radius.circular(2)),Paint()..color=green?const Color(0xFFBDE0C2):const Color(0xFFD8DFDA));
      }
    }
    final road=Paint()..color=Colors.white..strokeWidth=5;
    for(var col=-6;col<=6;col+=2) {
      canvas.drawLine(Offset(col*unit,-size.height*2),Offset(col*unit,size.height*2),road);
    }
    for(var row=-4;row<=4;row+=2) {
      canvas.drawLine(Offset(-size.width*2,row*unit*.72),Offset(size.width*2,row*unit*.72),road);
    }
    canvas.restore();
  }
  @override
  bool shouldRepaint(covariant _SchematicMapPainter oldDelegate)=>false;
}
