import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:safe_campus/services/campus_client.dart' show ApiException;
import 'package:safe_campus/services/repair_rating_api.dart';
import 'package:safe_campus/widgets/repair_rating_panel.dart';

class FakeRatingGateway implements RepairRatingGateway {
  FakeRatingGateway(this.state);
  RepairRatingState state;
  bool fail = false;
  bool conflict = false;
  bool failLoad = false;
  int calls = 0;
  String? receivedReport;
  int? receivedStars;
  String? receivedComment;
  Completer<RepairRatingState>? pending;

  @override
  Future<RepairRatingState> load(String reportId) async {
    if (failLoad) throw const ApiException('Offline');
    return state;
  }

  @override
  Future<RepairRatingState> submit(
    String reportId,
    int stars,
    String comment,
  ) async {
    calls++;
    receivedReport = reportId;
    receivedStars = stars;
    receivedComment = comment;
    if (fail) throw const ApiException('Offline');
    if (conflict) {
      state = const RepairRatingState(
        rating: RepairRating(stars: 5, comment: 'Saved elsewhere'),
        canRate: false,
        eligible: true,
      );
      throw const ApiException('Already rated', 409);
    }
    if (pending != null) return pending!.future;
    state = RepairRatingState(
      rating: RepairRating(stars: stars, comment: comment),
      canRate: false,
      eligible: true,
    );
    return state;
  }
}

const eligible = RepairRatingState(rating: null, canRate: true, eligible: true);
const unavailable = RepairRatingState(
  rating: null,
  canRate: false,
  eligible: false,
);
const saved = RepairRatingState(
  rating: RepairRating(stars: 4, comment: 'تم الإصلاح'),
  canRate: false,
  eligible: true,
);

Future<void> openPanel(
  WidgetTester tester,
  FakeRatingGateway gateway, {
  bool readOnly = false,
}) async {
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = const Size(390, 780);
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  await tester.pumpWidget(
    MaterialApp(
      home: Scaffold(
        body: SingleChildScrollView(
          padding: const EdgeInsets.all(16),
          child: Directionality(
            textDirection: TextDirection.rtl,
            child: RepairRatingPanel(
              reportId: 'REP-1',
              isArabic: true,
              readOnly: readOnly,
              gateway: gateway,
            ),
          ),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

final submitButton = find.byKey(const ValueKey('repair_rating_submit'));
final commentField = find.byKey(const ValueKey('repair_rating_comment'));
Finder star(int value) => find.byKey(ValueKey('repair_rating_star_$value'));

void main() {
  testWidgets(
    'student selects stars and comment, submission becomes read-only',
    (tester) async {
      final gateway = FakeRatingGateway(eligible);
      await openPanel(tester, gateway);
      await tester.tap(submitButton);
      expect(gateway.calls, 0);
      await tester.tap(star(4));
      await tester.enterText(commentField, 'تم الإصلاح');
      await tester.ensureVisible(submitButton);
      await tester.tap(submitButton);
      await tester.pumpAndSettle();
      expect(gateway.calls, 1);
      expect(gateway.receivedReport, 'REP-1');
      expect(gateway.receivedStars, 4);
      expect(gateway.receivedComment, 'تم الإصلاح');
      expect(find.text('تم الإصلاح'), findsOneWidget);
      expect(find.text('4 / 5 — جيد'), findsOneWidget);
      expect(submitButton, findsNothing);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('student cannot rate unapproved report', (tester) async {
    final gateway = FakeRatingGateway(unavailable);
    await openPanel(tester, gateway);
    expect(submitButton, findsNothing);
    expect(star(1), findsNothing);
    expect(
      find.text('التقييم متاح بعد اعتماد الإصلاح من المشرف.'),
      findsOneWidget,
    );
  });

  testWidgets('supervisor can read but never submit a rating', (tester) async {
    await openPanel(tester, FakeRatingGateway(saved), readOnly: true);
    expect(find.text('4 / 5 — جيد'), findsOneWidget);
    expect(find.text('تم الإصلاح'), findsOneWidget);
    expect(submitButton, findsNothing);
    expect(commentField, findsNothing);
  });

  testWidgets('failed submission preserves selected stars and comment', (
    tester,
  ) async {
    final gateway = FakeRatingGateway(eligible)..fail = true;
    await openPanel(tester, gateway);
    await tester.tap(star(2));
    await tester.enterText(commentField, 'ملاحظة');
    await tester.ensureVisible(submitButton);
    await tester.tap(submitButton);
    await tester.pumpAndSettle();
    expect(
      find.text('تعذّر حفظ التقييم. يمكنك إعادة المحاولة.'),
      findsOneWidget,
    );
    expect(tester.widget<TextField>(commentField).controller!.text, 'ملاحظة');
    gateway.fail = false;
    await tester.ensureVisible(submitButton);
    await tester.tap(submitButton);
    await tester.pumpAndSettle();
    expect(gateway.receivedStars, 2);
    expect(gateway.receivedComment, 'ملاحظة');
    expect(submitButton, findsNothing);
  });

  testWidgets('409 refreshes a rating already saved from another device', (
    tester,
  ) async {
    final gateway = FakeRatingGateway(eligible)..conflict = true;
    await openPanel(tester, gateway);
    await tester.tap(star(3));
    await tester.pump();
    await tester.tap(submitButton);
    await tester.pumpAndSettle();
    expect(find.text('5 / 5 — ممتاز'), findsOneWidget);
    expect(submitButton, findsNothing);
    expect(gateway.calls, 1);
  });

  testWidgets('pending request prevents double submission', (tester) async {
    final gateway = FakeRatingGateway(eligible)
      ..pending = Completer<RepairRatingState>();
    await openPanel(tester, gateway);
    await tester.tap(star(4));
    await tester.pump();
    await tester.tap(submitButton);
    await tester.pump();
    await tester.tap(submitButton);
    expect(gateway.calls, 1);
    gateway.pending!.complete(saved);
    await tester.pumpAndSettle();
    expect(submitButton, findsNothing);
  });

  testWidgets('loading failure can be retried', (tester) async {
    final gateway = FakeRatingGateway(eligible)..failLoad = true;
    await openPanel(tester, gateway);
    expect(submitButton, findsNothing);
    gateway.failLoad = false;
    await tester.tap(find.text('إعادة المحاولة'));
    await tester.pumpAndSettle();
    expect(submitButton, findsOneWidget);
  });
}
