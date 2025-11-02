import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('basic smoke test builds a widget', (WidgetTester tester) async {
    // Ne dépend d’aucun code d’app (pas de Firebase/FCM en test)
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(body: Center(child: Text('hello'))),
      ),
    );

    expect(find.text('hello'), findsOneWidget);
  });
}
