import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:roshta/presentation/screens/role_screen.dart';

void main() {
  testWidgets('Role screen opens', (WidgetTester tester) async {
    await tester.pumpWidget(
      const MaterialApp(locale: Locale('ar'), home: RoleScreen()),
    );

    expect(find.text('اختيار نوع الاستخدام'), findsOneWidget);
    expect(find.text('دخول كمريض'), findsOneWidget);
    expect(find.text('دخول كصيدلية'), findsOneWidget);
  });
}
