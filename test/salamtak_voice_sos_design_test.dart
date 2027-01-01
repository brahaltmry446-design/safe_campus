import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:safe_campus/screens/voice_sos_screen.dart';
import 'package:safe_campus/widgets/campus_design.dart';

const micKey = ValueKey('voice_sos_mic');
const sendKey = ValueKey('voice_sos_send');
const retryKey = ValueKey('voice_sos_retry');

void phone(WidgetTester tester, {double width = 320, double scale = 1}) {
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = Size(width, 780);
  tester.platformDispatcher.textScaleFactorTestValue = scale;
  addTearDown(tester.view.resetDevicePixelRatio);
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
}

Future<void> showView(WidgetTester tester, {
  bool arabic = true,
  int seconds = 0,
  bool recording = false,
  bool sending = false,
  bool changing = false,
  bool hasAudio = false,
  bool reducedMotion = false,
  VoidCallback? start,
  VoidCallback? stop,
  VoidCallback? send,
  Map<String, dynamic>? result,
}) async {
  await tester.pumpWidget(MaterialApp(
    builder: (context, child) => MediaQuery(
      data: MediaQuery.of(context).copyWith(disableAnimations: reducedMotion),
      child: child!,
    ),
    home: VoiceSosView(
      isArabic: arabic,
      seconds: seconds,
      isRecording: recording,
      isSending: sending,
      isChangingRecording: changing,
      hasAudio: hasAudio,
      onStart: start ?? () {},
      onStop: stop ?? () {},
      onSend: send ?? () {},
      lastResult: result,
    ),
  ));
  // Finite pumping: live recording uses a repeating, local animation.
  await tester.pump(const Duration(milliseconds: 300));
}

void main() {
  testWidgets('Idle Arabic layout uses shared header/footer and cannot send',
    (tester) async {
      phone(tester);
      var starts = 0;
      var sends = 0;
      await showView(tester, start: () => starts++, send: () => sends++);
      expect(find.text('تسجيل نداء طوارئ SOS'), findsOneWidget);
      expect(find.text('00:00'), findsOneWidget);
      expect(find.text('التصنيف يتم تلقائياً بالذكاء الاصطناعي'), findsOneWidget);
      expect(find.byType(CampusBackdrop), findsOneWidget);
      expect(find.byType(CampusEmblem), findsOneWidget);
      expect(tester.widget<ElevatedButton>(find.byKey(sendKey)).onPressed, isNull);
      await tester.ensureVisible(find.byKey(micKey));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(micKey));
      await tester.pumpAndSettle();
      expect(starts, 1);
      expect(sends, 0);
      expect(tester.takeException(), isNull);
    });

  testWidgets('Recording has a real elapsed time, stop control and no send',
    (tester) async {
      phone(tester, width: 390);
      var stops = 0;
      await showView(tester, recording: true, seconds: 67, stop: () => stops++);
      expect(find.text('01:07'), findsOneWidget);
      expect(find.byIcon(Icons.stop_rounded), findsOneWidget);
      expect(tester.widget<ElevatedButton>(find.byKey(sendKey)).onPressed, isNull);
      await tester.ensureVisible(find.byKey(micKey));
      await tester.pump(const Duration(milliseconds: 200));
      await tester.tap(find.byKey(micKey));
      expect(stops, 1);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox.shrink());
    });

  testWidgets('Ready state enables send; processing disables both actions',
    (tester) async {
      phone(tester, width: 390);
      var sends = 0;
      await showView(tester, hasAudio: true, seconds: 9, send: () => sends++);
      expect(find.text('00:09'), findsOneWidget);
      expect(find.byKey(retryKey), findsOneWidget);
      await tester.ensureVisible(find.byKey(sendKey));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(sendKey));
      await tester.pumpAndSettle();
      expect(sends, 1);
      await showView(tester, hasAudio: true, sending: true);
      expect(tester.widget<InkWell>(find.byKey(micKey)).onTap, isNull);
      expect(tester.widget<ElevatedButton>(find.byKey(sendKey)).onPressed, isNull);
      await showView(tester, hasAudio: true, changing: true);
      expect(tester.widget<InkWell>(find.byKey(micKey)).onTap, isNull);
      expect(tester.widget<ElevatedButton>(find.byKey(sendKey)).onPressed, isNull);
      expect(tester.takeException(), isNull);
    });

  testWidgets('Narrow English large-text layout scrolls and preserves result',
    (tester) async {
      phone(tester, scale: 1.6);
      await showView(tester, arabic: false, hasAudio: true, seconds: 12,
        reducedMotion: true, result: {'category': 'medical', 'transcript': 'Test audio text'});
      expect(find.text('Automatic AI triage'), findsOneWidget);
      expect(find.text('Category: medical'), findsOneWidget);
      expect(find.text('Transcript: Test audio text'), findsOneWidget);
      await tester.ensureVisible(find.byKey(sendKey));
      await tester.pumpAndSettle();
      final button = tester.getRect(find.byKey(sendKey));
      expect(button.left, greaterThanOrEqualTo(0));
      expect(button.right, lessThanOrEqualTo(320));
      expect(tester.takeException(), isNull);
    });

  testWidgets('Reduced motion works while recording', (tester) async {
    phone(tester);
    await showView(tester, recording: true, seconds: 2, reducedMotion: true);
    await tester.pumpAndSettle();
    expect(find.text('00:02'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
