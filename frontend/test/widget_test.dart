// import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:frontend/main.dart';

void main() {
  testWidgets('Frontend configuration workspace smoke test', (WidgetTester tester) async {
    // Build our app and trigger a frame.
    await tester.pumpWidget(const GuardianSyncApp());

    // Verify that our configuration workspace text renders on screen.
    expect(find.text('Frontend Workspace Configured!'), findsOneWidget);
  });
}