import 'package:flutter/material.dart';

Future<bool> showSosWarningDialog(BuildContext context) async {
  final result = await showDialog<bool>(
    context: context,
    barrierDismissible: false,
    builder: (ctx) => AlertDialog(
      title: const Text(
        'تنبيه هام: حالات طارئة فقط',
        style: TextStyle(
          color: Color(0xFFB71C1C),
          fontWeight: FontWeight.bold,
        ),
      ),
      content: const SingleChildScrollView(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              'هذا الزر مخصص للبلاغات الطارئة الحقيقية فقط لتجنب البلاغات الوهمية أو العشوائية. سيتم تحليل التسجيل الصوتي تلقائياً بالذكاء الاصطناعي وإرساله للمشرف.',
            ),
            SizedBox(height: 12),
            Text(
              'خطوات التسجيل والبيانات المطلوب ذكرها:',
              style: TextStyle(fontWeight: FontWeight.bold),
            ),
            SizedBox(height: 6),
            Text(
              '1. اضغط على تأكيد وابدأ التسجيل الصوتي.\n'
                  '2. اذكر الحالة الطارئة بوضوح (حريق، إصابة، خطر كهربائي أو أمني).\n'
                  '3. حدد المكان بدقة (المبنى، الطابق، المختبر أو الغرفة).\n'
                  '4. أضف وصفاً مختصراً وسريعاً للوضع الحالي.\n'
                  '5. أنهِ التسجيل ليتم إرساله تلقائياً دون اختيار يدوي.',
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(ctx).pop(false),
          child: const Text('إلغاء'),
        ),
        ElevatedButton(
          onPressed: () => Navigator.of(ctx).pop(true),
          child: const Text('تأكيد وبدء التسجيل'),
        ),
      ],
    ),
  );
  return result ?? false;
}