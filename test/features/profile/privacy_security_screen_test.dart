import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:likedo/core/l10n/app_strings.dart';
import 'package:likedo/features/profile/presentation/privacy_security_screen.dart';

void main() {
  testWidgets('privacy and security screen explains guest state and disables account actions',
      (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        locale: const Locale('en'),
        supportedLocales: AppStrings.supportedLocales,
        localizationsDelegates: const [AppStringsDelegate()],
        home: const PrivacySecurityScreen(),
      ),
    );

    await tester.pumpAndSettle();

    expect(find.text('Privacy & security'), findsOneWidget);
    expect(find.text('Not signed in'), findsOneWidget);
    expect(find.text('Change password'), findsOneWidget);
    expect(find.text('Privacy reminders'), findsOneWidget);
    final changePassword = tester.widget<ListTile>(
      find.ancestor(
        of: find.text('Change password'),
        matching: find.byType(ListTile),
      ).first,
    );
    expect(changePassword.onTap, isNull);
  });
}
