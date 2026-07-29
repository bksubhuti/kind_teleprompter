import 'package:flutter_test/flutter_test.dart';
import 'package:kind_teleprompter/main.dart';

void main() {
  testWidgets('App launches smoke test', (WidgetTester tester) async {
    await tester.pumpWidget(const KindTeleprompterApp());
    expect(find.text('Floating Teleprompter'), findsOneWidget);
  });
}
