import 'package:flutter_test/flutter_test.dart';
import 'package:safe_campus/main.dart';

void main() {
  testWidgets('Safe Campus app starts successfully', (WidgetTester tester) async {
    await tester.pumpWidget(const SafeCampusPrototypeApp());

    // Wait for the app's startup timer to complete.
    await tester.pump(const Duration(seconds: 3));

    expect(find.byType(SafeCampusPrototypeApp), findsOneWidget);
  });
}