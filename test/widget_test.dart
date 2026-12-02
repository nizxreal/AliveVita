import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lino_plantsystem/loginscreen.dart';

void main() {
  testWidgets('LoginScreen smoke test', (WidgetTester tester) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: LoginScreen(),
      ),
    );

    // Verify ALIVE branding and inputs
    expect(find.text('ALIVE'), findsOneWidget);
    expect(find.text('Selamat Datang'), findsOneWidget);
    expect(find.text('Username'), findsOneWidget);
    expect(find.text('Password'), findsOneWidget);
    expect(find.text('MASUK'), findsOneWidget);

    // Test failed login
    await tester.enterText(find.byType(TextField).at(0), 'User');
    await tester.enterText(find.byType(TextField).at(1), 'WrongPass');
    await tester.ensureVisible(find.text('MASUK'));
    await tester.tap(find.text('MASUK'));
    await tester.pump();

    expect(find.text('Username atau password salah!'), findsWidgets);

    // Test successful login input
    await tester.enterText(find.byType(TextField).at(0), 'Admin');
    await tester.enterText(find.byType(TextField).at(1), 'Admin123');
    await tester.ensureVisible(find.text('MASUK'));
    await tester.tap(find.text('MASUK'));
    await tester.pump();
  });
}
