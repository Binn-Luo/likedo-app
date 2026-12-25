import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:likedo/core/l10n/app_strings.dart';
import 'package:likedo/features/auth/presentation/reset_password_screen.dart';

void main() {
  testWidgets('password reset form requires eight characters and matching confirmation',
      (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        locale: const Locale('en'),
        supportedLocales: AppStrings.supportedLocales,
        localizationsDelegates: const [AppStringsDelegate()],
        home: const ResetPasswordScreen(),
      ),
    );

    await tester.pumpAndSettle();

    await tester.tap(find.text('Save new password'));
    await tester.pumpAndSettle();

    expect(find.text('Password must be at least 8 characters.'), findsOneWidget);
    expect(find.text('Passwords do not match.'), findsNothing);

    await tester.enterText(find.byType(TextFormField).at(0), '12345678');
    await tester.enterText(find.byType(TextFormField).at(1), 'different123');
    await tester.tap(find.text('Save new password'));
    await tester.pumpAndSettle();

    expect(find.text('Password must be at least 8 characters.'), findsNothing);
    expect(find.text('Passwords do not match.'), findsOneWidget);
  });
}
