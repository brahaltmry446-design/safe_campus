import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import '../lib/screens/salamtak_login_screen.dart';

Future<void> showLogin(WidgetTester tester, {double textScale = 1}) async {
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = const Size(320, 640);
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  await tester.pumpWidget(
    MaterialApp(
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context).copyWith(
          disableAnimations: true,
          textScaler: TextScaler.linear(textScale),
        ),
        child: Directionality(
          textDirection: TextDirection.rtl,
          child: child!,
        ),
      ),
      home: EnhancedLoginScreen(
        isArabic: true,
        onToggleLanguage: () {},
      ),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('role labels and password visibility are interactive', (tester) async {
    await showLogin(tester);
    expect(find.text('الرقم الجامعي / الرقم الوظيفي'), findsOneWidget);
    await tester.ensureVisible(find.text('الصيانة'));
    await tester.tap(find.text('الصيانة'));
    await tester.pumpAndSettle();
    expect(find.text('الرقم الوظيفي للفني'), findsOneWidget);
    await tester.tap(find.text('مشرف'));
    await tester.pumpAndSettle();
    expect(find.text('الرقم الوظيفي للمشرف'), findsOneWidget);

    final password = find.byKey(const ValueKey('salamtak_login_password'));
    await tester.ensureVisible(password);
    expect(tester.widget<TextField>(password).obscureText, isTrue);
    await tester.tap(find.byTooltip('إظهار كلمة المرور'));
    await tester.pumpAndSettle();
    expect(tester.widget<TextField>(password).obscureText, isFalse);
    await tester.tap(find.byTooltip('إخفاء كلمة المرور'));
    await tester.pumpAndSettle();
    expect(tester.widget<TextField>(password).obscureText, isTrue);
    expect(tester.takeException(), isNull);
  });

  testWidgets('small screen and large text can scroll to submit', (tester) async {
    await showLogin(tester, textScale: 1.3);
    final submit = find.byKey(const ValueKey('salamtak_login_submit'));
    await tester.ensureVisible(submit);
    await tester.pumpAndSettle();
    expect(submit.hitTestable(), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('empty credentials are validated without a network call', (tester) async {
    await showLogin(tester);
    final submit = find.byKey(const ValueKey('salamtak_login_submit'));
    await tester.ensureVisible(submit);
    await tester.pumpAndSettle();
    await tester.tap(submit);
    await tester.pump(const Duration(milliseconds: 350));
    expect(
      find.text('الرجاء إدخال الرقم الجامعي / الوظيفي وكلمة المرور'),
      findsOneWidget,
    );
    expect(tester.takeException(), isNull);
  });
}
