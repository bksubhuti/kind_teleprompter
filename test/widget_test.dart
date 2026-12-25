import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kind_teleprompter/main.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  testWidgets('App launches smoke test', (WidgetTester tester) async {
    SharedPreferences.setMockInitialValues({});
    await tester.pumpWidget(const KindTeleprompterApp());
    expect(find.byType(AppBar), findsOneWidget);
  });
}
